import CSparkRT
import XCTest
@testable import SparkCore

/// Live timing against notes placed exactly, and against the review a take of the same notes gets.
final class LiveTimingTests: XCTestCase {
    private let rate = 44_100.0
    private let stamp = TimingStamp(clickOnThroughout: true, latency: ClickLatency(amp: AmpPart(
        seconds: 0.02, origin: .measured(spread: 0.001, date: Date(timeIntervalSince1970: 0)))))

    /// Bar 1 after a count-in of one bar and a little.
    private func grid(bpm: Double = 100) -> BeatGrid { BeatGrid(bpm: bpm, beatsPerBar: 4, offset: 240 / bpm + 0.123) }

    /// One string after the other at the given moments.
    private func sound(_ times: [Double], seconds: Double) -> [Float] {
        var guitar = SimulatedGuitar()
        for (index, time) in times.enumerated() {
            guitar.plucks.append(.init(time: time, string: [1, 3, 2, 4][index % 4], level: 0.8))
        }
        return guitar.sound(seconds: seconds)
    }

    /// Hands the sound over in uneven pieces of 20 to 90 ms, as a window's timer does.
    @discardableResult
    private func run(_ live: inout LiveTiming, _ samples: [Float], each: (Double, LiveTiming.Reading) -> Void = { _, _ in })
        -> LiveTiming.Reading {
        var reading = LiveTiming.Reading()
        var at = 0, step = 0
        while at < samples.count {
            let count = Int(rate * [0.05, 0.02, 0.09, 0.047][step % 4])
            let next = min(at + count, samples.count)
            reading = live.add(Array(samples[at..<next]))
            at = next
            step += 1
            each(Double(at) / rate, reading)
        }
        return reading
    }

    private func offsets(_ count: Int, around middle: Double) -> [Double] {
        (0..<count).map { middle + [0.004, -0.009, 0.012, -0.002, -0.005][$0 % 5] }
    }

    func testEveryNoteShowsWithItsOffset() {
        let grid = grid()
        let played = offsets(24, around: 0.015)
        let times = played.enumerated().map { grid.offset + Double($0) * 0.3 + $1 }
        var live = LiveTiming(sampleRate: rate, grid: grid, resolution: .eighths)
        let reading = run(&live, sound(times, seconds: times.last! + 0.5))
        XCTAssertEqual(reading.notes.count, played.count)
        for (note, offset) in zip(reading.notes, played) { XCTAssertEqual(note.offset, offset, accuracy: 0.001) }
        let last = played.suffix(LiveTiming.averaged)
        XCTAssertEqual(reading.placement ?? 9, last.reduce(0, +) / Double(last.count), accuracy: 0.0005)
        XCTAssertFalse(reading.isOffTheGrid)
    }

    func testANoteShowsSoonAfterItWasPlayedAndOnlyOnce() {
        let grid = grid()
        let times = (0..<16).map { grid.offset + Double($0) * 0.6 - 0.008 }
        var live = LiveTiming(sampleRate: rate, grid: grid, resolution: .quarters)
        var shown: [Double] = []
        run(&live, sound(times, seconds: times.last! + 0.5)) { now, reading in
            if reading.notes.count > shown.count { shown.append(now) }
            XCTAssertLessThanOrEqual(reading.notes.count, shown.count)
        }
        XCTAssertEqual(shown.count, times.count)
        for (time, moment) in zip(times, shown) { XCTAssertLessThan(moment - time, 0.25) }
    }

    func testItAgreesWithTheReviewOfTheSameNotes() throws {
        let grid = grid(bpm: 80)
        var guitar = SimulatedGuitar()
        for (index, offset) in offsets(16, around: -0.012).enumerated() {
            let time = grid.offset + Double(index) * 0.75 + offset
            guitar.strum(at: time, gap: 0.004, down: index % 2 == 0, levels: Array(repeating: 0.7, count: 6))
        }
        let samples = guitar.sound(seconds: grid.offset + 12.5)
        var live = LiveTiming(sampleRate: rate, grid: grid, resolution: .quarters)
        let reading = run(&live, samples)
        let review = try XCTUnwrap(TimingReview.review(samples: samples, sampleRate: rate, grid: grid, stamp: stamp).review)
        XCTAssertEqual(live.review(stamp: stamp).review, review)
        XCTAssertEqual(reading.notes.count, review.counted)
        // The window's own numbers rest on the last notes only, so all of them are compared here.
        let numbers = try XCTUnwrap(TimingReview.Numbers(reading.notes.map(\.offset)))
        XCTAssertEqual(numbers.placement, review.placement, accuracy: 0.0005)
        XCTAssertEqual(numbers.spread, review.spread, accuracy: 0.0005)
    }

    func testTheCountInNeverCounts() {
        let grid = grid()
        let times = (-4..<0).map { grid.offset + Double($0) * 0.6 }
        var live = LiveTiming(sampleRate: rate, grid: grid, resolution: .quarters)
        let reading = run(&live, sound(times, seconds: grid.offset + 3))
        XCTAssertTrue(reading.notes.isEmpty)
        XCTAssertNil(reading.placement)
        XCTAssertEqual(reading.silence, 3 - NoteDetector.Follower.settleSeconds, accuracy: 0.01)
    }

    func testTheOwnSwingIsFoundWhilePlaying() {
        let grid = grid()
        let times = (0..<24).map { index -> Double in
            let beat = grid.offset + Double(index / 2) * 0.6
            return index % 2 == 0 ? beat : beat + 0.62 * 0.6
        }
        var live = LiveTiming(sampleRate: rate, grid: grid, resolution: .swing)
        var beatsBeforeSwing = 0
        let reading = run(&live, sound(times, seconds: times.last! + 0.5)) { _, reading in
            if reading.swing == nil { beatsBeforeSwing = max(beatsBeforeSwing, reading.notes.count) }
        }
        XCTAssertGreaterThan(beatsBeforeSwing, 3, "the beats show before the swing is known")
        XCTAssertEqual(reading.swing ?? 0, 0.62, accuracy: 0.005)
        XCTAssertEqual(reading.notes.count, times.count)
        XCTAssertEqual(reading.placement ?? 9, 0, accuracy: 0.001)
    }

    func testStraightAndShuffleInTurnAllCountOnTheMixedGrid() throws {
        let grid = grid(bpm: 80)
        // Two bars of eighths and sixteenths, then three of shuffle.
        let straight: [[Double]] = [[0, 0.5], [0, 0.25, 0.5, 0.75], [0], [0, 0.5, 0.75]]
        var places: [Double] = []
        for beat in 0..<20 {
            for place in beat < 8 ? straight[beat % 4] : [0, 0.63] { places.append(Double(beat) + place) }
        }
        let times = places.map { grid.offset + $0 * grid.secondsPerBeat + 0.012 }
        let samples = sound(times, seconds: times.last! + 0.8)
        var live = LiveTiming(sampleRate: rate, grid: grid, resolution: .mixed)
        var wasFinding = false
        let reading = run(&live, samples) { _, reading in
            wasFinding = wasFinding || reading.isFindingSwing
            XCTAssertFalse(reading.isOffTheGrid)
            // Whatever is known so far, no note is put in a wrong place.
            for note in reading.notes { XCTAssertEqual(note.offset, 0.012, accuracy: 0.006) }
        }
        XCTAssertTrue(wasFinding, "the first swung beats wait for the swing")
        XCTAssertEqual(reading.swing ?? 0, 0.63, accuracy: 0.005)
        let review = try XCTUnwrap(live.review(stamp: stamp).review)
        XCTAssertEqual(review.counted, times.count)
        XCTAssertEqual(review.placement, 0.012, accuracy: 0.001)
        XCTAssertLessThan(review.spread, 0.002)
        XCTAssertTrue(live.use(.sixteenths).isOffTheGrid, "on sixteenths the shuffle lies between the points")
    }

    func testNotesBetweenTheGridPointsAreNoticedAndAnotherGridTakesThem() {
        let grid = grid(bpm: 80)
        let times = (0..<20).map { grid.offset + Double($0) * 0.375 }
        var live = LiveTiming(sampleRate: rate, grid: grid, resolution: .quarters)
        let reading = run(&live, sound(times, seconds: times.last! + 0.5))
        XCTAssertTrue(reading.isOffTheGrid)
        let eighths = live.use(.eighths)
        XCTAssertFalse(eighths.isOffTheGrid)
        XCTAssertEqual(eighths.notes.count, times.count)
    }

    func testALongRunKeepsItsLastBarsForTheReview() throws {
        let grid = grid(bpm: 120)
        let times = (0..<60).map { grid.offset + Double($0) * 0.5 + 0.010 }
        var live = LiveTiming(sampleRate: rate, grid: grid, resolution: .quarters, keptSeconds: 10)
        let reading = run(&live, sound(times, seconds: times.last! + 0.5))
        XCTAssertEqual(reading.placement ?? 9, 0.010, accuracy: 0.0005)
        let review = try XCTUnwrap(live.review(stamp: stamp).review)
        XCTAssertEqual(review.placement, 0.010, accuracy: 0.0005)
        XCTAssertGreaterThanOrEqual(review.counted, 14)
        XCTAssertLessThan(review.counted, 26)
    }

    func testWithoutAMeasuredLatencyThereIsNoReview() {
        var live = LiveTiming(sampleRate: rate, grid: grid(), resolution: .quarters)
        _ = live.add([Float](repeating: 0, count: 44_100))
        XCTAssertEqual(live.review(stamp: TimingStamp(clickOnThroughout: true, latency: ClickLatency())),
                       .noReview(.ampPartNotMeasured))
    }

    /// Joined to an input that is open already, the tap knows which of its frames it got first.
    func testATapKnowsWhereItCameIn() {
        let tap = AudioTap(capacityFrames: 4096)
        XCTAssertNil(tap.firstFrame)
        tap.beginForTesting(sampleRate: 48_000)
        spark_tap_place(tap.pointer, 1_536)
        tap.write([0.1, 0.2])
        spark_tap_place(tap.pointer, 1_538)
        XCTAssertEqual(tap.firstFrame, 1_536)
        tap.beginForTesting(sampleRate: 48_000)
        XCTAssertNil(tap.firstFrame, "a new stream begins")
    }

    /// Fast enough to run many times a second beside everything else: a second of playing in far less than one.
    func testItKeepsUp() {
        let grid = grid()
        let samples = sound((0..<20).map { grid.offset + Double($0) * 0.3 }, seconds: 9)
        var live = LiveTiming(sampleRate: rate, grid: grid, resolution: .eighths)
        let begin = ProcessInfo.processInfo.systemUptime
        run(&live, samples)
        let took = ProcessInfo.processInfo.systemUptime - begin
        print("live timing: \(took / 9) s per second of sound")
        XCTAssertLessThan(took, 9)
    }

    // MARK: The tendency

    func testStrayNotesHardlyMoveTheTendency() throws {
        let even = (0..<16).map { 0.012 + 0.004 * Double($0 % 5 - 2) }
        var strayed = even
        for index in [3, 8, 13] { strayed[index] = 0.200 }
        let clean = try XCTUnwrap(LiveTiming.Tendency(even)), stray = try XCTUnwrap(LiveTiming.Tendency(strayed))
        XCTAssertEqual(clean.offset, 0.012, accuracy: 1e-9)
        XCTAssertEqual(stray.offset, clean.offset, accuracy: 0.0045)
        XCTAssertLessThan(stray.variation, 0.010)
        // The mean would say 47 ms behind.
        XCTAssertGreaterThan(strayed.reduce(0, +) / 16, 0.040)
    }

    func testTheTendencyFollowsAPlayerWhoMovesWithinABarOfEighths() throws {
        let grid = grid()
        let played = Array(repeating: -0.040, count: 12) + Array(repeating: 0.020, count: 8)
        let times = played.enumerated().map { grid.offset + Double($0) * 0.3 + $1 }
        var live = LiveTiming(sampleRate: rate, grid: grid, resolution: .eighths)
        let reading = run(&live, sound(times, seconds: times.last! + 0.5))
        let shown = reading.tendencies.suffix(9).map(\.offset)
        XCTAssertEqual(try XCTUnwrap(shown.first), -0.040, accuracy: 0.001)
        // Five notes after the move most of those shown are the new ones.
        XCTAssertEqual(shown[shown.startIndex + 5], 0.020, accuracy: 0.001)
    }

    func testTheTendencyNeedsAFewNotesAndLiesInTheMiddle() throws {
        XCTAssertNil(LiveTiming.Tendency([0.01, 0.01, 0.01]))
        let tendency = try XCTUnwrap(LiveTiming.Tendency([0.030, -0.010, 0.010, 0.000, 0.020]))
        XCTAssertEqual(tendency.offset, 0.010, accuracy: 1e-9)
        XCTAssertEqual(tendency.half.lowerBound, 0.000, accuracy: 1e-9)
        XCTAssertEqual(tendency.half.upperBound, 0.020, accuracy: 1e-9)
        XCTAssertEqual(tendency.variation, 0.010, accuracy: 1e-9)
    }
}
