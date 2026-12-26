import AmpText
import XCTest
@testable import SparkCore

/// What the timing review says about generated takes: plucks and strums at known places on known bars.
final class TimingReviewTests: XCTestCase {
    /// A click latency measured on the amp, clicks through a wired output, the click on for the whole take.
    private let measured = TimingStamp(
        clickOnThroughout: true,
        latency: ClickLatency(output: 0.004, input: 0.003,
                              amp: AmpPart(seconds: 0.0217,
                                           origin: .measured(spread: 0.0012, date: Date(timeIntervalSince1970: 1_795_435_200))),
                              outputKind: .wired))

    /// A note on a string: a plucked string after Karplus and Strong, ringing out within half a second.
    private struct Note {
        var time: Double
        var frequency: Double = 196
        var amplitude: Double = 0.5
        /// Seconds the note takes to swell in, as a legato note or a volume swell does; 0 for a picked attack.
        var attack: Double = 0
    }

    /// A take of `seconds` with the notes in it, over a faint noise floor. Each note starts exactly at its time.
    private func take(_ notes: [Note], seconds: Double, rate: Double) -> [Float] {
        var generator = SeededGenerator(seed: 5)
        var samples = (0..<Int(seconds * rate)).map { _ in Float(generator.gaussian() * 0.0003) }
        for (number, note) in notes.enumerated() {
            let pluck = Self.pluck(frequency: note.frequency, rate: rate, seed: UInt64(number % 4 + 1))
            let start = Int((note.time * rate).rounded())
            let gain = Float(note.amplitude / 0.5)
            let attackFrames = note.attack * rate
            for (step, value) in pluck.enumerated() where start + step >= 0 && start + step < samples.count {
                let swell = attackFrames > 0 ? Float(min(Double(step) / attackFrames, 1)) : 1
                samples[start + step] += gain * swell * value
            }
        }
        return samples
    }

    /// Plucks are computed once per string, rate and seed; the tests use many of the same.
    private static var plucks: [String: [Float]] = [:]

    private static func pluck(frequency: Double, rate: Double, seed: UInt64) -> [Float] {
        let key = "\(frequency)-\(rate)-\(seed)"
        if let pluck = plucks[key] { return pluck }
        let pluck = TunerTestSignal.karplusStrong(frequency: frequency, sampleRate: rate, seconds: 0.6, amplitude: 0.5,
                                                  ringTime: 0.5, seed: seed)
        plucks[key] = pluck
        return pluck
    }

    /// Bars at `bpm` in 4/4 from 0.15 s on, as after a count-in, and one note per beat `offset` seconds off it.
    private func plucksOnBars(bpm: Double, rate: Double, bars: Int = 4, offset: (Int) -> Double)
        -> (samples: [Float], grid: BeatGrid) {
        let grid = BeatGrid(bpm: bpm, beatsPerBar: 4, offset: 0.15)
        let beats = bars * 4
        let notes = (0..<beats).map { Note(time: grid.offset + Double($0) * grid.secondsPerBeat + offset($0)) }
        let seconds = grid.offset + Double(beats) * grid.secondsPerBeat + 0.3
        return (take(notes, seconds: seconds, rate: rate), grid)
    }

    override func tearDown() {
        Texts.language = .english
        super.tearDown()
    }

    private func reason(_ samples: [Float], rate: Double, grid: BeatGrid?, stamp: TimingStamp?) -> NoReviewReason? {
        if case .noReview(let reason) = TimingReview.review(samples: samples, sampleRate: rate, grid: grid, stamp: stamp) {
            return reason
        }
        return nil
    }

    private func review(_ samples: [Float], rate: Double, grid: BeatGrid?, stamp: TimingStamp?,
                        file: StaticString = #filePath, line: UInt = #line) -> TimingReview? {
        switch TimingReview.review(samples: samples, sampleRate: rate, grid: grid, stamp: stamp) {
        case .review(let review):
            return review
        case .noReview(let reason):
            XCTFail("no review: \(reason)", file: file, line: line)
            return nil
        }
    }

    // MARK: Onsets

    func testPlucksAtKnownOffsetsComeOutWithin1Millisecond() throws {
        var worst = 0.0
        for rate in [44_100.0, 48_000.0, 96_000.0] {
            for bpm in [72.0, 120.0, 168.0] {
                for offset in [0.0, 0.020, -0.010] {
                    let (samples, grid) = plucksOnBars(bpm: bpm, rate: rate) { _ in offset }
                    let review = try XCTUnwrap(review(samples, rate: rate, grid: grid, stamp: measured))
                    let counted = review.onsets.filter(\.isCounted)
                    XCTAssertEqual(counted.count, 16, "\(rate) Hz, \(bpm) BPM, \(offset * 1000) ms")
                    for onset in counted {
                        XCTAssertEqual(try XCTUnwrap(onset.offset), offset, accuracy: 0.001,
                                       "\(rate) Hz, \(bpm) BPM, beat \(onset.gridPoint ?? -1)")
                    }
                    XCTAssertEqual(review.placement, offset, accuracy: 0.001)
                    worst = max(worst, counted.map { abs(($0.offset ?? 0) - offset) }.max() ?? 0)
                }
            }
        }
        print("NOTE worst onset error on clean plucks: \(String(format: "%.3f", worst * 1000)) ms")
    }

    func testAStrumCountsByItsMiddle() throws {
        // Down and up strokes over strings that still ring, on every beat: 10 to 40 ms from the first string to the last.
        let grid = BeatGrid(bpm: 100, beatsPerBar: 4, offset: 0.35)
        for strum in [0.010, 0.025, 0.040] {
            var guitar = SimulatedGuitar()
            let middles = (0..<16).map { beat -> Double in
                let time = grid.offset + Double(beat) * grid.secondsPerBeat
                let middle = guitar.strum(at: time, gap: strum / 5, down: beat % 2 == 0,
                                          levels: [0.8, 0.9, 1, 0.9, 0.8, 0.9])
                return middle - time
            }
            let samples = guitar.sound(seconds: grid.offset + 16 * grid.secondsPerBeat + 0.3)
            let review = try XCTUnwrap(review(samples, rate: guitar.rate, grid: grid, stamp: measured))
            XCTAssertEqual(review.counted, 16, "strum of \(strum * 1000) ms")
            let offsets = review.onsets.filter(\.isCounted).compactMap(\.offset)
            print("NOTE strum of \(strum * 1000) ms:", offsets.map { String(format: "%.1f", $0 * 1000) })
            for (offset, middle) in zip(offsets, middles) {
                XCTAssertEqual(offset, middle, accuracy: 0.010, "strum of \(strum * 1000) ms")
            }
            // The end of a very slow strum lies past the stretch its sound is added up in.
            XCTAssertEqual(review.placement, strum / 2, accuracy: strum < 0.03 ? 0.002 : 0.004, "strum of \(strum * 1000) ms")
            XCTAssertEqual(review.hints, [.strums])
        }
    }

    func testAStrumBegunEarlySoThatItsMiddleIsOnTheBeatIsOnTime() throws {
        let grid = BeatGrid(bpm: 90, beatsPerBar: 4, offset: 0.35)
        var guitar = SimulatedGuitar()
        for beat in 0..<16 {
            guitar.strum(at: grid.offset + Double(beat) * grid.secondsPerBeat - 0.015, gap: 0.006, down: true,
                         levels: [0.9, 0.9, 0.9, 0.9, 0.9, 0.9])
        }
        let samples = guitar.sound(seconds: grid.offset + 16 * grid.secondsPerBeat + 0.3)
        let review = try XCTUnwrap(review(samples, rate: guitar.rate, grid: grid, stamp: measured))
        XCTAssertEqual(review.placement, 0, accuracy: 0.002)
    }

    func testNotesOverRingingStringsCountByTheirStart() throws {
        // Eighths over three strings that go on ringing, with a random level: hardly louder than what rings already.
        let grid = BeatGrid(bpm: 80, beatsPerBar: 4, offset: 0.35)
        for seed in 1...3 {
            var generator = SeededGenerator(seed: UInt64(seed))
            var guitar = SimulatedGuitar()
            var played: [Double] = []
            for eighth in 0..<32 {
                let offset = generator.gaussian() * 0.012
                played.append(offset)
                guitar.plucks.append(.init(time: grid.offset + Double(eighth) * grid.secondsPerBeat / 2 + offset,
                                           string: 2 + Int(generator.uniform() * 3), level: 0.4 + 0.6 * generator.uniform()))
            }
            let samples = guitar.sound(seconds: grid.offset + 16 * grid.secondsPerBeat + 0.3, seed: UInt64(seed))
            guard case .review(let review) = TimingReview.review(samples: samples, sampleRate: guitar.rate, grid: grid,
                                                                 stamp: measured, resolution: .eighths) else {
                return XCTFail("no review")
            }
            let counted = review.onsets.filter(\.isCounted)
            XCTAssertGreaterThanOrEqual(counted.count, 31, "seed \(seed)")
            let errors = counted.map { abs(($0.offset ?? 1) - played[$0.gridPoint ?? 0]) }.sorted()
            XCTAssertLessThan(errors[errors.count * 9 / 10], 0.001, "seed \(seed): nine in ten within a millisecond")
        }
    }

    /// Strums over 16 beats, `perBeat` of them on each, clean or driven, and where the middle of each really was.
    private func strummed(perBeat: Int, drive: Double, seed: UInt64) -> (outcome: TimingReview.Outcome, middles: [Double]) {
        let grid = BeatGrid(bpm: 80, beatsPerBar: 4, offset: 0.35)
        var generator = SeededGenerator(seed: seed)
        var guitar = SimulatedGuitar()
        guitar.drive = drive
        var middles: [Double] = []
        for strum in 0..<(16 * perBeat) {
            let time = grid.offset + Double(strum) * grid.secondsPerBeat / Double(perBeat) + generator.gaussian() * 0.008
            let level = 0.35 + 0.65 * generator.uniform()
            middles.append(guitar.strum(at: time, gap: 0.003 + 0.005 * generator.uniform(), down: strum % 2 == 0,
                                        levels: (0..<6).map { _ in level * (0.7 + 0.3 * generator.uniform()) }))
        }
        let samples = guitar.sound(seconds: grid.offset + 16 * grid.secondsPerBeat + 0.3, seed: seed)
        return (TimingReview.review(samples: samples, sampleRate: guitar.rate, grid: grid, stamp: measured,
                                    resolution: perBeat == 4 ? .sixteenths : .eighths), middles)
    }

    /// In a driven sound some strums drown in the one before. They may be missing, or too many for a review, but must not
    /// count in a wrong place.
    func testAStrumThatHardlyStandsOutIsUnsureInsteadOfWrong() throws {
        var reviewed = 0
        for seed in 1...6 {
            let (outcome, middles) = strummed(perBeat: 2, drive: 3, seed: UInt64(seed))
            guard let review = outcome.review else {
                XCTAssertEqual(outcome, .noReview(.notesRunTogether), "seed \(seed)")
                continue
            }
            reviewed += 1
            let counted = review.onsets.filter(\.isCounted)
            XCTAssertGreaterThan(counted.count, 22, "seed \(seed)")
            for onset in counted {
                XCTAssertEqual(onset.time, middles[try XCTUnwrap(onset.gridPoint)], accuracy: 0.015, "seed \(seed)")
            }
        }
        XCTAssertGreaterThanOrEqual(reviewed, 4)
    }

    func testNotesThatRunIntoEachOtherGiveNoNumbers() {
        for seed in 1...2 {
            XCTAssertNotNil(strummed(perBeat: 2, drive: 1, seed: UInt64(seed)).outcome.review, "clean chords in eighths, seed \(seed)")
            XCTAssertEqual(strummed(perBeat: 4, drive: 1, seed: UInt64(seed)).outcome, .noReview(.notesRunTogether),
                           "full chords in sixteenths, seed \(seed)")
            XCTAssertEqual(strummed(perBeat: 2, drive: 6, seed: UInt64(seed)).outcome, .noReview(.notesRunTogether),
                           "driven chords, seed \(seed)")
        }
    }

    func testTheMeasurementAndTheReviewPlaceAClickAlike() throws {
        // The click through a made-up amp, in silence: what the latency measurement hears, and a note right on the click.
        let rate = 48_000.0
        var samples = [Float](repeating: 0, count: Int(rate * 9))
        for beat in 0..<16 {
            let start = Int((0.35 + Double(beat) * 0.5) * rate)
            for frame in 0..<Int(0.03 * rate) {
                let time = Double(frame) / rate
                samples[start + frame] += Float(0.3 * sin(2 * .pi * 1500 * time) * exp(-time * 180))
            }
        }
        var state = [Float](repeating: 0, count: 2)
        let share = Float(1 - exp(-2 * .pi * 4500 / rate))
        var generator = SeededGenerator(seed: 9)
        samples = samples.map { sample in
            state[0] += share * (sample - state[0])
            state[1] += share * (state[0] - state[1])
            return tanh(state[1] * 2) + Float(generator.gaussian() * 0.0002)
        }
        let measuredTimes = OnsetDetector.attacks(in: samples, sampleRate: rate).filter(\.isClear).map(\.time)
        let reviewed = NoteDetector.notes(in: samples, sampleRate: rate).filter(\.isClear).map(\.time)
        XCTAssertEqual(measuredTimes.count, 16)
        XCTAssertEqual(reviewed.count, 16)
        for (one, other) in zip(measuredTimes, reviewed) { XCTAssertEqual(one, other, accuracy: 0.0002) }
    }

    func testOnlyTheFirstOnsetInACatchWindowCounts() throws {
        let rate = 44_100.0
        let grid = BeatGrid(bpm: 90, beatsPerBar: 4, offset: 0.15)
        var notes: [Note] = []
        for beat in 0..<8 {
            let time = grid.offset + Double(beat) * grid.secondsPerBeat + 0.012
            notes.append(Note(time: time))
            // A delay echo 120 ms later, still inside the catch window of 233 ms.
            notes.append(Note(time: time + 0.120, frequency: 196, amplitude: 0.5))
        }
        let samples = take(notes, seconds: grid.offset + 8 * grid.secondsPerBeat + 0.3, rate: rate)
        let review = try XCTUnwrap(review(samples, rate: rate, grid: grid, stamp: measured))
        XCTAssertEqual(review.counted, 8)
        XCTAssertEqual(review.onsets.filter { $0.status == .laterInWindow }.count, 8)
        XCTAssertEqual(review.placement, 0.012, accuracy: 0.001)
    }

    func testAnOnsetOutsideEveryCatchWindowDoesNotCount() throws {
        let rate = 48_000.0
        let grid = BeatGrid(bpm: 120, beatsPerBar: 4, offset: 0.15)
        var notes = (0..<8).map { Note(time: grid.offset + Double($0) * grid.secondsPerBeat) }
        // An eighth note between beats 3 and 4: half a beat from both, outside both windows of 35 %.
        let between = grid.offset + 2.5 * grid.secondsPerBeat
        notes.append(Note(time: between, frequency: 330))
        let samples = take(notes, seconds: grid.offset + 8 * grid.secondsPerBeat + 0.3, rate: rate)
        let review = try XCTUnwrap(review(samples, rate: rate, grid: grid, stamp: measured))
        XCTAssertEqual(review.counted, 8)
        let outside = review.onsets.filter { $0.status == .outsideWindows }
        XCTAssertEqual(outside.count, 1)
        XCTAssertEqual(try XCTUnwrap(outside.first).time, between, accuracy: 0.001)
        XCTAssertNil(outside.first?.offset)
        XCTAssertEqual(review.placement, 0, accuracy: 0.001)
    }

    // MARK: Grid resolution

    /// Notes on every grid point of `pointsPerBeat` per beat over two bars of 4/4 at `bpm`, each `offset(point)` off it,
    /// on strings in turn so a note is not lost in the ring of the one before.
    private func notesOnPoints(bpm: Double, pointsPerBeat: Int, rate: Double, offset: (Int) -> Double)
        -> (samples: [Float], grid: BeatGrid) {
        let grid = BeatGrid(bpm: bpm, beatsPerBar: 4, offset: 0.15)
        let spacing = grid.secondsPerBeat / Double(pointsPerBeat)
        let points = 8 * pointsPerBeat
        let strings = [196.0, 293.7, 246.9, 329.6]
        let notes = (0..<points).map {
            Note(time: grid.offset + Double($0) * spacing + offset($0), frequency: strings[$0 % strings.count])
        }
        let seconds = grid.offset + 8 * grid.secondsPerBeat + 0.3
        return (take(notes, seconds: seconds, rate: rate), grid)
    }

    private func review(_ samples: [Float], rate: Double, grid: BeatGrid, resolution: TimingReview.Resolution,
                        file: StaticString = #filePath, line: UInt = #line) -> TimingReview? {
        switch TimingReview.review(samples: samples, sampleRate: rate, grid: grid, stamp: measured, resolution: resolution) {
        case .review(let review):
            return review
        case .noReview(let reason):
            XCTFail("no review: \(reason)", file: file, line: line)
            return nil
        }
    }

    func testEighthsAndTripletsAreMatchedToTheirOwnGridPoints() throws {
        let rate = 48_000.0
        for (resolution, points) in [(TimingReview.Resolution.eighths, 2), (.triplets, 3), (.sixteenths, 4)] {
            // Laid back by 8 ms on the beats and 15 ms on the points between them.
            let (samples, grid) = notesOnPoints(bpm: 90, pointsPerBeat: points, rate: rate) {
                $0 % points == 0 ? 0.008 : 0.015
            }
            let review = try XCTUnwrap(review(samples, rate: rate, grid: grid, resolution: resolution))
            XCTAssertEqual(review.resolution, resolution)
            XCTAssertEqual(review.counted, 8 * points, "\(resolution)")
            let counted = review.onsets.filter(\.isCounted)
            XCTAssertEqual(counted.compactMap(\.gridPoint), Array(0..<(8 * points)), "\(resolution)")
            for onset in counted {
                let expected = (onset.gridPoint ?? 0) % points == 0 ? 0.008 : 0.015
                XCTAssertEqual(try XCTUnwrap(onset.offset), expected, accuracy: 0.001, "\(resolution) \(onset.gridPoint ?? -1)")
            }
        }
    }

    func testOnQuartersTheEighthsBetweenTheBeatsDoNotCount() throws {
        let rate = 44_100.0
        let (samples, grid) = notesOnPoints(bpm: 90, pointsPerBeat: 2, rate: rate) { _ in 0.005 }
        let review = try XCTUnwrap(review(samples, rate: rate, grid: grid, resolution: .quarters))
        XCTAssertEqual(review.counted, 8)
        XCTAssertEqual(review.onsets.filter { $0.status == .outsideWindows }.count, 8)
        XCTAssertEqual(review.placement, 0.005, accuracy: 0.001)
    }

    func testALateEighthIsNeverCountedAsAnEarlyNextOne() throws {
        // 100 bpm eighths lie 300 ms apart, so a catch window reaches 105 ms. The eighths after the beats come 95 ms
        // late, inside their own window and 205 ms before the next beat: they count late, never early on that beat.
        let rate = 48_000.0
        let (samples, grid) = notesOnPoints(bpm: 100, pointsPerBeat: 2, rate: rate) { $0 % 2 == 0 ? 0 : 0.095 }
        let review = try XCTUnwrap(review(samples, rate: rate, grid: grid, resolution: .eighths))
        XCTAssertEqual(review.counted, 16)
        for onset in review.onsets.filter(\.isCounted) {
            let point = try XCTUnwrap(onset.gridPoint)
            XCTAssertEqual(try XCTUnwrap(onset.offset), point % 2 == 0 ? 0 : 0.095, accuracy: 0.001, "point \(point)")
        }

        // 115 ms late is past the window of its own eighth and still 185 ms before the next beat: it counts nowhere.
        let (tooLate, _) = notesOnPoints(bpm: 100, pointsPerBeat: 2, rate: rate) { $0 % 2 == 0 ? 0 : 0.115 }
        let late = try XCTUnwrap(self.review(tooLate, rate: rate, grid: grid, resolution: .eighths))
        XCTAssertEqual(late.counted, 8)
        XCTAssertEqual(late.onsets.filter { $0.status == .outsideWindows }.count, 8)
        XCTAssertTrue(late.onsets.filter(\.isCounted).allSatisfy { ($0.gridPoint ?? 1) % 2 == 0 && abs($0.offset ?? 1) < 0.001 })
    }

    func testQuietAndLegatoNotesAreFaintAndNotCounted() throws {
        // Four bars of clean plucks; two of them played 24 dB quieter, two legato with an attack of 20 ms.
        let quiet: Set<Int> = [3, 9]
        let legato: Set<Int> = [6, 13]
        for rate in [44_100.0, 48_000.0] {
            let grid = BeatGrid(bpm: 100, beatsPerBar: 4, offset: 0.15)
            let notes = (0..<16).map { beat -> Note in
                var note = Note(time: grid.offset + Double(beat) * grid.secondsPerBeat, frequency: beat % 2 == 0 ? 196 : 247)
                if quiet.contains(beat) { note.amplitude = 0.5 * pow(10, -24.0 / 20) }
                if legato.contains(beat) { note.attack = 0.020 }
                return note
            }
            let samples = take(notes, seconds: grid.offset + 16 * grid.secondsPerBeat + 0.3, rate: rate)
            let review = try XCTUnwrap(review(samples, rate: rate, grid: grid, stamp: measured))
            XCTAssertEqual(review.counted, 12, "\(rate) Hz")
            let unsure = review.onsets.filter { $0.status == .unsure }
            XCTAssertEqual(Set(unsure.compactMap(\.gridPoint)), quiet.union(legato), "\(rate) Hz: shown faint")
            XCTAssertTrue(unsure.allSatisfy { !$0.isCounted })
            XCTAssertEqual(Set(review.onsets.filter(\.isCounted).compactMap(\.gridPoint)),
                           Set(0..<16).subtracting(quiet).subtracting(legato), "\(rate) Hz: clean plucks still count")
            XCTAssertEqual(review.placement, 0, accuracy: 0.001)
        }
    }

    func testAVolumeSwellDoesNotCount() throws {
        let rate = 48_000.0
        let grid = BeatGrid(bpm: 90, beatsPerBar: 4, offset: 0.15)
        let swells: Set<Int> = [4, 11]
        let notes = (0..<16).map { beat in
            Note(time: grid.offset + Double(beat) * grid.secondsPerBeat, attack: swells.contains(beat) ? 0.3 : 0)
        }
        let samples = take(notes, seconds: grid.offset + 16 * grid.secondsPerBeat + 0.3, rate: rate)
        let review = try XCTUnwrap(review(samples, rate: rate, grid: grid, stamp: measured))
        XCTAssertEqual(review.counted, 14)
        XCTAssertTrue(review.onsets.filter(\.isCounted).allSatisfy { !swells.contains($0.gridPoint ?? -1) })
    }

    // MARK: Reading a take

    func testATakeFileReadsAsTheSameTakeInMemoryFromItsLoudestChannel() throws {
        let rate = 48_000.0
        let (samples, grid) = plucksOnBars(bpm: 100, rate: rate) { $0 % 2 == 0 ? 0.006 : 0.014 }
        // Stereo with the guitar on the right; the left channel holds only a tenth of it.
        let interleaved = samples.flatMap { [$0 * 0.1, $0] }
        let folder = try TemporaryFolder()
        let url = folder.file("take.wav")
        try WAVWriter.write(samples: interleaved, sampleRate: rate, channels: 2, to: url)

        let fromFile = try TimingReview.review(TakeFile(url), grid: grid, stamp: measured)
        guard case .review(let file) = fromFile else { return XCTFail("no review: \(String(describing: fromFile))") }
        let memory = try XCTUnwrap(review(samples, rate: rate, grid: grid, stamp: measured))
        XCTAssertEqual(file.counted, 16)
        XCTAssertEqual(file.placement, memory.placement, accuracy: 0.00002, "24 bits change the samples a little")
        XCTAssertEqual(file.spread, memory.spread, accuracy: 0.00002)
        XCTAssertEqual(file.placement, 0.010, accuracy: 0.001)
    }

    func testAStoppedReadingGivesNothing() throws {
        let rate = 44_100.0
        let (samples, grid) = plucksOnBars(bpm: 100, rate: rate) { _ in 0 }
        let folder = try TemporaryFolder()
        let url = folder.file("take.wav")
        try WAVWriter.write(samples: samples, sampleRate: rate, channels: 1, to: url)
        XCTAssertNil(try TimingReview.review(TakeFile(url, isCancelled: { true }), grid: grid, stamp: measured))
    }

    /// A take of steady plucks made up block by block while it is read, so the test never holds it whole either.
    private struct GeneratedTake: TakeAudio {
        let sampleRate: Double
        let seconds: Double
        let grid: BeatGrid
        let pluck: [Float]
        let noise: [Float]
        /// Called after every block with the frames handed over so far.
        let onBlock: (Int) -> Void

        func read(_ body: ([UnsafeBufferPointer<Float>]) -> Void) throws -> Bool {
            let total = Int(seconds * sampleRate)
            let blockFrames = 65_536
            // Raw memory, so making up half an hour stays quick in a debug build.
            let loud = UnsafeMutablePointer<Float>.allocate(capacity: blockFrames)
            let quiet = UnsafeMutablePointer<Float>.allocate(capacity: blockFrames)
            defer {
                loud.deallocate()
                quiet.deallocate()
            }
            let beatFrames = grid.secondsPerBeat * sampleRate
            let first = grid.offset * sampleRate
            noise.withUnsafeBufferPointer { noise in
                pluck.withUnsafeBufferPointer { pluck in
                    var start = 0
                    while start < total {
                        let count = min(blockFrames, total - start)
                        // Plain loops: a range looks up generic metadata on every step in a debug build.
                        var index = 0
                        while index < count {
                            loud[index] = noise[(start + index) % noise.count]
                            index += 1
                        }
                        var beat = max(Int(((Double(start) - first - Double(pluck.count)) / beatFrames).rounded(.up)), 0)
                        while true {
                            let onset = Int((first + Double(beat) * beatFrames).rounded())
                            if onset >= start + count { break }
                            var frame = max(onset, start)
                            while frame < min(onset + pluck.count, start + count) {
                                loud[frame - start] += pluck[frame - onset]
                                frame += 1
                            }
                            beat += 1
                        }
                        index = 0
                        while index < count {
                            quiet[index] = loud[index] * 0.25
                            index += 1
                        }
                        body([UnsafeBufferPointer(start: quiet, count: count), UnsafeBufferPointer(start: loud, count: count)])
                        start += count
                        onBlock(start)
                    }
                }
            }
            return true
        }
    }

    /// What the process holds in memory now, in bytes.
    private static func footprint() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return status == KERN_SUCCESS ? Int(info.phys_footprint) : 0
    }

    func testAThirtyMinuteTakeIsReadInBlocks() throws {
        // Holding its loudest channel whole would take 30 × 60 × 48 000 × 4 bytes, about 350 MB.
        let rate = 48_000.0
        let grid = BeatGrid(bpm: 120, beatsPerBar: 4, offset: 0.15)
        var generator = SeededGenerator(seed: 3)
        let noise = (0..<48_011).map { _ in Float(generator.gaussian() * 0.0003) }
        let pluck = TunerTestSignal.karplusStrong(frequency: 196, sampleRate: rate, seconds: 0.45, amplitude: 0.5,
                                                  ringTime: 0.3, seed: 1)
        let baseline = Self.footprint()
        var highest = baseline
        let take = GeneratedTake(sampleRate: rate, seconds: 30 * 60, grid: grid, pluck: pluck, noise: noise) { frames in
            if frames % (65_536 * 16) < 65_536 { highest = max(highest, Self.footprint()) }
        }
        let outcome = try TimingReview.review(take, grid: grid, stamp: measured)
        highest = max(highest, Self.footprint())
        guard case .review(let review) = outcome else { return XCTFail("no review: \(String(describing: outcome))") }
        XCTAssertEqual(review.counted, 3_600, "every beat of half an hour")
        XCTAssertEqual(review.placement, 0, accuracy: 0.0005)
        let grown = Double(highest - baseline) / 1_000_000
        print("NOTE review of a 30-minute stereo take at 48 kHz: memory grew by \(String(format: "%.0f", grown)) MB")
        XCTAssertLessThan(grown, 80)
    }

    // MARK: Numbers

    func testPlacementIsTheMeanAndSpreadTheStandardDeviation() throws {
        // Laid back and uneven: 4 ms and 16 ms behind in turn, so 10 ms behind on average and 6 ms around it.
        let rate = 48_000.0
        let (samples, grid) = plucksOnBars(bpm: 110, rate: rate) { $0 % 2 == 0 ? 0.004 : 0.016 }
        let review = try XCTUnwrap(review(samples, rate: rate, grid: grid, stamp: measured))
        XCTAssertEqual(review.counted, 16)
        XCTAssertEqual(review.placement, 0.010, accuracy: 0.0005)
        XCTAssertEqual(review.spread, 0.006, accuracy: 0.0005)
    }

    func testSteadyLaidBackPlayingHasASpreadOfAlmostNothing() throws {
        let rate = 44_100.0
        let (samples, grid) = plucksOnBars(bpm: 80, rate: rate) { _ in 0.018 }
        let review = try XCTUnwrap(review(samples, rate: rate, grid: grid, stamp: measured))
        XCTAssertEqual(review.placement, 0.018, accuracy: 0.001)
        XCTAssertLessThan(review.spread, 0.0003)
    }

    // MARK: Accuracy

    /// The measured stamp with the measurement's spread, a range from the earliest to the latest click, in seconds.
    private func measured(spread: Double) -> TimingStamp {
        var stamp = measured
        stamp.latency.amp = AmpPart(seconds: 0.0217,
                                    origin: .measured(spread: spread, date: Date(timeIntervalSince1970: 1_795_435_200)))
        return stamp
    }

    func testEveryReviewStatesItsAccuracy() throws {
        // Half of the 1.2 ms the owner's measurement spread, and the detector's half millisecond.
        let rate = 48_000.0
        let (samples, grid) = plucksOnBars(bpm: 100, rate: rate) { _ in 0.008 }
        let review = try XCTUnwrap(review(samples, rate: rate, grid: grid, stamp: measured))
        XCTAssertEqual(review.accuracy, 0.0011, accuracy: 1e-9)
        let tight = try XCTUnwrap(self.review(samples, rate: rate, grid: grid, stamp: measured(spread: 0)))
        XCTAssertEqual(tight.accuracy, 0.0005, accuracy: 1e-9)
    }

    func testAccuracyJustInside2MillisecondsGetsAReviewAndJustOutsideTheReason() throws {
        let rate = 44_100.0
        let (samples, grid) = plucksOnBars(bpm: 120, rate: rate, bars: 2) { _ in 0 }
        let inside = try XCTUnwrap(review(samples, rate: rate, grid: grid, stamp: measured(spread: 0.00298)))
        XCTAssertEqual(inside.accuracy, 0.00199, accuracy: 1e-9)
        XCTAssertEqual(reason(samples, rate: rate, grid: grid, stamp: measured(spread: 0.00302)), .accuracyNotGoodEnough)
        // Known from the stamp alone, so the window need not read the file for it.
        XCTAssertEqual(TimingReview.reasonBeforeListening(grid: grid, stamp: measured(spread: 0.00302)),
                       .accuracyNotGoodEnough)
    }

    func testTheAccuracyReadsInEnglishAndGerman() {
        Texts.language = .english
        XCTAssertEqual(TimingReview.accuracyText(0.0011), "Accuracy ±1.1 ms")
        Texts.language = .german
        XCTAssertEqual(TimingReview.accuracyText(0.0011), "Genauigkeit ±1,1 ms")
    }

    // MARK: Hints

    func testADelayInTheSoundGivesAHintAndStillAReview() throws {
        let rate = 48_000.0
        let (samples, grid) = plucksOnBars(bpm: 100, rate: rate) { _ in 0.005 }
        let outcome = TimingReview.review(samples: samples, sampleRate: rate, grid: grid, stamp: measured,
                                          soundHasDelay: true)
        guard case .review(let review) = outcome else { return XCTFail("no review: \(outcome)") }
        XCTAssertEqual(review.hints, [.delayInTheSound])
        XCTAssertEqual(review.counted, 16)
        XCTAssertEqual(review.placement, 0.005, accuracy: 0.001)
    }

    func testASoundWithoutADelayOrNotKnownGivesNoHint() throws {
        let rate = 44_100.0
        let (samples, grid) = plucksOnBars(bpm: 100, rate: rate) { _ in 0 }
        let dry = TimingReview.review(samples: samples, sampleRate: rate, grid: grid, stamp: measured,
                                      soundHasDelay: false)
        guard case .review(let review) = dry else { return XCTFail("no review: \(dry)") }
        XCTAssertEqual(review.hints, [])
        // A caller that knows nothing of the sound, such as a take without a sound stamp, is reviewed without a hint.
        XCTAssertEqual(try XCTUnwrap(self.review(samples, rate: rate, grid: grid, stamp: measured)).hints, [])
    }

    func testTheDelayHintReadsInEnglishAndGerman() {
        Texts.language = .english
        XCTAssertEqual(TimingReview.Hint.delayInTheSound.text,
                       "Delay in the sound: echoes may count as notes. For exact practice choose a dry sound.")
        Texts.language = .german
        XCTAssertEqual(TimingReview.Hint.delayInTheSound.text,
                       "Delay im Sound: Echos können als Töne zählen. Für genaues Üben einen trockenen Sound wählen.")
    }

    // MARK: No review

    func testEachReasonForNoReviewInItsOrder() {
        let rate = 44_100.0
        let (samples, grid) = plucksOnBars(bpm: 120, rate: rate, bars: 2) { _ in 0 }
        var clickOff = measured
        clickOff.clickOnThroughout = false
        var handSet = measured
        handSet.latency.amp = AmpPart(seconds: 0.02, origin: .setByHand)
        var unknown = measured
        unknown.latency.amp = nil

        XCTAssertEqual(reason(samples, rate: rate, grid: nil, stamp: measured), .noBars)
        XCTAssertEqual(reason(samples, rate: rate, grid: nil, stamp: nil), .noBars)
        XCTAssertEqual(reason(samples, rate: rate, grid: grid, stamp: nil), .recordedBeforeTheStamp)
        XCTAssertEqual(reason(samples, rate: rate, grid: grid, stamp: clickOff), .clickNotOnThroughout)
        var both = clickOff
        both.latency.amp = nil
        XCTAssertEqual(reason(samples, rate: rate, grid: grid, stamp: both), .clickNotOnThroughout)
        XCTAssertEqual(reason(samples, rate: rate, grid: grid, stamp: handSet), .ampPartNotMeasured)
        XCTAssertEqual(reason(samples, rate: rate, grid: grid, stamp: unknown), .ampPartNotMeasured)
        var bluetooth = measured
        bluetooth.latency.outputKind = .bluetooth
        XCTAssertEqual(reason(samples, rate: rate, grid: grid, stamp: bluetooth), .clickOnBluetooth)
        var bluetoothByHand = handSet
        bluetoothByHand.latency.outputKind = .bluetooth
        XCTAssertEqual(reason(samples, rate: rate, grid: grid, stamp: bluetoothByHand), .ampPartNotMeasured)
        var bluetoothUneven = measured(spread: 0.004)
        bluetoothUneven.latency.outputKind = .bluetooth
        XCTAssertEqual(reason(samples, rate: rate, grid: grid, stamp: bluetoothUneven), .clickOnBluetooth)
        var airPlay = measured
        airPlay.latency.outputKind = .airPlay
        XCTAssertEqual(reason(samples, rate: rate, grid: grid, stamp: airPlay), .clickOnAirPlay)
        let quiet = take([], seconds: 3, rate: rate)
        XCTAssertEqual(reason(quiet, rate: rate, grid: grid, stamp: measured(spread: 0.004)), .accuracyNotGoodEnough)
        XCTAssertEqual(reason(quiet, rate: rate, grid: grid, stamp: measured), .tooFewOnsets)
        XCTAssertNil(reason(samples, rate: rate, grid: grid, stamp: measured))
    }

    func testATakeWithoutClearNotesHasNoReview() {
        let rate = 44_100.0
        let grid = BeatGrid(bpm: 120, beatsPerBar: 4, offset: 0.15)
        let quiet = take([], seconds: 3, rate: rate)
        XCTAssertEqual(reason(quiet, rate: rate, grid: grid, stamp: measured), .tooFewOnsets)
        let three = take((0..<3).map { Note(time: grid.offset + Double($0) * grid.secondsPerBeat) }, seconds: 3, rate: rate)
        XCTAssertEqual(reason(three, rate: rate, grid: grid, stamp: measured), .tooFewOnsets)
    }

    func testAReviewNeedsEightCountedOnsets() {
        // Two bars of quarters; the number waits for the owner's word and lives in one constant.
        let rate = 44_100.0
        let grid = BeatGrid(bpm: 120, beatsPerBar: 4, offset: 0.15)
        func beats(_ count: Int) -> [Float] {
            take((0..<count).map { Note(time: grid.offset + Double($0) * grid.secondsPerBeat) }, seconds: 5, rate: rate)
        }
        XCTAssertEqual(reason(beats(7), rate: rate, grid: grid, stamp: measured), .tooFewOnsets)
        XCTAssertNil(reason(beats(8), rate: rate, grid: grid, stamp: measured))
    }

    func testTheReasonsReadInEnglishAndGerman() {
        let english: [NoReviewReason: String] = [
            .noBars: "No timing review: recorded without the click.",
            .clickNotOnThroughout: "No timing review: the click was not on for the whole take.",
            .recordedBeforeTheStamp: "No timing review: recorded before the measurement.",
            .ampPartNotMeasured: "No timing review: click latency not measured.",
            .clickOnBluetooth: "No timing review: the click went to a Bluetooth output.",
            .clickOnAirPlay: "No timing review: the click went to an AirPlay output.",
            .accuracyNotGoodEnough: "No timing review: accuracy not good enough. Measure the click latency again.",
            .tooFewOnsets: "No timing review: too few clear notes.",
        ]
        let german: [NoReviewReason: String] = [
            .noBars: "Keine Timing-Auswertung: ohne Klick aufgenommen.",
            .clickNotOnThroughout: "Keine Timing-Auswertung: Der Klick lief nicht während der ganzen Aufnahme.",
            .recordedBeforeTheStamp: "Keine Timing-Auswertung: vor der Messung aufgenommen.",
            .ampPartNotMeasured: "Keine Timing-Auswertung: Klick-Latenz nicht gemessen.",
            .clickOnBluetooth: "Keine Timing-Auswertung: Der Klick lief über einen Bluetooth-Ausgang.",
            .clickOnAirPlay: "Keine Timing-Auswertung: Der Klick lief über einen AirPlay-Ausgang.",
            .accuracyNotGoodEnough: "Keine Timing-Auswertung: Genauigkeit nicht gut genug. Miss die Klick-Latenz noch einmal.",
            .tooFewOnsets: "Keine Timing-Auswertung: zu wenige klare Töne.",
        ]
        Texts.language = .english
        for (reason, text) in english { XCTAssertEqual(reason.text, text) }
        Texts.language = .german
        for (reason, text) in german { XCTAssertEqual(reason.text, text) }
    }
}
