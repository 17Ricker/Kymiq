import Foundation

/// Complete equalizer profile including bands, preamp, balance, and limiter settings.
public struct EQProfile: Codable, Equatable, Hashable, Sendable, Identifiable {
    public static let minPreampDB: Double = -18.0
    public static let maxPreampDB: Double = 12.0
    /// Upper bound on bands per profile: keeps the real-time DSP cost bounded.
    public static let maxBands = 16

    public var id: UUID
    public var name: String
    public var isBuiltIn: Bool
    public var preampDB: Double
    public var autoPreamp: Bool
    public var balance: Double
    public var limiterEnabled: Bool
    public var bands: [EQBand]
    public var notes: String?

    public init(
        id: UUID = UUID(),
        name: String,
        isBuiltIn: Bool = false,
        preampDB: Double = 0.0,
        autoPreamp: Bool = true,
        balance: Double = 0.0,
        limiterEnabled: Bool = true,
        bands: [EQBand] = EQBand.standardGraphicBands(),
        notes: String? = nil
    ) {
        self.id = id
        self.name = name
        self.isBuiltIn = isBuiltIn
        self.preampDB = safeClamp(preampDB, Self.minPreampDB, Self.maxPreampDB, fallback: 0)
        self.autoPreamp = autoPreamp
        self.balance = safeClamp(balance, -1.0, 1.0, fallback: 0)
        self.limiterEnabled = limiterEnabled
        self.bands = Array(bands.prefix(Self.maxBands))
        self.notes = notes
    }

    /// Returns the active preamp attenuation in dB, computing automatic headroom if `autoPreamp` is enabled.
    public func effectivePreampDB(sampleRate: Double = 44_100) -> Double {
        if autoPreamp {
            return BiquadMath.recommendedAutoPreampDB(for: bands, sampleRate: sampleRate)
        }
        return preampDB
    }

    /// Returns `true` when this profile performs no tonal, gain, or balance modification
    /// (so the audio tap can safely remain detached without changing sound).
    public func isIdentityPassThrough(sampleRate: Double = 44_100) -> Bool {
        if abs(balance) >= 0.001 { return false }
        for band in bands where band.isEnabled {
            if !band.filterType.usesGain { return false } // HPF / LPF always alter signal
            if abs(band.gainDB) >= 0.01 { return false }
        }
        if !autoPreamp && abs(preampDB) >= 0.01 { return false }
        return true
    }
}

// Decoding goes through `init` so imported presets and `state.json` can never bypass the limits above.
extension EQProfile {
    private enum CodingKeys: String, CodingKey {
        case id, name, isBuiltIn, preampDB, autoPreamp, balance, limiterEnabled, bands, notes
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(UUID.self, forKey: .id),
            name: try c.decode(String.self, forKey: .name),
            isBuiltIn: try c.decode(Bool.self, forKey: .isBuiltIn),
            preampDB: try c.decode(Double.self, forKey: .preampDB),
            autoPreamp: try c.decode(Bool.self, forKey: .autoPreamp),
            balance: try c.decode(Double.self, forKey: .balance),
            limiterEnabled: try c.decode(Bool.self, forKey: .limiterEnabled),
            bands: try c.decode([EQBand].self, forKey: .bands),
            notes: try c.decodeIfPresent(String.self, forKey: .notes)
        )
    }
}
