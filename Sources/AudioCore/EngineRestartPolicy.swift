import Foundation

/// The output-device configuration an engine instance was built for.
public struct EngineConfiguration: Equatable, Sendable {
    public let deviceUID: String
    public let sampleRate: Double
    public let outputChannels: Int

    public init(deviceUID: String, sampleRate: Double, outputChannels: Int) {
        self.deviceUID = deviceUID
        self.sampleRate = sampleRate
        self.outputChannels = outputChannels
    }

    public init(device: AudioOutputDevice) {
        self.init(deviceUID: device.uid, sampleRate: device.sampleRate, outputChannels: device.outputChannels)
    }
}

public enum EngineRestartReason: Equatable, Sendable, CustomStringConvertible {
    case deviceLost
    case deviceChanged
    case sampleRateChanged(from: Double, to: Double)
    case channelLayoutChanged

    public var description: String {
        switch self {
        case .deviceLost: return "device lost"
        case .deviceChanged: return "default output changed"
        case let .sampleRateChanged(from, to): return "sample rate \(Int(from)) → \(Int(to)) Hz"
        case .channelLayoutChanged: return "channel layout changed"
        }
    }
}

/// Decides whether a running tap/aggregate pair no longer matches the physical output device.
/// The aggregate and the tap are bound to the format they were created with, so any change here
/// needs a full rebuild (the same thing a manual EQ off/on does).
public enum EngineRestartPolicy {
    public static func restartReason(
        running: EngineConfiguration?,
        current: AudioOutputDevice?
    ) -> EngineRestartReason? {
        guard let running else { return nil }
        guard let current else { return .deviceLost }
        if current.uid != running.deviceUID { return .deviceChanged }
        if abs(current.sampleRate - running.sampleRate) > 1.0 {
            return .sampleRateChanged(from: running.sampleRate, to: current.sampleRate)
        }
        if current.outputChannels != running.outputChannels { return .channelLayoutChanged }
        return nil
    }
}
