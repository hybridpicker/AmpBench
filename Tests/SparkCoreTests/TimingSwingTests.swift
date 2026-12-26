import AmpText
import XCTest
@testable import SparkCore

/// What the timing review says about swing eighths and about takes with the click on 2 and 4 only.
final class TimingSwingTests: XCTestCase {
    private let grid = BeatGrid(bpm: 80, beatsPerBar: 4, offset: 0.6)

    private func stamp(backbeatOnly: Bool = false) -> TimingStamp {
        TimingStamp(clickOnThroughout: true, backbeatOnly: backbeatOnly,
                    latency: ClickLatency(amp: AmpPart(seconds: 0.0217, origin: .measured(spread: 0.0012, date: Date()))))
    }

    override func tearDown() {
        Texts.language = .english
        super.tearDown()
    }

    private func outcome(_ times: [Double], _ resolution: TimingReview.Resolution, backbeatOnly: Bool = false,
                         beats: Int = 32) -> TimingReview.Outcome {
        TimingReview.judge(.init(notes: times.map { NoteDetector.Note(start: $0, time: $0, level: 1) }),
                           duration: grid.offset + Double(beats) * grid.secondsPerBeat, grid: grid,
                           stamp: stamp(backbeatOnly: backbeatOnly), resolution: resolution, soundHasDelay: false, lastBar: nil)
    }

    /// Swung eighths over 32 beats, drifting around `ahead` as a player does, with some notes left out.
    private func played(share: Double, ahead: Double, leftOut: Double = 0.08, seed: UInt64) -> [Double] {
        var generator = SeededGenerator(seed: seed)
        var drift = ahead
        return (0..<32).flatMap { beat -> [Double] in
            drift += generator.gaussian() * 0.003
            return [0.0, share].compactMap { place in
                guard generator.uniform() > leftOut else { return nil }
                return grid.offset + (Double(beat) + place) * grid.secondsPerBeat + drift + generator.gaussian() * 0.006
            }
        }
    }

    /// Eighths over 32 beats exactly where this swing puts them.
    private func swung(_ share: Double) -> [Double] {
        (0..<32).flatMap { beat -> [Double] in
            let start = grid.offset + Double(beat) * grid.secondsPerBeat
            return [start, start + share * grid.secondsPerBeat]
        }
    }

    func testThePlayersOwnSwingIsFoundWithoutBeingTold() throws {
        for (share, ahead) in [(0.50, 0.0), (0.54, 0.030), (0.58, -0.020), (0.60, -0.045), (0.67, 0.015), (0.75, -0.030)] {
            for seed in 1...6 {
                let times = played(share: share, ahead: ahead, seed: UInt64(seed))
                let review = try XCTUnwrap(outcome(times, .swing).review, "\(share)")
                XCTAssertEqual(try XCTUnwrap(review.swing), share, accuracy: 0.012, "\(share), \(ahead * 1000) ms, seed \(seed)")
                XCTAssertGreaterThanOrEqual(review.counted, times.count - 1, "\(share), \(ahead * 1000) ms, seed \(seed)")
            }
        }
    }

    func testTheAndsCountAgainstTheirOwnSwingAndApartFromTheBeats() throws {
        // Beats 10 ms early, the ands swung at 62 % and as early as the beats, but one 25 ms later than the others.
        var times = swung(0.62).map { $0 - 0.010 }
        times[21] += 0.025
        let review = try XCTUnwrap(outcome(times, .swing).review)
        XCTAssertEqual(try XCTUnwrap(review.swing), 0.62, accuracy: 0.0005)
        XCTAssertEqual(review.counted, 64)
        XCTAssertEqual(review.parts.map(\.kind), [.beats, .ands])
        XCTAssertEqual(review.parts.map(\.counted), [32, 32])
        XCTAssertEqual(review.parts[0].placement, -0.010, accuracy: 0.0001)
        XCTAssertEqual(review.parts[0].spread, 0, accuracy: 0.0001)
        XCTAssertEqual(review.parts[1].placement, -0.010 + 0.025 / 32, accuracy: 0.0004)
        XCTAssertGreaterThan(review.parts[1].spread, 0.004)
        XCTAssertEqual(try XCTUnwrap(review.onsets[21].offset), 0.015, accuracy: 0.0005)
        XCTAssertEqual(review.details, "Swing 62 % · Beats -10.0 ms, spread 0.0 · Ands -9.2 ms, spread 4.3")
        Texts.language = .german
        XCTAssertEqual(review.details, "Swing 62 % · Schläge -10,0 ms, Streuung 0,0 · „und“ -9,2 ms, Streuung 4,3")
    }

    func testAnAndFarFromTheOthersIsNotForcedOntoTheGrid() throws {
        // 135 ms late lies past the window of its own point and before that of the next beat.
        var times = swung(0.60)
        times[31] += 0.135
        let review = try XCTUnwrap(outcome(times, .swing).review)
        XCTAssertEqual(review.counted, 63)
        XCTAssertEqual(review.onsets.filter { $0.status == .outsideWindows }.count, 1)
    }

    func testWithoutEnoughEighthsThereIsNoSwing() {
        let beats = (0..<32).map { grid.offset + Double($0) * grid.secondsPerBeat }
        XCTAssertEqual(outcome(beats, .swing), .noReview(.tooFewSwungBeats))
        let few = beats + (0..<5).map { grid.offset + (Double($0) + 0.6) * grid.secondsPerBeat }
        XCTAssertEqual(outcome(few, .swing), .noReview(.tooFewSwungBeats), "five say too little")
        let enough = beats + (0..<6).map { grid.offset + (Double($0) + 0.6) * grid.secondsPerBeat }
        XCTAssertNotNil(outcome(enough, .swing).review)
    }

    func testOtherGridsHaveNoSwing() throws {
        let times = played(share: 0.5, ahead: 0, leftOut: 0, seed: 1)
        let review = try XCTUnwrap(outcome(times, .eighths).review)
        XCTAssertNil(review.swing)
        XCTAssertNil(review.details)
        XCTAssertEqual(review.parts, [])
    }

    func testOnQuartersTheBeatCountsAndNotTheSwungEighthBeforeIt() throws {
        // At 67 % the "and" lies inside the next beat's catch window, a quarter of a second early.
        let times = swung(0.67).dropLast().map { $0 + 0.008 }
        let review = try XCTUnwrap(outcome(times, .quarters).review)
        XCTAssertEqual(review.counted, 32)
        XCTAssertEqual(review.placement, 0.008, accuracy: 0.0001)
        XCTAssertEqual(review.spread, 0, accuracy: 0.0001)
    }

    func testNotesReachingBeyondTheWindowsGiveNoNumbers() {
        // Swung at about 67 % on straight eighths, each "and" lies around the window's edge: some in it, some not.
        let times = swung(0.675).enumerated().map { $1 + ($0 % 4 == 1 ? 0.010 : -0.010) }
        XCTAssertEqual(outcome(times, .eighths), .noReview(.notesOffTheGrid))
        // Straight eighths on quarters lie far from every window's edge and stop nothing.
        XCTAssertNotNil(outcome(played(share: 0.5, ahead: 0, leftOut: 0, seed: 2), .quarters).review)
    }

    func testTheBandShowsTheAndsWhereThePlayerPutsThem() throws {
        let times = swung(0.65).map { $0 + 0.012 }
        let review = try XCTUnwrap(outcome(times, .swing).review)
        let band = TimingBand(review: review, grid: grid, bars: 3...4, width: 1600)
        XCTAssertEqual(band.points.count, 16)
        XCTAssertEqual(band.strokes.count, 16)
        for stroke in band.strokes {
            // 12 of the 60 ms a cell reaches: a tenth of its width right of the click line in its middle.
            XCTAssertEqual(stroke.x, (Double(stroke.point) + 0.5) * 100 + 10, accuracy: 0.1)
            XCTAssertEqual(stroke.label, "+12 ms")
        }
        // The playhead at an "and" of bar 3 stands on its click line.
        let and = grid.time(ofBar: 3) + 0.65 * grid.secondsPerBeat
        XCTAssertEqual(try XCTUnwrap(band.x(at: and)), 150, accuracy: 0.1)
        XCTAssertTrue(band.spoken.hasPrefix("Bars 3–4: bar 3 beat 1 +12 ms, bar 3 beat 1 and +12 ms"), band.spoken)
    }

    // MARK: The click on 2 and 4

    func testBeatsWithClickStandApartFromThoseWithout() throws {
        // 2 and 4 on the click, 1 and 3 rushed by 14 ms.
        let times = (0..<32).map { beat -> Double in
            let offset = beat % 2 == 0 ? -0.014 : 0.002
            return grid.offset + Double(beat) * grid.secondsPerBeat + offset
        }
        let review = try XCTUnwrap(outcome(times, .quarters, backbeatOnly: true).review)
        XCTAssertEqual(review.counted, 32)
        XCTAssertEqual(review.placement, -0.006, accuracy: 0.0001)
        XCTAssertEqual(review.parts.map(\.kind), [.beatsWithClick, .beatsWithoutClick])
        XCTAssertEqual(review.parts.map(\.counted), [16, 16])
        XCTAssertEqual(review.parts[0].placement, 0.002, accuracy: 0.0001)
        XCTAssertEqual(review.parts[1].placement, -0.014, accuracy: 0.0001)
        XCTAssertEqual(review.details, "Beats with click +2.0 ms, spread 0.0 · without click -14.0 ms, spread 0.0")
        XCTAssertEqual(TimingBand(review: review, grid: grid, bars: 1...2, width: 800).points.map(\.hasClick),
                       [false, true, false, true, false, true, false, true])
        XCTAssertEqual(try XCTUnwrap(outcome(times, .quarters).review).parts, [], "a click on every beat has no such parts")
    }

    func testSwingWithTheClickOnTwoAndFourHasAllThreeParts() throws {
        let review = try XCTUnwrap(outcome(played(share: 0.62, ahead: 0, leftOut: 0, seed: 3), .swing, backbeatOnly: true).review)
        XCTAssertEqual(review.parts.map(\.kind), [.beatsWithClick, .beatsWithoutClick, .ands])
        XCTAssertEqual(review.parts.map(\.counted), [16, 16, 32])
    }

    func testAPartWithTooFewNotesHasNoNumbers() throws {
        // Only 2 and 4 played, and three notes on the beats without a click.
        let beats: [Int] = (0..<32).filter { $0 % 2 == 1 || $0 < 6 }
        let times: [Double] = beats.map { grid.offset + Double($0) * grid.secondsPerBeat }
        let review = try XCTUnwrap(outcome(times, .quarters, backbeatOnly: true).review)
        XCTAssertEqual(review.parts.map(\.kind), [.beatsWithClick])
    }
}
