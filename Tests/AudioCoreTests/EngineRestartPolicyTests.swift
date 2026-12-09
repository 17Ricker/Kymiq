@testable import AudioCore
import CoreAudio
import XCTest

final class EngineRestartPolicyTests: XCTestCase {
    private func device(
        uid: String = "nothing-ear",
        sampleRate: Double = 44_100,
        channels: Int = 2
    ) -> AudioOutputDevice {
        AudioOutputDevice(
            id: 42,
            uid: uid,
            name: "Nothing Ear",
            sampleRate: sampleRate,
            outputChannels: channels,
            transportType: kAudioDeviceTransportTypeBluetooth
        )
    }

    func testNoRestartWhenEngineIsNotRunning() {
        XCTAssertNil(EngineRestartPolicy.restartReason(running: nil, current: device()))
    }

    func testNoRestartWhenConfigurationIsUnchanged() {
        let running = EngineConfiguration(device: device())
        XCTAssertNil(EngineRestartPolicy.restartReason(running: running, current: device()))
    }

    func testRestartWhenDeviceDisappears() {
        let running = EngineConfiguration(device: device())
        XCTAssertEqual(EngineRestartPolicy.restartReason(running: running, current: nil), .deviceLost)
    }

    func testRestartWhenDefaultDeviceChanges() {
        let running = EngineConfiguration(device: device(uid: "built-in"))
        XCTAssertEqual(
            EngineRestartPolicy.restartReason(running: running, current: device()),
            .deviceChanged
        )
    }

    // Bluetooth headsets drop to 16 kHz (call profile) and come back to 44.1 kHz on the same
    // device UID: the engine must be rebuilt or the tap and the output clock stay mismatched.
    func testRestartWhenSameDeviceSwitchesSampleRate() {
        let running = EngineConfiguration(device: device(sampleRate: 16_000))
        XCTAssertEqual(
            EngineRestartPolicy.restartReason(running: running, current: device(sampleRate: 44_100)),
            .sampleRateChanged(from: 16_000, to: 44_100)
        )
    }

    func testIgnoresSubHertzSampleRateJitter() {
        let running = EngineConfiguration(device: device(sampleRate: 44_100))
        XCTAssertNil(EngineRestartPolicy.restartReason(running: running, current: device(sampleRate: 44_100.4)))
    }

    func testRestartWhenChannelLayoutChanges() {
        let running = EngineConfiguration(device: device(channels: 2))
        XCTAssertEqual(
            EngineRestartPolicy.restartReason(running: running, current: device(channels: 1)),
            .channelLayoutChanged
        )
    }
}
