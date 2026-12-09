import EQModel
import XCTest

final class EQModelTests: XCTestCase {
    func testFlatResponseIsZeroDBAcrossSpectrum() {
        let bands = EQBand.standardGraphicBands()
        for freq in [20.0, 100.0, 1_000.0, 8_000.0, 18_000.0] {
            let db = BiquadMath.compositeMagnitudeDB(bands: bands, preampDB: 0.0, at: freq, sampleRate: 44_100)
            XCTAssertEqual(db, 0.0, accuracy: 1e-6)
        }
    }

    func testPeakingFilterBoostsTargetFrequency() {
        let band = EQBand(frequency: 1_000, gainDB: 6.0, q: 1.41, filterType: .peaking, isEnabled: true)
        let coeff = BiquadMath.coefficients(for: band, sampleRate: 48_000)

        let atTarget = BiquadMath.magnitudeDB(of: coeff, at: 1_000, sampleRate: 48_000)
        let atLow = BiquadMath.magnitudeDB(of: coeff, at: 40, sampleRate: 48_000)
        let atHigh = BiquadMath.magnitudeDB(of: coeff, at: 16_000, sampleRate: 48_000)

        XCTAssertEqual(atTarget, 6.0, accuracy: 0.05)
        XCTAssertEqual(atLow, 0.0, accuracy: 0.1)
        XCTAssertEqual(atHigh, 0.0, accuracy: 0.1)
    }

    func testLowShelfAndHighPassShapes() {
        let shelf = EQBand(frequency: 100, gainDB: 6.0, q: 0.707, filterType: .lowShelf, isEnabled: true)
        let shelfCoeff = BiquadMath.coefficients(for: shelf, sampleRate: 48_000)
        XCTAssertEqual(BiquadMath.magnitudeDB(of: shelfCoeff, at: 20, sampleRate: 48_000), 6.0, accuracy: 0.3)
        XCTAssertEqual(BiquadMath.magnitudeDB(of: shelfCoeff, at: 10_000, sampleRate: 48_000), 0.0, accuracy: 0.1)

        let hp = EQBand(frequency: 200, gainDB: 0.0, q: 0.707, filterType: .highPass, isEnabled: true)
        let hpCoeff = BiquadMath.coefficients(for: hp, sampleRate: 48_000)
        XCTAssertLessThan(BiquadMath.magnitudeDB(of: hpCoeff, at: 30, sampleRate: 48_000), -25.0)
        XCTAssertEqual(BiquadMath.magnitudeDB(of: hpCoeff, at: 5_000, sampleRate: 48_000), 0.0, accuracy: 0.1)
    }

    func testRecommendedAutoPreamp() {
        let flat = EQBand.standardGraphicBands()
        XCTAssertEqual(BiquadMath.recommendedAutoPreampDB(for: flat), 0.0, accuracy: 1e-6)

        let boosted = [EQBand(frequency: 1_000, gainDB: 6.0, q: 1.41, filterType: .peaking, isEnabled: true)]
        let preamp = BiquadMath.recommendedAutoPreampDB(for: boosted, sampleRate: 44_100)
        XCTAssertEqual(preamp, -6.0, accuracy: 0.2)
    }

    func testAutoEQParseAndExportRoundTrip() throws {
        let apoText = """
        # Headphones Harman Target
        Preamp: -4.2 dB
        Filter 1: ON LSC Fc 105 Hz Gain 3.8 dB Q 0.71
        Filter 2: ON PK Fc 2400 Hz Gain 4.1 dB Q 1.80
        Filter 3: OFF HSC Fc 8000 Hz Gain -1.5 dB Q 0.70
        """

        let parsed = try AutoEQParser.parseEqualizerAPO(apoText, profileName: "Headphones Harman")
        XCTAssertEqual(parsed.name, "Headphones Harman")
        XCTAssertEqual(parsed.preampDB, -4.2, accuracy: 1e-6)
        XCTAssertFalse(parsed.autoPreamp)
        XCTAssertEqual(parsed.bands.count, 3)
        XCTAssertEqual(parsed.bands[0].filterType, .lowShelf)
        XCTAssertEqual(parsed.bands[1].frequency, 2_400, accuracy: 1e-6)
        XCTAssertEqual(parsed.bands[1].q, 1.80, accuracy: 1e-6)
        XCTAssertFalse(parsed.bands[2].isEnabled)

        let exported = AutoEQParser.exportEqualizerAPO(parsed)
        let reparsed = try AutoEQParser.parseEqualizerAPO(exported, profileName: "Headphones Harman")
        XCTAssertEqual(reparsed.preampDB, parsed.preampDB, accuracy: 0.1)
        XCTAssertEqual(reparsed.bands.count, parsed.bands.count)
        XCTAssertEqual(reparsed.bands[0].filterType, .lowShelf)
        XCTAssertEqual(reparsed.bands[1].gainDB, 4.1, accuracy: 0.1)
    }

    func testAutoEQInvalidInputThrows() {
        XCTAssertThrowsError(try AutoEQParser.parseEqualizerAPO("not a valid filter file")) { err in
            XCTAssertEqual(err as? AutoEQParserError, .noValidFiltersFound)
        }
    }

    func testJSONRoundTrip() throws {
        let profile = PresetLibrary.balanced
        let data = try AutoEQParser.exportJSON(profile)
        let decoded = try AutoEQParser.parseJSON(data)
        XCTAssertEqual(decoded.name, profile.name)
        XCTAssertFalse(decoded.isBuiltIn)
        XCTAssertEqual(decoded.bands.count, profile.bands.count)
    }

    func testPresetLibraryValidity() {
        let presets = PresetLibrary.all
        XCTAssertGreaterThanOrEqual(presets.count, 5)
        let ids = Set(presets.map(\.id))
        XCTAssertEqual(ids.count, presets.count)
        for p in presets {
            XCTAssertTrue(p.isBuiltIn)
            XCTAssertEqual(p.bands.count, 10)
        }
    }

    func testIdentityPassThroughDetection() {
        XCTAssertTrue(PresetLibrary.flat.isIdentityPassThrough(sampleRate: 48_000))
        XCTAssertFalse(PresetLibrary.balanced.isIdentityPassThrough(sampleRate: 48_000))

        let disabledNonZero = EQProfile(
            name: "Disabled Band",
            preampDB: 0.0,
            autoPreamp: false,
            balance: 0.0,
            bands: [EQBand(frequency: 1_000, gainDB: 6.0, q: 1.41, filterType: .peaking, isEnabled: false)]
        )
        XCTAssertTrue(disabledNonZero.isIdentityPassThrough(sampleRate: 48_000))

        let highPassProfile = EQProfile(
            name: "HPF",
            preampDB: 0.0,
            autoPreamp: false,
            balance: 0.0,
            bands: [EQBand(frequency: 80, gainDB: 0.0, q: 0.707, filterType: .highPass, isEnabled: true)]
        )
        XCTAssertFalse(highPassProfile.isIdentityPassThrough(sampleRate: 48_000))

        let preampOnly = EQProfile(
            name: "Preamp",
            preampDB: -3.0,
            autoPreamp: false,
            balance: 0.0,
            bands: EQBand.standardGraphicBands()
        )
        XCTAssertFalse(preampOnly.isIdentityPassThrough(sampleRate: 48_000))

        let balanceOnly = EQProfile(
            name: "Balance",
            preampDB: 0.0,
            autoPreamp: false,
            balance: 0.25,
            bands: EQBand.standardGraphicBands()
        )
        XCTAssertFalse(balanceOnly.isIdentityPassThrough(sampleRate: 48_000))
    }

    func testSixteenBandRealtimeFrameBudgetPerformance() {
        let sampleRate = 48_000.0
        let bands: [EQBand] = (0..<16).map { idx in
            let freq = 25.0 * pow(1.5, Double(idx))
            let gain = Double((idx % 5) - 2) * 2.5 + 1.5
            let type: FilterType = idx == 0 ? .lowShelf : (idx == 15 ? .highShelf : .peaking)
            return EQBand(frequency: freq, gainDB: gain, q: 1.41, filterType: type, isEnabled: true)
        }

        // Verify numerical equivalence between double-angle fast path and per-band magnitude sum.
        for probeFreq in [30.0, 120.0, 1_000.0, 6_500.0, 16_000.0] {
            let fastDB = BiquadMath.compositeMagnitudeDB(bands: bands, preampDB: -2.0, at: probeFreq, sampleRate: sampleRate)
            var directDB = -2.0
            for band in bands {
                let coeff = BiquadMath.coefficients(for: band, sampleRate: sampleRate)
                directDB += BiquadMath.magnitudeDB(of: coeff, at: probeFreq, sampleRate: sampleRate)
            }
            XCTAssertEqual(fastDB, directDB, accuracy: 1e-6)
        }

        // Measure 100 worst-case 16-band UI + DSP update cycles.
        let iterations = 100
        let start = CFAbsoluteTimeGetCurrent()
        var checksum = 0.0
        for _ in 0..<iterations {
            let preamp = BiquadMath.recommendedAutoPreampDB(for: bands, sampleRate: sampleRate)
            let curve = BiquadMath.sampleCurve(bands: bands, preampDB: preamp, sampleRate: sampleRate, pointCount: 112)
            let coeffs = bands.map { BiquadMath.coefficients(for: $0, sampleRate: sampleRate) }
            checksum += preamp + (curve.last?.gainDB ?? 0.0) + coeffs[0].b0
        }
        let elapsedMS = (CFAbsoluteTimeGetCurrent() - start) * 1_000.0
        let avgPerFrameMS = elapsedMS / Double(iterations)
        print(String(format: "[Benchmark] 16-band frame avg: %.3f ms (total %.2f ms for %d frames, checksum=%.2f)", avgPerFrameMS, elapsedMS, iterations, checksum))

        XCTAssertLessThan(avgPerFrameMS, 2.0)
    }
}
