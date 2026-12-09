import CoreAudio
import EQModel
import Foundation
import os

public enum StandbyReason: Equatable, Sendable {
    case noAudioPlaying
    case flatProfile
    case systemSleeping
}

public enum EngineState: Equatable, Sendable {
    case stopped
    case standby(StandbyReason)
    case running(deviceName: String, sampleRate: Double)
    case permissionDenied
    case error(String)
}

public enum ProcessTapError: Error, LocalizedError {
    case selfProcessLookupFailed
    case permissionDenied
    case createTapFailed(OSStatus)
    case createAggregateFailed(OSStatus)
    case createIOProcFailed(OSStatus)
    case startDeviceFailed(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .selfProcessLookupFailed:
            return String(localized: "Couldn't identify the Kymiq process in Core Audio (stopped to avoid an audio feedback loop).")
        case .permissionDenied:
            return String(localized: "The 'System Audio Recording' permission is missing. Allow Kymiq in System Settings → Privacy & Security.")
        case .createTapFailed(let status):
            return String(localized: "Couldn't create the Core Audio process tap (OSStatus \(status)).")
        case .createAggregateFailed(let status):
            return String(localized: "Couldn't create the private aggregate device (OSStatus \(status)).")
        case .createIOProcFailed(let status):
            return String(localized: "Couldn't register the real-time audio callback (OSStatus \(status)).")
        case .startDeviceFailed(let status):
            return String(localized: "Couldn't start the audio stream (OSStatus \(status)).")
        }
    }
}

/// Real-time system-wide equalizer engine powered by macOS 14.2+ Core Audio Process Taps.
/// Never opens or modifies the system input device (safe for Bluetooth A2DP headphones).
public final class ProcessTapEngine: @unchecked Sendable {
    public private(set) var state: EngineState = .stopped

    private let dsp = BiquadDSPProcessor()
    private let stateLock = NSLock()

    private var tapID: AudioObjectID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateDeviceID: AudioObjectID = AudioObjectID(kAudioObjectUnknown)
    private var ioProcID: AudioDeviceIOProcID?
    private var activeSampleRate: Double = 44_100.0
    private var currentProfile: EQProfile = PresetLibrary.flat
    private var currentBypassed: Bool = false
    private var configurationListeners: [ConfigurationListener] = []
    private let listenerQueue = DispatchQueue(label: "io.github.17ricker.kymiq.engine-listeners", qos: .userInitiated)
    private static let log = Logger(subsystem: "io.github.17ricker.kymiq", category: "engine")

    private struct ConfigurationListener {
        let object: AudioObjectID
        var address: AudioObjectPropertyAddress
        let block: AudioObjectPropertyListenerBlock
    }

    /// Called off the main thread when the running output device changes rate or layout, or dies.
    /// Set it before `start`.
    public var onOutputConfigurationChange: (@Sendable (String) -> Void)?

    public init() {}

    deinit {
        stop()
    }

    public func start(outputDevice: AudioOutputDevice, profile: EQProfile, bypassed: Bool) throws {
        stateLock.lock()
        defer { stateLock.unlock() }

        teardownLocked()

        currentProfile = profile
        currentBypassed = bypassed

        guard let selfProcessID = AudioDeviceManager.currentProcessAudioObjectID() else {
            state = .error(ProcessTapError.selfProcessLookupFailed.localizedDescription)
            throw ProcessTapError.selfProcessLookupFailed
        }

        // 1. Create global stereo tap excluding our own process to prevent feedback.
        let tapDesc = CATapDescription(stereoGlobalTapButExcludeProcesses: [selfProcessID])
        tapDesc.name = "Kymiq System EQ Tap"
        tapDesc.isPrivate = true
        tapDesc.muteBehavior = .mutedWhenTapped
        tapDesc.isMixdown = true
        tapDesc.isMono = false

        var createdTapID = AudioObjectID(kAudioObjectUnknown)
        let tapStatus = AudioHardwareCreateProcessTap(tapDesc, &createdTapID)
        if tapStatus != noErr || createdTapID == AudioObjectID(kAudioObjectUnknown) {
            if tapStatus == -66748 || tapStatus == -50 {
                state = .permissionDenied
                throw ProcessTapError.permissionDenied
            }
            let err = ProcessTapError.createTapFailed(tapStatus)
            state = .error(err.localizedDescription)
            throw err
        }
        tapID = createdTapID

        let tapUID = readTapUID(tapID: createdTapID) ?? tapDesc.uuid.uuidString

        // 2. Build a private Aggregate Device combining the selected output device and our tap.
        let aggregateUID = "\(AudioDeviceManager.aggregateUIDPrefix)\(UUID().uuidString)"
        let aggregateDesc: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Kymiq Audio Engine",
            kAudioAggregateDeviceUIDKey: aggregateUID,
            kAudioAggregateDeviceMainSubDeviceKey: outputDevice.uid,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [
                [kAudioSubDeviceUIDKey: outputDevice.uid]
            ],
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapDriftCompensationKey: true,
                    kAudioSubTapUIDKey: tapUID
                ]
            ]
        ]

        var createdAggID = AudioObjectID(kAudioObjectUnknown)
        let aggStatus = AudioHardwareCreateAggregateDevice(aggregateDesc as CFDictionary, &createdAggID)
        guard aggStatus == noErr, createdAggID != AudioObjectID(kAudioObjectUnknown) else {
            teardownLocked()
            let err = ProcessTapError.createAggregateFailed(aggStatus)
            state = .error(err.localizedDescription)
            throw err
        }
        aggregateDeviceID = createdAggID

        // 3. Read actual aggregate sample rate and configure DSP off the audio thread.
        let sampleRate = readNominalSampleRate(deviceID: createdAggID) ?? outputDevice.sampleRate
        activeSampleRate = sampleRate
        dsp.resetState()
        dsp.update(profile: profile, sampleRate: sampleRate)
        dsp.setBypass(bypassed)

        // 4. Register real-time IOProc block.
        let dspProcessor = self.dsp
        var createdIOProc: AudioDeviceIOProcID?
        let ioStatus = AudioDeviceCreateIOProcIDWithBlock(&createdIOProc, createdAggID, nil) { _, inInputData, _, outOutputData, _ in
            let inPtr = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inInputData))
            let outPtr = UnsafeMutableAudioBufferListPointer(outOutputData)
            guard let firstIn = inPtr.first, firstIn.mNumberChannels > 0,
                  let firstOut = outPtr.first, firstOut.mNumberChannels > 0 else { return }
            let inFrames = Int(firstIn.mDataByteSize) / (MemoryLayout<Float>.size * Int(firstIn.mNumberChannels))
            let outFrames = Int(firstOut.mDataByteSize) / (MemoryLayout<Float>.size * Int(firstOut.mNumberChannels))
            let safeFrames = min(inFrames, outFrames)
            guard safeFrames > 0 else { return }

            dspProcessor.processAudioBufferLists(
                input: inInputData,
                output: outOutputData,
                frameCount: safeFrames
            )
        }

        guard ioStatus == noErr, let validIOProc = createdIOProc else {
            teardownLocked()
            let err = ProcessTapError.createIOProcFailed(ioStatus)
            state = .error(err.localizedDescription)
            throw err
        }
        ioProcID = validIOProc

        // 5. Start aggregate device IO.
        let startStatus = AudioDeviceStart(createdAggID, validIOProc)
        guard startStatus == noErr else {
            teardownLocked()
            if startStatus == -66748 {
                state = .permissionDenied
                throw ProcessTapError.permissionDenied
            }
            let err = ProcessTapError.startDeviceFailed(startStatus)
            state = .error(err.localizedDescription)
            throw err
        }

        installConfigurationListeners(outputDeviceID: outputDevice.id, aggregateID: createdAggID)
        logStartDiagnostics(outputDevice: outputDevice, tapID: createdTapID, aggregateID: createdAggID)

        state = .running(deviceName: outputDevice.name, sampleRate: sampleRate)
    }

    public func stop() {
        stateLock.lock()
        defer { stateLock.unlock() }
        teardownLocked()
        state = .stopped
    }

    public func updateProfile(_ profile: EQProfile) {
        stateLock.lock()
        currentProfile = profile
        let sr = activeSampleRate
        stateLock.unlock()

        dsp.update(profile: profile, sampleRate: sr)
    }

    public func setBypass(_ bypassed: Bool) {
        stateLock.lock()
        currentBypassed = bypassed
        stateLock.unlock()

        dsp.setBypass(bypassed)
    }

    // MARK: - Private Core Audio Helpers

    private func teardownLocked() {
        removeConfigurationListeners()
        if aggregateDeviceID != AudioObjectID(kAudioObjectUnknown), let proc = ioProcID {
            AudioDeviceStop(aggregateDeviceID, proc)
            AudioDeviceDestroyIOProcID(aggregateDeviceID, proc)
            ioProcID = nil
        }
        if aggregateDeviceID != AudioObjectID(kAudioObjectUnknown) {
            AudioHardwareDestroyAggregateDevice(aggregateDeviceID)
            aggregateDeviceID = AudioObjectID(kAudioObjectUnknown)
        }
        if tapID != AudioObjectID(kAudioObjectUnknown) {
            AudioHardwareDestroyProcessTap(tapID)
            tapID = AudioObjectID(kAudioObjectUnknown)
        }
        // Scrub filter delay memory immediately after stopping the tap.
        dsp.clearImmediately()
    }

    // MARK: - Configuration Monitoring & Diagnostics

    private func installConfigurationListeners(outputDeviceID: AudioObjectID, aggregateID: AudioObjectID) {
        let notify = onOutputConfigurationChange
        let watched: [(AudioObjectID, AudioObjectPropertySelector, AudioObjectPropertyScope, String)] = [
            (outputDeviceID, kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal, "output sample rate"),
            (outputDeviceID, kAudioDevicePropertyStreamConfiguration, kAudioObjectPropertyScopeOutput, "output stream layout"),
            (outputDeviceID, kAudioDevicePropertyDeviceIsAlive, kAudioObjectPropertyScopeGlobal, "output device alive"),
            (aggregateID, kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal, "aggregate sample rate")
        ]
        for (object, selector, scope, label) in watched {
            let block: AudioObjectPropertyListenerBlock = { _, _ in
                Self.log.notice("Configuration change: \(label, privacy: .public)")
                notify?(label)
            }
            addListener(object: object, selector: selector, scope: scope, block: block)
        }

        // Overload = the IOProc missed its deadline (audible crackle). Logged as evidence only.
        addListener(
            object: aggregateID,
            selector: kAudioDeviceProcessorOverload,
            scope: kAudioObjectPropertyScopeGlobal
        ) { _, _ in
            Self.log.error("IOProc overload on aggregate device")
        }
    }

    private func addListener(
        object: AudioObjectID,
        selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope,
        block: @escaping AudioObjectPropertyListenerBlock
    ) {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        if AudioObjectAddPropertyListenerBlock(object, &address, listenerQueue, block) == noErr {
            configurationListeners.append(ConfigurationListener(object: object, address: address, block: block))
        }
    }

    private func removeConfigurationListeners() {
        for var listener in configurationListeners {
            AudioObjectRemovePropertyListenerBlock(listener.object, &listener.address, listenerQueue, listener.block)
        }
        configurationListeners.removeAll()
    }

    private func logStartDiagnostics(outputDevice: AudioOutputDevice, tapID: AudioObjectID, aggregateID: AudioObjectID) {
        let tapRate = readTapFormat(tapID: tapID)?.mSampleRate ?? 0
        let aggRate = readNominalSampleRate(deviceID: aggregateID) ?? 0
        let rate = aggRate > 0 ? aggRate : outputDevice.sampleRate
        let buffer = readUInt32(aggregateID, kAudioDevicePropertyBufferFrameSize, kAudioObjectPropertyScopeGlobal) ?? 0
        let inFrames = (readUInt32(aggregateID, kAudioDevicePropertyLatency, kAudioObjectPropertyScopeInput) ?? 0)
            + (readUInt32(aggregateID, kAudioDevicePropertySafetyOffset, kAudioObjectPropertyScopeInput) ?? 0)
        let outFrames = (readUInt32(aggregateID, kAudioDevicePropertyLatency, kAudioObjectPropertyScopeOutput) ?? 0)
            + (readUInt32(aggregateID, kAudioDevicePropertySafetyOffset, kAudioObjectPropertyScopeOutput) ?? 0)
        let toMs: (UInt32) -> Int = { Int((Double($0) / rate * 1_000).rounded()) }

        Self.log.notice(
            "Engine started on \(outputDevice.name, privacy: .private(mask: .hash)) [\(outputDevice.transportLabel, privacy: .public)] device=\(Int(outputDevice.sampleRate), privacy: .public)Hz aggregate=\(Int(aggRate), privacy: .public)Hz tap=\(Int(tapRate), privacy: .public)Hz buffer=\(buffer, privacy: .public)fr/\(toMs(buffer), privacy: .public)ms inLatency=\(toMs(inFrames), privacy: .public)ms outLatency=\(toMs(outFrames), privacy: .public)ms"
        )
        if tapRate > 0, abs(tapRate - rate) > 1 {
            Self.log.error("Tap rate \(Int(tapRate), privacy: .public)Hz differs from aggregate \(Int(rate), privacy: .public)Hz: drift compensation is resampling")
        }
    }

    private func readTapFormat(tapID: AudioObjectID) -> AudioStreamBasicDescription? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioTapPropertyFormat,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var asbd = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        guard AudioObjectGetPropertyData(tapID, &addr, 0, nil, &size, &asbd) == noErr else { return nil }
        return asbd
    }

    private func readUInt32(
        _ object: AudioObjectID,
        _ selector: AudioObjectPropertySelector,
        _ scope: AudioObjectPropertyScope
    ) -> UInt32? {
        var addr = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(object, &addr, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private func readTapUID(tapID: AudioObjectID) -> String? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioTapPropertyUID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cfStr: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = withUnsafeMutablePointer(to: &cfStr) { ptr in
            AudioObjectGetPropertyData(tapID, &addr, 0, nil, &size, ptr)
        }
        guard status == noErr, let unmanaged = cfStr else { return nil }
        return unmanaged.takeRetainedValue() as String
    }

    private func readNominalSampleRate(deviceID: AudioObjectID) -> Double? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var sr: Float64 = 0
        var size = UInt32(MemoryLayout<Float64>.size)
        guard AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &sr) == noErr, sr > 0 else {
            return nil
        }
        return sr
    }
}
