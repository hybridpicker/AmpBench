import AmpText
import XCTest
@testable import SparkCore

/// What the timing review says when quarters, eighths, sixteenths, triplets and shuffle come in turn: the grid "Mixed".
final class TimingMixedTests: XCTestCase {
    private func grid(_ bpm: Double = 80) -> BeatGrid { BeatGrid(bpm: bpm, beatsPerBar: 4, offset: 0.6) }

    private let stamp = TimingStamp(clickOnThroughout: true, latency: ClickLatency(
        amp: AmpPart(seconds: 0.0217, origin: .measured(spread: 0.0012, date: Date()))))

    override func tearDown() {
        Texts.language = .english
        super.tearDown()
    }

    private func outcome(_ times: [Double], on grid: BeatGrid, _ resolution: TimingReview.Resolution = .mixed) -> TimingReview.Outcome {
        TimingReview.judge(.init(notes: times.map { NoteDetector.Note(start: $0, time: $0, level: 1) }),
                           duration: (times.last ?? 0) + 1, grid: grid, stamp: stamp, resolution: resolution,
                           soundHasDelay: false, lastBar: nil)
    }

    /// The moments of notes given beat by beat, as shares of the beat.
    private func times(_ beats: [[Double]], on grid: BeatGrid, late: Double = 0) -> [Double] {
        beats.enumerated().flatMap { beat, places in places.map { grid.offset + (Double(beat) + $0) * grid.secondsPerBeat + late } }
    }

    private static let straight: [[Double]] = [[0], [0, 0.5], [0, 0.25, 0.5, 0.75], [0, 0.5, 0.75], [0, 0.25, 0.5], [0, 0.75], [0.5]]

    private func shuffle(_ swing: Double) -> [[Double]] {
        [[0], [0, swing], [0, swing], [0, 1.0 / 3, 2.0 / 3], [0, swing], [swing]]
    }

    /// `count` beats, one pattern after the other.
    private func beats(_ patterns: [[Double]], _ count: Int) -> [[Double]] {
        (0..<count).map { patterns[$0 % patterns.count] }
    }

    func testStraightNotesOfEveryLengthCountEachByItsKind() throws {
        let grid = grid()
        let played = times(beats(Self.straight, 28), on: grid, late: 0.012)
        let review = try XCTUnwrap(outcome(played, on: grid).review)
        XCTAssertEqual(review.counted, played.count)
        XCTAssertNil(review.swing)
        XCTAssertEqual(review.placement, 0.012, accuracy: 0.0001)
        XCTAssertEqual(review.spread, 0, accuracy: 0.0001)
        XCTAssertEqual(review.parts.map(\.kind), [.beats, .eighths, .sixteenths])
        XCTAssertEqual(review.parts.map(\.counted), [24, 20, 20])
        XCTAssertEqual(review.hints, [])
    }

    func testShuffleWithTripletsIsReviewedByThePlayersOwnSwing() throws {
        let grid = grid()
        let played = times(beats(shuffle(0.61), 30), on: grid, late: -0.015)
        let review = try XCTUnwrap(outcome(played, on: grid).review)
        XCTAssertEqual(try XCTUnwrap(review.swing), 0.61, accuracy: 0.001)
        XCTAssertEqual(review.counted, played.count)
        XCTAssertEqual(review.placement, -0.015, accuracy: 0.0005)
        XCTAssertEqual(review.spread, 0, accuracy: 0.0005)
        XCTAssertEqual(review.parts.map(\.kind), [.beats, .swungEighths, .triplets])
    }

    func testStraightAndShuffleInOneTakeAreToldApart() throws {
        let grid = grid()
        // Four bars each, twice.
        let part = beats(Self.straight, 16) + beats(shuffle(0.64), 16)
        let played = times(part + part, on: grid)
        let review = try XCTUnwrap(outcome(played, on: grid).review)
        XCTAssertEqual(try XCTUnwrap(review.swing), 0.64, accuracy: 0.001)
        XCTAssertEqual(review.parts.map(\.kind), [.beats, .eighths, .sixteenths, .swungEighths, .triplets])
        XCTAssertGreaterThanOrEqual(review.counted, played.count - 2)
        XCTAssertLessThan(review.spread, 0.001)
        // No other grid takes both.
        for resolution in [TimingReview.Resolution.eighths, .swing, .triplets, .sixteenths] {
            XCTAssertLessThan(outcome(played, on: grid, resolution).review?.counted ?? 0, review.counted, resolution.name)
        }
    }

    /// Notes with a spread of 15 ms, straight and shuffle in turn, from slow to brisk: hardly one goes to a wrong place.
    func testAPlayersOwnSpreadDoesNotMixUpTheFeels() throws {
        for bpm in [60.0, 80, 100] {
            let grid = grid(bpm)
            var all = 0, counted = 0, wrong = 0
            for seed in 1...12 {
                var generator = SeededGenerator(seed: UInt64(seed))
                let exact = (0..<64).flatMap { beat -> [Double] in
                    let patterns = beat / 16 % 2 == 0 ? Self.straight : shuffle(0.63)
                    return patterns[Int(generator.uniform() * Double(patterns.count))].map {
                        grid.offset + (Double(beat) + $0) * grid.secondsPerBeat
                    }
                }
                let played = exact.map { (exact: $0, time: $0 - 0.010 + generator.gaussian() * 0.015) }.sorted { $0.time < $1.time }
                let review = try XCTUnwrap(outcome(played.map(\.time), on: grid).review, "\(bpm) BPM, seed \(seed)")
                all += played.count
                for (onset, note) in zip(review.onsets, played) where onset.isCounted {
                    counted += 1
                    // The grid point it was given against the one it was meant for. The swing found may differ a little.
                    if abs(onset.time - (onset.offset ?? 9) - note.exact) > 0.04 * grid.secondsPerBeat { wrong += 1 }
                }
            }
            XCTAssertLessThan(Double(wrong), Double(counted) * 0.01, "\(bpm) BPM: \(wrong) of \(counted)")
            XCTAssertGreaterThan(Double(counted), Double(all) * 0.93, "\(bpm) BPM: \(counted) of \(all)")
        }
    }

    func testStraightPlayingNeverGetsASwing() throws {
        let grid = grid(90)
        for seed in 1...12 {
            var generator = SeededGenerator(seed: UInt64(seed))
            for pattern in [[0, 0.5], [0, 0.75], [0, 0.25, 0.5, 0.75]] {
                let played = times(beats([pattern], 48), on: grid, late: 0.015).map { $0 + generator.gaussian() * 0.012 }.sorted()
                XCTAssertNil(try XCTUnwrap(outcome(played, on: grid).review).swing, "\(pattern), seed \(seed)")
            }
        }
    }

    func testAFewSwungBeatsDoNotCountAsLongAsTheSwingIsNotKnown() throws {
        let grid = grid()
        // Straight, and four beats of shuffle at the end: too few to say how far they are swung.
        let played = times(beats([[0, 0.5]], 16) + beats([[0, 0.62]], 4), on: grid)
        let review = try XCTUnwrap(outcome(played, on: grid).review)
        XCTAssertNil(review.swing)
        XCTAssertEqual(review.counted, played.count - 4)
        XCTAssertEqual(review.spread, 0, accuracy: 0.0001, "no swung note passes for a late eighth")
        XCTAssertEqual(review.hints, [.unclearBeats])
    }

    func testANoteBetweenTwoFeelsDoesNotCount() throws {
        let grid = grid()
        // Alone between shuffle and sixteenths, where one feel gives way to the other.
        let played = times(beats([[0, 0.66]], 12) + [[0, 0.705]] + beats([[0, 0.25, 0.5, 0.75]], 6), on: grid)
        let review = try XCTUnwrap(outcome(played, on: grid).review)
        XCTAssertEqual(review.feels[12], .unclear)
        XCTAssertEqual(review.counted, played.count - 1)
        XCTAssertEqual(review.hints, [], "one beat is not worth a word")
    }

    func testTooFastAndTooUnevenGivesTheReasonInsteadOfNumbers() {
        let grid = grid(170)
        var generator = SeededGenerator(seed: 4)
        let played = times(beats([[0, 0.66]], 64), on: grid).map { $0 + generator.gaussian() * 0.028 }.sorted()
        XCTAssertEqual(outcome(played, on: grid), .noReview(.feelsTooClose))
        // A steady player is told apart at the same tempo.
        XCTAssertEqual(outcome(times(beats([[0, 0.66]], 64), on: grid), on: grid).review?.swing ?? 0, 0.66, accuracy: 0.001)
    }

    func testLaidBackPlayingStaysInsideTheWindows() throws {
        // 45 ms late at 120 BPM: more than 35 % of a sixteenth, so on sixteenths the straight notes fall out of the windows.
        let grid = grid(120)
        let played = times(beats(Self.straight, 28) + beats(shuffle(0.66), 24), on: grid, late: 0.045)
        XCTAssertLessThan(outcome(played, on: grid, .sixteenths).review?.counted ?? 0, played.count / 2)
        let review = try XCTUnwrap(outcome(played, on: grid).review)
        XCTAssertGreaterThanOrEqual(review.counted, played.count - 1)
        XCTAssertEqual(review.placement, 0.045, accuracy: 0.001, "still measured from the click")
        XCTAssertEqual(try XCTUnwrap(review.swing), 0.66, accuracy: 0.001)
    }

    func testWhatLiesOutsideTheBarsSaysNothingAboutThem() throws {
        // Three bars of late shuffle before bar 1, as over a long count-in, and as many after the last bar recorded again.
        var grid = grid()
        grid.offset = 12 * grid.secondsPerBeat
        let inBars = times(beats([[0, 0.5]], 16), on: grid)
        let around = times(beats([[0, 0.64]], 12), on: grid, late: 0.060)
        let notes = around.map { $0 - 12 * grid.secondsPerBeat } + inBars + around.map { $0 + 16 * grid.secondsPerBeat }
        let review = try XCTUnwrap(TimingReview.judge(.init(notes: notes.map { NoteDetector.Note(start: $0, time: $0, level: 1) }),
                                                      duration: 60, grid: grid, stamp: stamp, resolution: .mixed,
                                                      soundHasDelay: false, lastBar: 4).review)
        XCTAssertNil(review.swing)
        XCTAssertEqual(review.counted, inBars.count)
        XCTAssertEqual(review.placement, 0, accuracy: 0.0001)
        XCTAssertEqual(review.hints, [])
    }

    func testTheClickOnTwoAndFourKeepsItsParts() throws {
        let grid = grid()
        var backbeat = stamp
        backbeat.backbeatOnly = true
        let notes = times(beats([[0, 0.5]], 16) + beats([[0, 0.62]], 16), on: grid).map { NoteDetector.Note(start: $0, time: $0, level: 1) }
        let review = try XCTUnwrap(TimingReview.judge(.init(notes: notes), duration: 30, grid: grid, stamp: backbeat, resolution: .mixed,
                                                      soundHasDelay: false, lastBar: nil).review)
        XCTAssertEqual(review.parts.map(\.kind), [.beatsWithClick, .beatsWithoutClick, .eighths, .swungEighths])
        XCTAssertEqual(review.parts.map(\.counted), [16, 16, 16, 16])
    }

    func testBeatsAloneAreReviewedToo() throws {
        let grid = grid()
        let review = try XCTUnwrap(outcome(times(beats([[0]], 16), on: grid, late: 0.005), on: grid).review)
        XCTAssertEqual(review.counted, 16)
        XCTAssertEqual(review.parts.map(\.kind), [.beats])
    }

    func testTheBandShowsEachBeatInItsOwnFeel() throws {
        let grid = grid()
        let played = times(beats([[0, 0.25, 0.5, 0.75]], 8) + beats([[0, 0.62]], 7) + [[0, 1.0 / 3, 2.0 / 3]], on: grid, late: 0.012)
        let review = try XCTUnwrap(outcome(played, on: grid).review)
        XCTAssertEqual(review.counted, played.count)
        let band = TimingBand(review: review, grid: grid, bars: 2...3, width: 1600)
        XCTAssertEqual(band.points.count, 32)
        XCTAssertTrue(band.points.prefix(16).allSatisfy(\.isOnGrid))
        XCTAssertEqual(band.points[16..<20].map(\.isOnGrid), [true, false, true, false], "swung")
        XCTAssertTrue(band.strokes.allSatisfy { band.points[$0.point].isOnGrid && $0.label == "+12 ms" })
        // The playhead at a swung eighth of bar 3 stands on its click line.
        let and = grid.time(ofBar: 3) + (review.swing ?? 0) * grid.secondsPerBeat
        XCTAssertEqual(try XCTUnwrap(band.x(at: and)), 18.5 * 50, accuracy: 0.1)
        XCTAssertTrue(band.spoken.hasPrefix("Bars 2–3: bar 2 beat 1 +12 ms, bar 2 beat 1 sixteenth 2 +12 ms, bar 2 beat 1 and +12 ms"),
                      band.spoken)
        XCTAssertTrue(TimingBand(review: review, grid: grid, bars: 4...4, width: 800).spoken
            .hasSuffix("bar 4 beat 4 +12 ms, bar 4 beat 4 triplet 2 +12 ms, bar 4 beat 4 triplet 3 +12 ms"))
    }

    func testItsWordsReadInEnglishAndGerman() throws {
        let grid = grid()
        let review = try XCTUnwrap(outcome(times(beats([[0, 0.5]], 8) + beats([[0, 0.62]], 8), on: grid), on: grid).review)
        XCTAssertEqual(review.details, "Swing 62 % · Beats +0.0 ms, spread 0.0 · Eighths +0.0 ms, spread 0.0 · Swing eighths +0.0 ms, spread 0.0")
        Texts.language = .german
        XCTAssertEqual(review.details,
                       "Swing 62 % · Schläge +0,0 ms, Streuung 0,0 · Achtel +0,0 ms, Streuung 0,0 · Swing-Achtel +0,0 ms, Streuung 0,0")
        XCTAssertEqual(NoReviewReason.feelsTooClose.text, "Keine Timing-Auswertung: zu schnell oder zu ungleichmäßig, um "
            + "Shuffle und Sechzehntel zu unterscheiden. Bitte das Raster wählen, das du spielst.")
    }
}
