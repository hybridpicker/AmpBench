import Foundation

/// The playhead for drawing at every frame of the display.
///
/// The player reports its position a buffer at a time, so read at every frame it moves in uneven steps. This clock runs on
/// at the speed of the playback and only leans towards what the player reports. A jump, such as a loop or a seek, it
/// follows at once.
public struct PlayheadClock: Sendable {
    /// Further off than this is a jump, not the unevenness of the reports.
    private static let jump = 0.08
    /// How much of the difference to the report one frame takes up.
    private static let pull = 0.05

    private var last: (position: Double, moment: Double)?

    public init() {}

    /// The position to draw at `moment` (seconds of any steady clock), with the player reporting `reported` and playing
    /// at `rate` times its speed.
    public mutating func position(reported: Double, at moment: Double, rate: Double) -> Double {
        guard let last, moment >= last.moment else {
            self.last = (reported, moment)
            return reported
        }
        let expected = last.position + (moment - last.moment) * rate
        let position = abs(reported - expected) > Self.jump ? reported : expected + (reported - expected) * Self.pull
        self.last = (position, moment)
        return position
    }

    /// Forgets where it was, for the next start.
    public mutating func reset() { last = nil }
}
