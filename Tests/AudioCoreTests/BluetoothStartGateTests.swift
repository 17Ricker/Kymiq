@testable import AudioCore
import XCTest

final class BluetoothStartGateTests: XCTestCase {
    private let settle: Duration = .milliseconds(1_500)

    func testWiredOutputStartsImmediately() {
        let now = ContinuousClock.now
        XCTAssertEqual(
            BluetoothStartGate.remainingDelay(isBluetooth: false, anchor: now, now: now, settle: settle),
            .zero
        )
    }

    func testBluetoothWithoutRecentStartStartsImmediately() {
        XCTAssertEqual(
            BluetoothStartGate.remainingDelay(isBluetooth: true, anchor: nil, now: .now, settle: settle),
            .zero
        )
    }

    // Logged on 2026-12-09: creating the aggregate while Chrome was still starting the
    // Bluetooth link produced a Core Audio clock reset ~0.46 s later and stuck robotic audio.
    func testBluetoothJustStartedWaitsForTheLinkToSettle() {
        let anchor = ContinuousClock.now
        let now = anchor.advanced(by: .milliseconds(200))
        XCTAssertEqual(
            BluetoothStartGate.remainingDelay(isBluetooth: true, anchor: anchor, now: now, settle: settle),
            .milliseconds(1_300)
        )
    }

    func testBluetoothSettledStartsImmediately() {
        let anchor = ContinuousClock.now
        let now = anchor.advanced(by: .seconds(2))
        XCTAssertEqual(
            BluetoothStartGate.remainingDelay(isBluetooth: true, anchor: anchor, now: now, settle: settle),
            .zero
        )
    }
}
