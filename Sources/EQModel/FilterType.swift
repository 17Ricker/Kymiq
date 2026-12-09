import Foundation

/// Supported biquad filter topologies for parametric and graphic equalization.
public enum FilterType: String, Codable, CaseIterable, Sendable, Identifiable {
    case peaking
    case lowShelf
    case highShelf
    case lowPass
    case highPass

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .peaking: return "Peaking"
        case .lowShelf: return "Low Shelf"
        case .highShelf: return "High Shelf"
        case .lowPass: return "Low Pass"
        case .highPass: return "High Pass"
        }
    }

    public var shortCode: String {
        switch self {
        case .peaking: return "PK"
        case .lowShelf: return "LS"
        case .highShelf: return "HS"
        case .lowPass: return "LP"
        case .highPass: return "HP"
        }
    }

    /// Code used in EqualizerAPO / AutoEQ `.txt` filter specifications.
    public var apoCode: String {
        switch self {
        case .peaking: return "PK"
        case .lowShelf: return "LSC"
        case .highShelf: return "HSC"
        case .lowPass: return "LP"
        case .highPass: return "HP"
        }
    }

    /// Whether this filter type uses a gain parameter in dB.
    public var usesGain: Bool {
        switch self {
        case .peaking, .lowShelf, .highShelf:
            return true
        case .lowPass, .highPass:
            return false
        }
    }
}
