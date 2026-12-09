import Foundation

/// Curated standard built-in presets with stable deterministic UUIDs.
public enum PresetLibrary {
    public static let flatID = UUID(uuidString: "11111111-1111-4111-8111-111111111101")!
    public static let balancedID = UUID(uuidString: "11111111-1111-4111-8111-111111111102")!
    public static let vocalClarityID = UUID(uuidString: "11111111-1111-4111-8111-111111111103")!
    public static let bassBoostID = UUID(uuidString: "11111111-1111-4111-8111-111111111104")!
    public static let trebleAirID = UUID(uuidString: "11111111-1111-4111-8111-111111111105")!
    public static let vShapeID = UUID(uuidString: "11111111-1111-4111-8111-111111111106")!
    public static let lateNightID = UUID(uuidString: "11111111-1111-4111-8111-111111111107")!
    public static let acousticStudioID = UUID(uuidString: "11111111-1111-4111-8111-111111111108")!

    public static let flat = EQProfile(
        id: flatID,
        name: "Flat",
        isBuiltIn: true,
        preampDB: 0.0,
        autoPreamp: false,
        balance: 0.0,
        limiterEnabled: true,
        bands: EQBand.standardGraphicBands(),
        notes: String(localized: "Neutral, linear response with no coloration.")
    )

    public static let balanced = EQProfile(
        id: balancedID,
        name: "Balanced",
        isBuiltIn: true,
        preampDB: 0.0,
        autoPreamp: true,
        balance: 0.0,
        limiterEnabled: true,
        bands: EQBand.standardGraphicBands(gains: [-1.0, -1.5, -1.0, 0.0, 0.5, 0.5, 1.5, 2.0, 1.5, 1.0]),
        notes: String(localized: "Slightly reduced low mids, more openness on vocals and highs.")
    )

    public static let vocalClarity = EQProfile(
        id: vocalClarityID,
        name: "Vocal Clarity",
        isBuiltIn: true,
        preampDB: 0.0,
        autoPreamp: true,
        balance: 0.0,
        limiterEnabled: true,
        bands: EQBand.standardGraphicBands(gains: [-2.5, -1.5, -1.0, 0.0, 1.0, 2.0, 3.0, 2.5, 0.5, -0.5]),
        notes: String(localized: "Tuned for speech, videos and podcasts.")
    )

    public static let bassBoost = EQProfile(
        id: bassBoostID,
        name: "Bass Boost",
        isBuiltIn: true,
        preampDB: 0.0,
        autoPreamp: true,
        balance: 0.0,
        limiterEnabled: true,
        bands: EQBand.standardGraphicBands(gains: [4.5, 4.0, 2.5, 1.0, 0.0, 0.0, 0.0, 0.5, 0.5, 0.0]),
        notes: String(localized: "Fuller sub-bass and bass with clipping protection.")
    )

    public static let trebleAir = EQProfile(
        id: trebleAirID,
        name: "Treble & Air",
        isBuiltIn: true,
        preampDB: 0.0,
        autoPreamp: true,
        balance: 0.0,
        limiterEnabled: true,
        bands: EQBand.standardGraphicBands(gains: [0.0, 0.0, 0.0, 0.0, 0.5, 1.0, 2.0, 3.0, 3.5, 4.0]),
        notes: String(localized: "More brilliance, detail and air in the high frequencies.")
    )

    public static let vShape = EQProfile(
        id: vShapeID,
        name: "V-Shape (Energetic)",
        isBuiltIn: true,
        preampDB: 0.0,
        autoPreamp: true,
        balance: 0.0,
        limiterEnabled: true,
        bands: EQBand.standardGraphicBands(gains: [3.5, 3.0, 1.5, -0.5, -1.5, -1.0, 1.0, 2.5, 3.5, 3.0]),
        notes: String(localized: "Lively signature with punchy bass and bright highs.")
    )

    public static let lateNight = EQProfile(
        id: lateNightID,
        name: "Late Night / Warm",
        isBuiltIn: true,
        preampDB: 0.0,
        autoPreamp: true,
        balance: 0.0,
        limiterEnabled: true,
        bands: EQBand.standardGraphicBands(gains: [2.0, 1.5, 1.0, 0.5, 0.0, -0.5, -1.0, -2.0, -3.0, -3.5]),
        notes: String(localized: "Relaxed, fatigue-free listening at low volume.")
    )

    public static let acousticStudio = EQProfile(
        id: acousticStudioID,
        name: "Acoustic / Studio",
        isBuiltIn: true,
        preampDB: 0.0,
        autoPreamp: true,
        balance: 0.0,
        limiterEnabled: true,
        bands: EQBand.standardGraphicBands(gains: [0.5, 0.5, 0.0, -0.5, 0.5, 1.0, 1.5, 1.5, 1.0, 0.5]),
        notes: String(localized: "Natural articulation for acoustic instruments and vocals.")
    )

    public static let all: [EQProfile] = [
        flat,
        balanced,
        vocalClarity,
        bassBoost,
        trebleAir,
        vShape,
        lateNight,
        acousticStudio
    ]
}
