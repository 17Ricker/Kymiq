import AppKit
import AudioCore
import EQModel
import Foundation
import Observation
import Persistence
import os

/// Central observable state controller bridging the UI, persistence, and real-time audio engine.
@MainActor
@Observable
public final class AppController {
    public let builtInProfiles: [EQProfile] = PresetLibrary.all
    public private(set) var customProfiles: [EQProfile] = []
    public private(set) var selectedProfileID: UUID = PresetLibrary.flatID
    public var workingProfile: EQProfile = PresetLibrary.flat
    public private(set) var hasUnsavedChanges: Bool = false
    public private(set) var cachedEffectivePreampDB: Double = 0.0
    public private(set) var cachedIsIdentityPassThrough: Bool = true

    public private(set) var isEQEnabled: Bool = true
    public private(set) var engineState: EngineState = .stopped
    public private(set) var activeOutputDevice: AudioOutputDevice?
    public private(set) var availableDevices: [AudioOutputDevice] = []

    public var autoSwitchPerDevice: Bool = true
    public var smartAutoSleep: Bool = true
    public private(set) var hasActiveSystemAudio: Bool = false
    public private(set) var deviceProfileMap: [String: UUID] = [:]
    public private(set) var knownDeviceNames: [String: String] = [:]
    public var launchAtLogin: Bool = false
    public private(set) var lastErrorMessage: String?

    public var allProfiles: [EQProfile] {
        builtInProfiles + customProfiles
    }

    public var selectedProfile: EQProfile? {
        allProfiles.first { $0.id == selectedProfileID }
    }

    private let store: ProfileStore
    private let deviceManager: AudioDeviceManager
    private let activityMonitor: AudioActivityMonitor
    private let engine: ProcessTapEngine
    private let loginItemManager: LoginItemManager
    private let idleSleepDelay: Duration
    private var isSystemSleeping: Bool = false
    private var deviceChangeTask: Task<Void, Never>?
    private var idleSleepTask: Task<Void, Never>?
    private var wakeTask: Task<Void, Never>?
    private var settleStartTask: Task<Void, Never>?
    private var bluetoothSettleAnchor: ContinuousClock.Instant?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var runningConfiguration: EngineConfiguration?
    private static let log = Logger(subsystem: "io.github.17ricker.kymiq", category: "controller")

    public init(
        store: ProfileStore = ProfileStore(),
        deviceManager: AudioDeviceManager = AudioDeviceManager(),
        activityMonitor: AudioActivityMonitor = AudioActivityMonitor(),
        engine: ProcessTapEngine = ProcessTapEngine(),
        loginItemManager: LoginItemManager = LoginItemManager(),
        idleSleepDelay: Duration = .seconds(3),
        autoStartEngine: Bool = true
    ) {
        self.store = store
        self.deviceManager = deviceManager
        self.activityMonitor = activityMonitor
        self.engine = engine
        self.loginItemManager = loginItemManager
        self.idleSleepDelay = idleSleepDelay
        engine.onOutputConfigurationChange = { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleDeviceChangeHandling()
            }
        }

        let persisted = store.load()
        self.customProfiles = persisted.customProfiles
        self.isEQEnabled = persisted.isEQEnabled
        self.autoSwitchPerDevice = persisted.autoSwitchPerDevice
        self.smartAutoSleep = persisted.smartAutoSleep
        self.deviceProfileMap = persisted.deviceProfileMap
        self.knownDeviceNames = persisted.knownDeviceNames
        self.launchAtLogin = loginItemManager.isEnabled

        let initialProfile = (builtInProfiles + persisted.customProfiles)
            .first { $0.id == persisted.activeProfileID } ?? PresetLibrary.flat
        self.selectedProfileID = initialProfile.id
        self.workingProfile = initialProfile
        self.hasUnsavedChanges = false

        refreshDevices()

        if autoStartEngine {
            startMonitoringDevices()
            startMonitoringActivity()
            observeSleepWakeNotifications()
            applyDeviceRuleIfNeeded(for: activeOutputDevice)
            reconcileEngineState(immediateStandby: true)
        }
    }

    // MARK: - Engine Lifecycle

    public func toggleEQEnabled(_ enabled: Bool) {
        isEQEnabled = enabled
        lastErrorMessage = nil

        if enabled, case .permissionDenied = engineState {
            engineState = .stopped
        }

        reconcileEngineState(immediateStandby: true)
        persistState()
    }

    public func startOrRestartEngine() {
        idleSleepTask?.cancel()
        idleSleepTask = nil
        refreshDevices()
        guard let outputDevice = activeOutputDevice else {
            engine.stop()
            runningConfiguration = nil
            engineState = .error(String(localized: "No audio output device found."))
            lastErrorMessage = String(localized: "No audio output device found.")
            return
        }

        do {
            try engine.start(
                outputDevice: outputDevice,
                profile: workingProfile,
                bypassed: !isEQEnabled
            )
            // Re-read after start: building the aggregate can itself move the device's rate,
            // and a stale snapshot would trigger one useless rebuild.
            let settled = deviceManager.defaultOutputDevice() ?? outputDevice
            runningConfiguration = EngineConfiguration(device: settled)
            engineState = engine.state
            lastErrorMessage = nil
        } catch {
            runningConfiguration = nil
            engineState = engine.state
            lastErrorMessage = error.localizedDescription
        }
    }

    public func shutdown() {
        deviceChangeTask?.cancel()
        deviceChangeTask = nil
        settleStartTask?.cancel()
        settleStartTask = nil
        idleSleepTask?.cancel()
        idleSleepTask = nil
        wakeTask?.cancel()
        wakeTask = nil

        let center = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            center.removeObserver(observer)
        }
        workspaceObservers.removeAll()

        activityMonitor.stopMonitoring()
        deviceManager.stopMonitoring()
        engine.stop()
        runningConfiguration = nil
        engineState = .stopped
    }

    // MARK: - Profile Selection & Management

    public func selectProfile(id: UUID) {
        guard let profile = allProfiles.first(where: { $0.id == id }) else { return }
        selectedProfileID = profile.id
        workingProfile = profile
        hasUnsavedChanges = false

        if autoSwitchPerDevice, let uid = activeOutputDevice?.uid {
            deviceProfileMap[uid] = profile.id
        }

        refreshDerivedProfileState()
        reconcileEngineState(immediateStandby: true)
        persistState()
    }

    /// Updates an existing custom profile in-place. Returns `false` if the selected profile is built-in.
    @discardableResult
    public func saveCurrentProfile() -> Bool {
        guard let idx = customProfiles.firstIndex(where: { $0.id == selectedProfileID }) else {
            return false
        }
        var updated = workingProfile
        updated.id = selectedProfileID
        updated.isBuiltIn = false
        customProfiles[idx] = updated
        workingProfile = updated
        hasUnsavedChanges = false
        refreshDerivedProfileState()
        persistState()
        return true
    }

    public func saveAsNewProfile(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? String(localized: "Custom Profile") : trimmed
        var newProfile = workingProfile
        newProfile.id = UUID()
        newProfile.name = finalName
        newProfile.isBuiltIn = false

        customProfiles.append(newProfile)
        selectedProfileID = newProfile.id
        workingProfile = newProfile
        hasUnsavedChanges = false

        if autoSwitchPerDevice, let uid = activeOutputDevice?.uid {
            deviceProfileMap[uid] = newProfile.id
        }
        refreshDerivedProfileState()
        persistState()
    }

    public func duplicateProfile(_ profile: EQProfile) {
        var copy = profile
        copy.id = UUID()
        copy.isBuiltIn = false
        copy.name = String(localized: "\(profile.name) (Copy)")
        customProfiles.append(copy)
        selectedProfileID = copy.id
        workingProfile = copy
        hasUnsavedChanges = false
        refreshDerivedProfileState()
        reconcileEngineState(immediateStandby: true)
        persistState()
    }

    public func renameProfile(id: UUID, newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let idx = customProfiles.firstIndex(where: { $0.id == id }) else { return }
        customProfiles[idx].name = trimmed
        if selectedProfileID == id {
            workingProfile.name = trimmed
        }
        persistState()
    }

    public func deleteProfile(id: UUID) {
        customProfiles.removeAll { $0.id == id }
        for (uid, mappedID) in deviceProfileMap where mappedID == id {
            deviceProfileMap.removeValue(forKey: uid)
        }
        if selectedProfileID == id {
            selectProfile(id: PresetLibrary.flatID)
        } else {
            persistState()
        }
    }

    public func resetToSelectedProfile() {
        if let profile = selectedProfile {
            workingProfile = profile
            hasUnsavedChanges = false
            refreshDerivedProfileState()
            reconcileEngineState(immediateStandby: true)
        }
    }

    public func resetToFlat() {
        selectProfile(id: PresetLibrary.flatID)
    }

    // MARK: - Band & Parameter Editing

    public func updateBand(_ band: EQBand) {
        guard let idx = workingProfile.bands.firstIndex(where: { $0.id == band.id }),
              workingProfile.bands[idx] != band else { return }
        workingProfile.bands[idx] = band
        markWorkingProfileDirtyAndApply()
    }

    public func addBand() {
        guard workingProfile.bands.count < AutoEQParser.maxSupportedBands else { return }
        let newBand = EQBand(frequency: 1_000, gainDB: 0.0, q: 1.41, filterType: .peaking, isEnabled: true)
        workingProfile.bands.append(newBand)
        markWorkingProfileDirtyAndApply()
    }

    public func removeBand(id: UUID) {
        guard workingProfile.bands.count > 1 else { return }
        workingProfile.bands.removeAll { $0.id == id }
        markWorkingProfileDirtyAndApply()
    }

    public func resetTo10BandGraphic() {
        workingProfile.bands = EQBand.standardGraphicBands()
        markWorkingProfileDirtyAndApply()
    }

    public func setPreamp(_ db: Double) {
        let clamped = min(max(db, EQProfile.minPreampDB), EQProfile.maxPreampDB)
        guard workingProfile.autoPreamp || abs(workingProfile.preampDB - clamped) > 1e-6 else { return }
        workingProfile.preampDB = clamped
        workingProfile.autoPreamp = false
        markWorkingProfileDirtyAndApply()
    }

    public func setAutoPreamp(_ enabled: Bool) {
        guard workingProfile.autoPreamp != enabled else { return }
        workingProfile.autoPreamp = enabled
        markWorkingProfileDirtyAndApply()
    }

    public func setBalance(_ value: Double) {
        let clamped = min(max(value, -1.0), 1.0)
        guard abs(workingProfile.balance - clamped) > 1e-6 else { return }
        workingProfile.balance = clamped
        markWorkingProfileDirtyAndApply()
    }

    public func setLimiter(_ enabled: Bool) {
        guard workingProfile.limiterEnabled != enabled else { return }
        workingProfile.limiterEnabled = enabled
        markWorkingProfileDirtyAndApply()
    }

    // MARK: - Import / Export

    public func importAutoEQText(_ text: String, name: String) throws {
        let imported = try AutoEQParser.parseEqualizerAPO(text, profileName: name)
        customProfiles.append(imported)
        selectProfile(id: imported.id)
    }

    public func importJSONData(_ data: Data) throws {
        let imported = try AutoEQParser.parseJSON(data)
        customProfiles.append(imported)
        selectProfile(id: imported.id)
    }

    public func exportActiveProfileAPO() -> String {
        let sr = activeOutputDevice?.sampleRate ?? 44_100
        return AutoEQParser.exportEqualizerAPO(workingProfile, sampleRate: sr)
    }

    public func exportActiveProfileJSON() throws -> Data {
        try AutoEQParser.exportJSON(workingProfile)
    }

    // MARK: - Device Rules & System Integration

    public func setAutoSwitchPerDevice(_ enabled: Bool) {
        autoSwitchPerDevice = enabled
        if enabled {
            applyDeviceRuleIfNeeded(for: activeOutputDevice)
        }
        reconcileEngineState(immediateStandby: true)
        persistState()
    }

    public func setSmartAutoSleep(_ enabled: Bool) {
        smartAutoSleep = enabled
        reconcileEngineState(immediateStandby: true)
        persistState()
    }

    public func assignProfile(_ profileID: UUID?, toDeviceUID uid: String) {
        if let profileID {
            deviceProfileMap[uid] = profileID
            if activeOutputDevice?.uid == uid, autoSwitchPerDevice {
                selectProfile(id: profileID)
                return
            }
        } else {
            deviceProfileMap.removeValue(forKey: uid)
        }
        persistState()
    }

    public func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try loginItemManager.setEnabled(enabled)
            launchAtLogin = enabled
            lastErrorMessage = nil
        } catch {
            launchAtLogin = loginItemManager.isEnabled
            lastErrorMessage = String(localized: "Couldn't update Launch at Login: \(error.localizedDescription)")
        }
    }

    public func openAudioCapturePrivacySettings() {
        let candidates = [
            "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture",
            "x-apple.systempreferences:com.apple.preference.security?Privacy"
        ]
        for str in candidates {
            if let url = URL(string: str), NSWorkspace.shared.open(url) {
                return
            }
        }
    }

    // MARK: - Private Helpers

    private func refreshDerivedProfileState() {
        let sr = activeOutputDevice?.sampleRate ?? 44_100
        let newPassThrough = workingProfile.isIdentityPassThrough(sampleRate: sr)
        let newPreamp = (newPassThrough && workingProfile.autoPreamp)
            ? 0.0
            : workingProfile.effectivePreampDB(sampleRate: sr)
        if abs(cachedEffectivePreampDB - newPreamp) > 1e-6 {
            cachedEffectivePreampDB = newPreamp
        }
        if cachedIsIdentityPassThrough != newPassThrough {
            cachedIsIdentityPassThrough = newPassThrough
        }
    }

    private func markWorkingProfileDirtyAndApply() {
        if let base = selectedProfile {
            hasUnsavedChanges = (workingProfile != base)
        } else {
            hasUnsavedChanges = true
        }
        refreshDerivedProfileState()
        reconcileEngineState(immediateStandby: true)
    }

    private func refreshDevices() {
        availableDevices = deviceManager.allOutputDevices()
        activeOutputDevice = deviceManager.defaultOutputDevice()
        for dev in availableDevices {
            knownDeviceNames[dev.uid] = dev.name
        }
        if let active = activeOutputDevice {
            knownDeviceNames[active.uid] = active.name
        }
        refreshDerivedProfileState()
    }

    private func startMonitoringDevices() {
        deviceManager.startMonitoring { [weak self] in
            Task { @MainActor [weak self] in
                self?.scheduleDeviceChangeHandling()
            }
        }
    }

    private func startMonitoringActivity() {
        hasActiveSystemAudio = activityMonitor.hasOtherActiveAudioOutput()
        activityMonitor.startMonitoring { [weak self] isActive in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if isActive && !self.hasActiveSystemAudio {
                    self.bluetoothSettleAnchor = .now
                }
                self.hasActiveSystemAudio = isActive
                self.reconcileEngineState(immediateStandby: false)
            }
        }
    }

    private func observeSleepWakeNotifications() {
        let center = NSWorkspace.shared.notificationCenter
        let willSleep = center.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleSystemWillSleep()
            }
        }
        let didWake = center.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleSystemDidWake()
            }
        }
        workspaceObservers = [willSleep, didWake]
    }

    private func handleSystemWillSleep() {
        isSystemSleeping = true
        wakeTask?.cancel()
        wakeTask = nil
        reconcileEngineState(immediateStandby: true)
    }

    private func handleSystemDidWake() {
        isSystemSleeping = false
        wakeTask?.cancel()
        wakeTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled, let self else { return }
            self.refreshDevices()
            self.startMonitoringDevices()
            self.startMonitoringActivity()
            self.reconcileEngineState(immediateStandby: true)
        }
    }

    private func reconcileEngineState(immediateStandby: Bool) {
        settleStartTask?.cancel()
        settleStartTask = nil

        if isSystemSleeping {
            idleSleepTask?.cancel()
            idleSleepTask = nil
            engine.stop()
            runningConfiguration = nil
            engineState = .standby(.systemSleeping)
            return
        }

        if !isEQEnabled {
            idleSleepTask?.cancel()
            idleSleepTask = nil
            engine.stop()
            runningConfiguration = nil
            engineState = .stopped
            lastErrorMessage = nil
            return
        }

        if case .permissionDenied = engineState {
            idleSleepTask?.cancel()
            idleSleepTask = nil
            return
        }

        if smartAutoSleep && cachedIsIdentityPassThrough {
            idleSleepTask?.cancel()
            idleSleepTask = nil
            engine.stop()
            runningConfiguration = nil
            engineState = .standby(.flatProfile)
            lastErrorMessage = nil
            return
        }

        if smartAutoSleep && !hasActiveSystemAudio {
            if case .running = engineState {
                if immediateStandby {
                    idleSleepTask?.cancel()
                    idleSleepTask = nil
                    engine.stop()
                    runningConfiguration = nil
                    engineState = .standby(.noAudioPlaying)
                } else if idleSleepTask == nil {
                    idleSleepTask = Task { [weak self] in
                        guard let self else { return }
                        try? await Task.sleep(for: self.idleSleepDelay)
                        guard !Task.isCancelled else { return }
                        self.idleSleepTask = nil
                        guard self.smartAutoSleep,
                              !self.hasActiveSystemAudio,
                              self.isEQEnabled,
                              !self.isSystemSleeping else { return }
                        self.engine.stop()
                        self.runningConfiguration = nil
                        self.engineState = .standby(.noAudioPlaying)
                    }
                }
            } else {
                idleSleepTask?.cancel()
                idleSleepTask = nil
                engine.stop()
                runningConfiguration = nil
                engineState = .standby(.noAudioPlaying)
                lastErrorMessage = nil
            }
            return
        }

        idleSleepTask?.cancel()
        idleSleepTask = nil

        let restartReason = EngineRestartPolicy.restartReason(
            running: runningConfiguration,
            current: activeOutputDevice
        )
        if case .running = engineState, restartReason == nil {
            engine.setBypass(false)
            engine.updateProfile(workingProfile)
        } else {
            let wait = BluetoothStartGate.remainingDelay(
                isBluetooth: activeOutputDevice?.isBluetooth ?? false,
                anchor: bluetoothSettleAnchor,
                now: .now
            )
            if wait > .zero {
                if case .running = engineState {
                    engine.stop()
                    runningConfiguration = nil
                    engineState = .standby(.noAudioPlaying)
                }
                Self.log.notice("Deferring engine start by \(wait.components.seconds * 1000 + wait.components.attoseconds / 1_000_000_000_000_000, privacy: .public) ms: Bluetooth link settling")
                settleStartTask = Task { [weak self] in
                    try? await Task.sleep(for: wait)
                    guard !Task.isCancelled, let self else { return }
                    self.reconcileEngineState(immediateStandby: false)
                }
                return
            }
            if let restartReason {
                Self.log.notice("Rebuilding engine: \(restartReason.description, privacy: .public)")
            }
            startOrRestartEngine()
        }
    }

    private func scheduleDeviceChangeHandling() {
        deviceChangeTask?.cancel()
        deviceChangeTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled, let self else { return }
            self.handleOutputDeviceChanged()
        }
    }

    private func handleOutputDeviceChanged() {
        let previousUID = activeOutputDevice?.uid
        refreshDevices()

        let currentUID = activeOutputDevice?.uid

        if previousUID != currentUID {
            bluetoothSettleAnchor = .now
            applyDeviceRuleIfNeeded(for: activeOutputDevice)
        }

        reconcileEngineState(immediateStandby: true)
        persistState()
    }

    private func applyDeviceRuleIfNeeded(for device: AudioOutputDevice?) {
        guard autoSwitchPerDevice, let uid = device?.uid,
              let mappedID = deviceProfileMap[uid],
              let mappedProfile = allProfiles.first(where: { $0.id == mappedID }) else {
            return
        }
        selectedProfileID = mappedProfile.id
        workingProfile = mappedProfile
        hasUnsavedChanges = false
        refreshDerivedProfileState()
        engine.updateProfile(workingProfile)
    }

    private func persistState() {
        let state = PersistedState(
            customProfiles: customProfiles,
            activeProfileID: selectedProfileID,
            isEQEnabled: isEQEnabled,
            autoSwitchPerDevice: autoSwitchPerDevice,
            smartAutoSleep: smartAutoSleep,
            deviceProfileMap: deviceProfileMap,
            knownDeviceNames: knownDeviceNames
        )
        try? store.save(state)
    }
}
