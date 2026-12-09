import EQModel
import Foundation

/// Serializable application state persisted between launches.
public struct PersistedState: Codable, Equatable, Sendable {
    public var customProfiles: [EQProfile]
    public var activeProfileID: UUID
    public var isEQEnabled: Bool
    public var autoSwitchPerDevice: Bool
    public var smartAutoSleep: Bool
    public var deviceProfileMap: [String: UUID]
    public var knownDeviceNames: [String: String]

    public init(
        customProfiles: [EQProfile] = [],
        activeProfileID: UUID = PresetLibrary.flatID,
        isEQEnabled: Bool = true,
        autoSwitchPerDevice: Bool = true,
        smartAutoSleep: Bool = true,
        deviceProfileMap: [String: UUID] = [:],
        knownDeviceNames: [String: String] = [:]
    ) {
        self.customProfiles = customProfiles
        self.activeProfileID = activeProfileID
        self.isEQEnabled = isEQEnabled
        self.autoSwitchPerDevice = autoSwitchPerDevice
        self.smartAutoSleep = smartAutoSleep
        self.deviceProfileMap = deviceProfileMap
        self.knownDeviceNames = knownDeviceNames
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.customProfiles = try container.decodeIfPresent([EQProfile].self, forKey: .customProfiles) ?? []
        self.activeProfileID = try container.decodeIfPresent(UUID.self, forKey: .activeProfileID) ?? PresetLibrary.flatID
        self.isEQEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEQEnabled) ?? true
        self.autoSwitchPerDevice = try container.decodeIfPresent(Bool.self, forKey: .autoSwitchPerDevice) ?? true
        self.smartAutoSleep = try container.decodeIfPresent(Bool.self, forKey: .smartAutoSleep) ?? true
        self.deviceProfileMap = try container.decodeIfPresent([String: UUID].self, forKey: .deviceProfileMap) ?? [:]
        self.knownDeviceNames = try container.decodeIfPresent([String: String].self, forKey: .knownDeviceNames) ?? [:]
    }
}
