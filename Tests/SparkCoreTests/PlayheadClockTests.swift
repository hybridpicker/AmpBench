import XCTest
@testable import SparkCore

final class PlayheadClockTests: XCTestCase {
    /// The player reports the last buffer's start, 1024 frames at 44.1 kHz; the display draws 60 times a second.
    private func reported(_ seconds: Double) -> Double {
        let buffer = 1024.0 / 44_100
        return (seconds / buffer).rounded(.down) * buffer
    }

    func testItGlidesOverReportsInSteps() {
        for rate in [0.5, 1, 1.5] {
            var clock = PlayheadClock()
            let drawn = (0..<600).map { frame -> Double in
                let moment = Double(frame) / 60
                return clock.position(reported: reported(moment * rate), at: moment, rate: rate)
            }
            for (a, b) in zip(drawn, drawn.dropFirst()) {
                XCTAssertEqual(b - a, rate / 60, accuracy: 0.0013, "an even step at every frame")
            }
            XCTAssertEqual(drawn[599], 599.0 / 60 * rate, accuracy: 0.025, "and it does not drift from the player")
        }
    }

    func testItFollowsAJumpAtOnce() {
        var clock = PlayheadClock()
        _ = clock.position(reported: 4, at: 0, rate: 1)
        XCTAssertEqual(clock.position(reported: 1, at: 1.0 / 60, rate: 1), 1)
    }
}
