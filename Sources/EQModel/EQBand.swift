import Foundation

/// A single parametric or graphic equalizer filter band.
public struct EQBand: Codable, Equatable, Hashable, Sendable, Identifiable {
    public static let minFrequency: Double = 20.0
    public static let maxFrequency: Double = 20_000.0
    public static let minGainDB: Double = -18.0
    public static let maxGainDB: Double = 18.0
    public static let minQ: Double = 0.1
    public static let maxQ: Double = 10.0

    public static let standardGraphicFrequencies: [Double] = [
        32, 64, 125, 250, 500, 1_000, 2_000, 4_000, 8_000, 16_000
    ]

    public var id: UUID
    public var frequency: Double
    public var gainDB: Double
    public var q: Double
    public var filterType: FilterType
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        frequency: Double,
        gainDB: Double = 0.0,
        q: Double = 1.41,
        filterType: FilterType = .peaking,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.frequency = min(max(frequency, Self.minFrequency), Self.maxFrequency)
        self.gainDB = min(max(gainDB, Self.minGainDB), Self.maxGainDB)
        self.q = min(max(q, Self.minQ), Self.maxQ)
        self.filterType = filterType
        self.isEnabled = isEnabled
    }

    /// Builds a 10-band graphic EQ preset from an array of gain values in dB.
    public static func standardGraphicBands(
        gains: [Double] = Array(repeating: 0.0, count: 10),
        q: Double = 1.41
    ) -> [EQBand] {
        standardGraphicFrequencies.enumerated().map { index, freq in
            let gain = index < gains.count ? gains[index] : 0.0
            return EQBand(frequency: freq, gainDB: gain, q: q, filterType: .peaking, isEnabled: true)
        }
    }

    /// Compact human-readable frequency label (e.g. "32 Hz", "1 kHz", "2.5 kHz").
    public var frequencyLabel: String {
        if frequency >= 1_000 {
            let khz = frequency / 1_000.0
            if abs(khz - khz.rounded()) < 0.05 {
                return "\(Int(khz.rounded())) kHz"
            }
            return String(format: "%.1f kHz", khz)
        }
        return "\(Int(frequency.rounded())) Hz"
    }
}
