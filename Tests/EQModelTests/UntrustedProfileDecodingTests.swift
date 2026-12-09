import EQModel
import XCTest

/// Shared presets and `state.json` are untrusted input: decoding must enforce the same safety
/// limits as the initializers, or a crafted file can drive the output far past full scale.
final class UntrustedProfileDecodingTests: XCTestCase {
    private func craftedJSON(_ mutate: (inout [String: Any]) -> Void) throws -> Data {
        let base = EQProfile(name: "Crafted", bands: EQBand.standardGraphicBands())
        let encoded = try AutoEQParser.exportJSON(base)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        mutate(&object)
        return try JSONSerialization.data(withJSONObject: object)
    }

    private func band(_ object: [String: Any], frequency: Double, gainDB: Double, q: Double) throws -> [String: Any] {
        var band = try XCTUnwrap((object["bands"] as? [[String: Any]])?.first)
        band["id"] = UUID().uuidString
        band["frequency"] = frequency
        band["gainDB"] = gainDB
        band["q"] = q
        return band
    }

    func testImportedProfileLevelsAreClampedToSafeRange() throws {
        let data = try craftedJSON { object in
            object["preampDB"] = 60.0
            object["autoPreamp"] = false
            object["limiterEnabled"] = false
            object["balance"] = 5.0
        }
        let profile = try AutoEQParser.parseJSON(data)
        XCTAssertEqual(profile.preampDB, EQProfile.maxPreampDB)
        XCTAssertEqual(profile.balance, 1.0)
    }

    func testImportedBandsAreClampedToSafeRange() throws {
        let data = try craftedJSON { object in
            let hostile = try? self.band(object, frequency: 1e9, gainDB: 80, q: 500)
            object["bands"] = [hostile as Any]
        }
        let band = try XCTUnwrap(AutoEQParser.parseJSON(data).bands.first)
        XCTAssertEqual(band.frequency, EQBand.maxFrequency)
        XCTAssertEqual(band.gainDB, EQBand.maxGainDB)
        XCTAssertEqual(band.q, EQBand.maxQ)
    }

    func testImportedBandCountIsCapped() throws {
        let data = try craftedJSON { object in
            let one = try? self.band(object, frequency: 1_000, gainDB: 1, q: 1)
            object["bands"] = Array(repeating: one as Any, count: 5_000)
        }
        XCTAssertEqual(try AutoEQParser.parseJSON(data).bands.count, EQProfile.maxBands)
    }

    func testNonFiniteValuesFallBackToNeutral() {
        let band = EQBand(frequency: .nan, gainDB: .infinity, q: -.infinity)
        XCTAssertTrue(band.frequency.isFinite)
        XCTAssertEqual(band.gainDB, 0.0)
        XCTAssertTrue(band.q.isFinite)

        let profile = EQProfile(name: "x", preampDB: .nan, balance: .nan)
        XCTAssertEqual(profile.preampDB, 0.0)
        XCTAssertEqual(profile.balance, 0.0)
    }

    func testRoundTripOfAValidProfileIsUnchanged() throws {
        let original = EQProfile(name: "Valid", preampDB: -3, autoPreamp: false, balance: -0.2,
                                 bands: EQBand.standardGraphicBands(gains: [3, 2, 1, 0, -1, -2, 0, 1, 2, 3]))
        let decoded = try JSONDecoder().decode(EQProfile.self, from: AutoEQParser.exportJSON(original))
        XCTAssertEqual(decoded, original)
    }
}
