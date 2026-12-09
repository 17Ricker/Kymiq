import EQModel
import Persistence
import XCTest

final class ProfileStoreTests: XCTestCase {
    func testSaveAndLoadRoundTrip() throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("kymiq-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let storeURL = tmpDir.appendingPathComponent("state.json")
        let store = ProfileStore(storageURL: storeURL)

        // Initial load with missing file returns defaults
        let initial = store.load()
        XCTAssertEqual(initial.activeProfileID, PresetLibrary.flatID)
        XCTAssertTrue(initial.customProfiles.isEmpty)

        let custom = EQProfile(
            name: "My Headphones",
            isBuiltIn: false,
            preampDB: -2.0,
            autoPreamp: false,
            balance: 0.1,
            limiterEnabled: true,
            bands: EQBand.standardGraphicBands(gains: [2, 1, 0, 0, 0, 1, 2, 2, 1, 0])
        )

        let state = PersistedState(
            customProfiles: [custom],
            activeProfileID: custom.id,
            isEQEnabled: false,
            autoSwitchPerDevice: true,
            smartAutoSleep: false,
            deviceProfileMap: ["00-11-22-33-44-55:output": custom.id],
            knownDeviceNames: ["00-11-22-33-44-55:output": "Bluetooth Headphones"]
        )

        try store.save(state)
        let loaded = store.load()
        XCTAssertEqual(loaded, state)
        XCTAssertFalse(loaded.smartAutoSleep)
    }

    func testBackwardsCompatibleDecodingDefaultsSmartAutoSleepTrue() throws {
        let legacyJSON = """
        {
          "activeProfileID": "11111111-1111-4111-8111-111111111101",
          "autoSwitchPerDevice": true,
          "customProfiles": [],
          "deviceProfileMap": {},
          "isEQEnabled": true,
          "knownDeviceNames": {}
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(PersistedState.self, from: legacyJSON)
        XCTAssertTrue(decoded.smartAutoSleep)
        XCTAssertTrue(decoded.isEQEnabled)
        XCTAssertEqual(decoded.activeProfileID, PresetLibrary.flatID)
    }
}
