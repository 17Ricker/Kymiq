import Foundation

/// Holds back engine creation on Bluetooth outputs until the link has finished starting.
/// Building the aggregate during the A2DP start-up (~0.35–0.6 s) leaves it locked to a clock
/// that Core Audio resets moments later (`TimeStampOutOfLine`), giving robotic audio until rebuild.
public enum BluetoothStartGate {
    public static let settleDuration: Duration = .milliseconds(1_500)

    /// - Parameter anchor: when audio last started on, or was routed to, the output device.
    public static func remainingDelay(
        isBluetooth: Bool,
        anchor: ContinuousClock.Instant?,
        now: ContinuousClock.Instant,
        settle: Duration = settleDuration
    ) -> Duration {
        guard isBluetooth, let anchor else { return .zero }
        let elapsed = anchor.duration(to: now)
        return elapsed >= settle ? .zero : settle - elapsed
    }
}
