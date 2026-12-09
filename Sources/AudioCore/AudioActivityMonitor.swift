import CoreAudio
import Foundation

/// Event-driven monitor that detects whether any external macOS process is actively
/// playing audio output using Core Audio metadata only (zero audio capture, zero polling).
public final class AudioActivityMonitor: @unchecked Sendable {
    private let monitorQueue = DispatchQueue(label: "io.github.17ricker.kymiq.activity-monitor", qos: .userInitiated)
    private let queueKey = DispatchSpecificKey<UInt8>()
    private let queueKeyValue: UInt8 = 1

    private var processListListener: AudioObjectPropertyListenerBlock?
    private var perProcessListeners: [AudioObjectID: AudioObjectPropertyListenerBlock] = [:]
    private var reconcileTimer: DispatchSourceTimer?
    private var onChangeCallback: (@Sendable (_ hasActiveOutput: Bool) -> Void)?
    private var lastReportedActive: Bool?
    private var isMonitoring: Bool = false

    public init() {
        monitorQueue.setSpecific(key: queueKey, value: queueKeyValue)
    }

    deinit {
        stopMonitoring()
    }

    /// Synchronously checks whether any process other than Kymiq currently has active audio output.
    public func hasOtherActiveAudioOutput() -> Bool {
        _ = AudioDeviceManager.defaultOutputDeviceID()
        let myPID = ProcessInfo.processInfo.processIdentifier
        let processObjects = fetchNonSelfProcessObjects(myPID: myPID)
        return processObjects.contains { isProcessRunningOutput($0) }
    }

    /// Starts observing Core Audio process objects and their `IsRunningOutput` flags.
    public func startMonitoring(onChange: @escaping @Sendable (_ hasActiveOutput: Bool) -> Void) {
        _ = AudioDeviceManager.defaultOutputDeviceID()

        performOnQueueSync {
            stopMonitoringLocked()

            onChangeCallback = onChange
            isMonitoring = true
            lastReportedActive = nil

            var listAddress = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyProcessObjectList,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            let listBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                guard let self, self.isMonitoring else { return }
                self.syncProcessListenersAndEvaluateLocked()
            }
            if AudioObjectAddPropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject),
                &listAddress,
                monitorQueue,
                listBlock
            ) == noErr {
                processListListener = listBlock
            }

            syncProcessListenersAndEvaluateLocked()

            // Fallback safety timer in case Core Audio suppresses or misses a process-running notification.
            let timer = DispatchSource.makeTimerSource(queue: monitorQueue)
            timer.schedule(deadline: .now() + .seconds(2), repeating: .seconds(2), leeway: .milliseconds(500))
            timer.setEventHandler { [weak self] in
                guard let self, self.isMonitoring else { return }
                self.syncProcessListenersAndEvaluateLocked()
            }
            timer.resume()
            reconcileTimer = timer
        }
    }

    /// Stops all Core Audio process listeners cleanly.
    public func stopMonitoring() {
        performOnQueueSync {
            stopMonitoringLocked()
        }
    }

    // MARK: - Private Queue-Isolated Helpers

    private func performOnQueueSync(_ work: () -> Void) {
        if DispatchQueue.getSpecific(key: queueKey) == queueKeyValue {
            work()
        } else {
            monitorQueue.sync(execute: work)
        }
    }

    private func stopMonitoringLocked() {
        isMonitoring = false

        reconcileTimer?.cancel()
        reconcileTimer = nil

        if let listBlock = processListListener {
            var listAddress = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyProcessObjectList,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject),
                &listAddress,
                monitorQueue,
                listBlock
            )
            processListListener = nil
        }

        var runningAddr = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyIsRunning,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        for (processObj, block) in perProcessListeners {
            AudioObjectRemovePropertyListenerBlock(processObj, &runningAddr, monitorQueue, block)
        }
        perProcessListeners.removeAll()
        onChangeCallback = nil
        lastReportedActive = nil
    }

    private func syncProcessListenersAndEvaluateLocked() {
        guard isMonitoring else { return }

        let myPID = ProcessInfo.processInfo.processIdentifier
        let currentObjects = Set(fetchNonSelfProcessObjects(myPID: myPID))

        // Core Audio notifies on `kAudioProcessPropertyIsRunning`, while we evaluate `kAudioProcessPropertyIsRunningOutput`.
        var runningAddr = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyIsRunning,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        // Remove listeners for processes that exited.
        let disappeared = perProcessListeners.keys.filter { !currentObjects.contains($0) }
        for obj in disappeared {
            if let block = perProcessListeners.removeValue(forKey: obj) {
                AudioObjectRemovePropertyListenerBlock(obj, &runningAddr, monitorQueue, block)
            }
        }

        // Add listeners for newly created audio processes.
        for obj in currentObjects where perProcessListeners[obj] == nil {
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                guard let self, self.isMonitoring else { return }
                self.evaluateAndNotifyLocked()
            }
            if AudioObjectAddPropertyListenerBlock(obj, &runningAddr, monitorQueue, block) == noErr {
                perProcessListeners[obj] = block
            }
        }

        evaluateAndNotifyLocked()
    }

    private func evaluateAndNotifyLocked() {
        guard isMonitoring else { return }

        let trackedObjects = Array(perProcessListeners.keys)
        let active = trackedObjects.contains { isProcessRunningOutput($0) }

        if lastReportedActive != active {
            lastReportedActive = active
            let callback = onChangeCallback
            callback?(active)
        }
    }

    private func fetchNonSelfProcessObjects(myPID: pid_t) -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size
        ) == noErr, size > 0 else {
            return []
        }

        let count = Int(size) / MemoryLayout<AudioObjectID>.size
        var objects = [AudioObjectID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &objects
        ) == noErr else {
            return []
        }

        return objects.filter { obj in
            guard let pid = readProcessPID(obj), pid > 0, pid != myPID else {
                return false
            }
            return true
        }
    }

    private func readProcessPID(_ processObject: AudioObjectID) -> pid_t? {
        var pid: pid_t = 0
        var size = UInt32(MemoryLayout<pid_t>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyPID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(processObject, &address, 0, nil, &size, &pid) == noErr else {
            return nil
        }
        return pid
    }

    private func isProcessRunningOutput(_ processObject: AudioObjectID) -> Bool {
        var running: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyIsRunningOutput,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(processObject, &address, 0, nil, &size, &running) == noErr else {
            return false
        }
        return running != 0
    }
}
