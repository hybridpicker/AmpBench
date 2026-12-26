import Accelerate
import Foundation

/// Finds the notes and strums in a recorded guitar, also over strings that still ring.
///
/// It looks for attacks in what is new in the sound (`FreshSound`), in steps of a millisecond: the next 4 ms against
/// the 30 ms before. Attacks that follow each other closely are one strum. A single note counts by its start, a chord
/// by the middle of its strum, found from the moment half of its new sound is there (`middle(ofStrumHalf:)`).
///
/// A take is read three times, block by block: for its loudest channel, for the loudness of what is new in it in
/// steps, and around each attack to place it. So a long take is never held whole, only its steps (8 bytes per
/// millisecond).
enum NoteDetector {
    struct Note: Equatable {
        /// Where the note begins, for a strum its first string, in seconds in the file.
        var start: Double
        /// Where it counts: a single note at its start, a chord in the middle of the strum.
        var time: Double
        /// The loudest new sample in the first 5 ms of its attack.
        var level: Float
        /// The sound is louder after it than before. A hand or pick that only touches the ringing strings stops them,
        /// so it gets quieter.
        var isLouder = true
        var isClear = true
        /// It hardly stands out from the sound before it, so it may be in the wrong place.
        var isFaint: Bool { contrast < NoteDetector.faintContrast }
        /// It counts by the middle of its strum.
        var isStrum: Bool { time > start }
        /// How much more new sound its first 10 ms bring than the 20 ms before: 5 and more on clean notes, below
        /// `faintContrast` when it hardly stands out from what sounds already.
        var contrast = 10.0
    }

    /// What a take holds: its notes and how loud what is new in it is.
    struct Hearing {
        var notes: [Note] = []
        var frames = 0
        /// Mean squares of what is new, in steps of a millisecond.
        var fresh: [Float] = []

        /// The loudest 4 ms of new sound between two moments, as a root mean square.
        func loudestNew(from: Double, to: Double) -> Double {
            let start = max(Int(from * 1000), 0), end = min(Int(to * 1000), fresh.count) - attackSteps
            guard end > start else { return 0 }
            var loudest: Float = 0
            for step in start..<end { loudest = max(loudest, fresh[step..<step + attackSteps].reduce(0, +)) }
            return Double(loudest / Float(attackSteps)).squareRoot()
        }
    }

    /// Below this a note hardly stands out: its place may be another string's, or a swell in a driven sound.
    static let faintContrast = 2.0
    /// Below this it is no note to rely on at all.
    private static let slightestContrast = 1.4

    /// Quieter than this share of the take's median note (18 dB below it), a note is unsure.
    private static let quietShare: Float = 0.125
    /// A picked note begins with at least this share of its loudness (`Attack.rise`): 0.7 and more on generated plucks,
    /// up to 0.35 on notes that swell in over 10 ms or more.
    private static let slowestRise = 0.38
    /// The string after a faint beginning, on the owner's strums; in a generated legato note it is 0.7.
    private static let jumpingRise = 0.9

    /// Half of a single string's new sound is there this long after its start: 5.9 ms in the median of 64 notes
    /// recorded on the owner's guitar (2026-12-26), half of them between 5 and 7.
    static let singleString = 0.006
    /// Up to this much longer it is still a single string, counted by its start.
    private static let singleStringMargin = 0.004
    /// The stretch after the start in which a strum's new sound is added up.
    private static let strumSeconds = 0.048
    /// Attacks this close belong to one note: strings of a strum, the pick on the string before them.
    private static let noteSeconds = 0.060
    /// Attacks this close follow each other like the strings of a chord.
    private static let stringSeconds = 0.012

    private static let attackSteps = 4
    private static let beforeSteps = 30
    private static let attackRatio = 3.0
    private static let blockFrames = 65_536

    static func notes(in samples: [Float], sampleRate: Double) -> [Note] {
        hear(samples, sampleRate: sampleRate).notes
    }

    static func hear(_ samples: [Float], sampleRate: Double) -> Hearing {
        hear(sampleRate: sampleRate) { body in
            samples.withUnsafeBufferPointer { buffer in
                var start = 0
                while start < buffer.count {
                    let end = min(start + blockFrames, buffer.count)
                    body([UnsafeBufferPointer(rebasing: buffer[start..<end])])
                    start = end
                }
            }
            return true
        } ?? Hearing()
    }

    /// The notes of a take that `read` hands over block by block from the start, one buffer per channel, each time
    /// it is called. Nil when a reading stopped before the end.
    static func hear(sampleRate: Double, read: (([UnsafeBufferPointer<Float>]) -> Void) throws -> Bool) rethrows -> Hearing? {
        var peaks: [Float] = []
        var frames = 0
        guard try read({ block in
            if peaks.isEmpty { peaks = Array(repeating: 0, count: block.count) }
            for (channel, samples) in block.enumerated() where channel < peaks.count {
                peaks[channel] = max(peaks[channel], samples.isEmpty ? 0 : vDSP.maximumMagnitude(samples))
            }
            frames += block.first?.count ?? 0
        }) else { return nil }
        guard let channel = peaks.indices.max(by: { peaks[$0] < peaks[$1] }), peaks[channel] > 0, sampleRate > 0 else {
            return Hearing(frames: frames)
        }

        var steps = Steps(sampleRate: sampleRate)
        guard try read({ if channel < $0.count { steps.add($0[channel]) } }) else { return nil }
        let begins = attacks(in: steps)
        guard !begins.isEmpty else { return Hearing(frames: frames, fresh: steps.fresh) }

        var placer = Placer(begins: begins, frames: frames, sampleRate: sampleRate)
        guard try read({ if channel < $0.count { placer.add($0[channel]) } }) else { return nil }
        return Hearing(notes: notes(from: placer.attacks, steps: steps), frames: frames, fresh: steps.fresh)
    }

    // MARK: While it is played

    /// Finds the same notes while they are played. Every moment is worked out once; a note comes `settleSeconds` after
    /// its start, when all that decides on it has been heard. Whether it is quiet against the others is left to
    /// `marked`, since the others are not all known yet.
    struct Follower {
        /// The attacks that could belong to a note, what sounds after the last of them and the steps to get there.
        static let settleSeconds = 0.14
        /// How often the floor follows, and the most steps it is found from, spread evenly over all that was heard.
        private static let floorEvery = 0.25, floorSteps = 10_000

        private var steps: Steps
        private var scanner = Scanner()
        private var placer: Placer
        private var floor = Double.infinity
        private var floorAt = 0
        private var waiting: [Attack] = []

        init(sampleRate: Double) {
            steps = Steps(sampleRate: sampleRate)
            placer = Placer(begins: [], frames: .max, sampleRate: sampleRate, lag: 0.25)
        }

        mutating func add(_ samples: UnsafeBufferPointer<Float>) -> [Note] {
            steps.add(samples)
            let count = steps.fresh.count
            if count > steps.first + 1, floorAt == 0 || count >= floorAt + Int(Self.floorEvery * 1000) {
                let every = (count - steps.first) / Self.floorSteps + 1
                floor = NoteDetector.floor(of: stride(from: steps.first, to: count - 1, by: every).map { steps.fresh[$0] })
                floorAt = count
            }
            placer.expect(scanner.advance(over: steps.fresh, first: steps.first, floor: floor))
            placer.add(samples)
            waiting += placer.takeAttacks()
            var notes: [Note] = []
            while let first = waiting.first, first.time + Self.settleSeconds <= Double(steps.fresh.count) / 1000 {
                let own = waiting.prefix { $0.time - first.time <= noteSeconds }
                if let note = note(from: Array(own), steps: steps) { notes.append(note) }
                waiting.removeFirst(own.count)
            }
            return notes
        }
    }

    // MARK: Steps

    /// How loud the sound is and how much of it is new, as mean squares in steps of a millisecond.
    private struct Steps {
        private(set) var sound: [Float] = []
        private(set) var fresh: [Float] = []
        private var source: FreshSound
        private var soundMeter: Meter
        private var freshMeter: Meter
        /// The first step in which what is new can be told.
        let first: Int

        init(sampleRate: Double) {
            source = FreshSound(sampleRate: sampleRate)
            soundMeter = Meter(perStep: sampleRate / 1000)
            freshMeter = Meter(perStep: source.rate / 1000)
            first = Int(Double(source.warmUp) / source.rate * 1000) + 2
        }

        mutating func add(_ samples: UnsafeBufferPointer<Float>) {
            soundMeter.add(samples, to: &sound)
            source.add(samples) { freshMeter.add($0, to: &fresh) }
        }

        /// The root mean square of the sound between two moments, in seconds.
        func loudness(from: Double, to: Double) -> Double {
            let start = min(max(Int((from * 1000).rounded()), 0), sound.count)
            let end = min(max(Int((to * 1000).rounded()), start), sound.count)
            guard end > start else { return 0 }
            return (sound[start..<end].reduce(0.0) { $0 + Double($1) } / Double(end - start)).squareRoot()
        }
    }

    /// Adds up squares step by step, over blocks of any length.
    private struct Meter {
        let perStep: Double
        private var step = 0
        private var frame = 0
        private var sum: Float = 0

        init(perStep: Double) { self.perStep = perStep }

        mutating func add(_ samples: UnsafeBufferPointer<Float>, to steps: inout [Float]) {
            guard let base = samples.baseAddress else { return }
            var at = 0
            while at < samples.count {
                let start = Int(Double(step) * perStep), end = Int(Double(step + 1) * perStep)
                let count = min(end - frame, samples.count - at)
                var part: Float = 0
                vDSP_svesq(base + at, 1, &part, vDSP_Length(count))
                sum += part
                at += count
                frame += count
                if frame == end {
                    steps.append(sum / Float(end - start))
                    sum = 0
                    step += 1
                }
            }
        }
    }

    // MARK: Attacks

    /// The steps attacks begin in: four steps on average three times as strong as the thirty before them. The floor
    /// follows the recording, so soft playing is heard.
    private static func attacks(in steps: Steps) -> [Int] {
        var scanner = Scanner()
        return scanner.advance(over: steps.fresh, first: steps.first, floor: floor(of: steps.fresh.dropFirst(steps.first).dropLast()))
    }

    /// What is new is taken for noise up to here: four times the level its quietest twentieth stays below.
    private static func floor(of fresh: some Collection<Float>) -> Double {
        guard !fresh.isEmpty else { return .infinity }
        return max(Double(fresh.sorted()[fresh.count / 20]) * 4, 1e-13)
    }

    /// Looks through the steps for attacks, going on where it stopped when more steps have come.
    private struct Scanner {
        private var step: Int?

        mutating func advance(over steps: [Float], first: Int, floor: Double) -> [Int] {
            let count = steps.count - 1
            guard count > first + beforeSteps + attackSteps + 1 else { return [] }
            var step = self.step ?? first + beforeSteps + 1
            guard step < count - attackSteps - 1 else { return [] }
            var begins: [Int] = []
            steps.withUnsafeBufferPointer { fresh in
                var before = 0.0, now = 0.0
                func sums() {
                    before = (step - beforeSteps - 1..<step - 1).reduce(0) { $0 + Double(fresh[$1]) }
                    now = (step..<step + attackSteps).reduce(0) { $0 + Double(fresh[$1]) }
                }
                sums()
                while step < count - attackSteps - 1 {
                    // The step just before belongs to the attack when it starts late in it, so it is not in `before`.
                    if now / Double(attackSteps) >= attackRatio * max(before / Double(beforeSteps), floor) {
                        var top: Float = 0
                        for index in step..<step + attackSteps { top = max(top, fresh[index]) }
                        let begin = (step..<step + attackSteps).first { fresh[$0] >= top * 0.15 } ?? step
                        begins.append(begin)
                        step = begin + 6
                        if step < count - attackSteps - 1 { sums() }
                    } else {
                        before += Double(fresh[step - 1]) - Double(fresh[step - beforeSteps - 1])
                        now += Double(fresh[step + attackSteps]) - Double(fresh[step])
                        step += 1
                    }
                }
            }
            self.step = step
            return begins
        }
    }

    struct Attack: Equatable {
        var time: Double
        /// The loudest new sample in its first 5 ms.
        var level: Float
        /// From its time until half of what is new in the 48 ms after it is there.
        var half: Double
        /// How loud its first 1.5 ms are against its first 10 ms.
        var rise: Double
        /// How loud its first 10 ms are against the 20 ms before it.
        var contrast: Double
    }

    /// Places each attack in the samples around it, keeping only those of the block read and the next attack's.
    private struct Placer {
        private var begins: [Int]
        let frames: Int
        let sampleRate: Double
        /// Frames kept although no attack asks for them yet, for a listener that finds attacks later than it hears them.
        let lag: Int
        private(set) var attacks: [Attack] = []
        private var next = 0
        private var buffer: [Float] = []
        private var bufferStart = 0

        /// What is new can be told once a window has passed; a little more settles the filters.
        private static let lead = 0.090
        private static let tail = 0.060

        init(begins: [Int], frames: Int, sampleRate: Double, lag: Double = 0) {
            self.begins = begins
            self.frames = frames
            self.sampleRate = sampleRate
            self.lag = Int(lag * sampleRate)
        }

        mutating func expect(_ more: [Int]) { begins += more }

        /// Hands over the attacks placed since the last time.
        mutating func takeAttacks() -> [Attack] {
            defer {
                attacks = []
                begins.removeFirst(next)
                next = 0
            }
            return attacks
        }

        private func start(of begin: Int) -> Int { max(Int((Double(begin) / 1000 - Self.lead) * sampleRate), 0) }

        mutating func add(_ block: UnsafeBufferPointer<Float>) {
            buffer.append(contentsOf: block)
            let position = bufferStart + buffer.count
            while next < begins.count {
                let from = start(of: begins[next])
                let end = min(Int((Double(begins[next]) / 1000 + Self.tail) * sampleRate), frames)
                guard end <= position else { break }
                if from >= bufferStart, end > from {
                    buffer.withUnsafeBufferPointer {
                        attacks.append(place(begins[next], in: UnsafeBufferPointer(rebasing: $0[(from - bufferStart)..<(end - bufferStart)]),
                                             from: from))
                    }
                }
                next += 1
            }
            let keep = min(next < begins.count ? start(of: begins[next]) : position, position - lag)
            let dropped = min(max(keep - bufferStart, 0), buffer.count)
            buffer.removeFirst(dropped)
            bufferStart += dropped
        }

        private func place(_ begin: Int, in samples: UnsafeBufferPointer<Float>, from: Int) -> Attack {
            var source = FreshSound(sampleRate: sampleRate)
            var fresh: [Float] = []
            source.add(samples) { fresh.append(contentsOf: $0) }
            let rate = source.rate
            let zero = Double(from) / sampleRate - source.delay
            func index(_ time: Double) -> Int { min(max(Int((time - zero) * rate), 0), fresh.count) }
            let low = index(Double(begin - 1) / 1000), high = index(Double(begin + 2) / 1000 + source.delay)
            let peak = fresh[low..<high].reduce(Float(0)) { max($0, abs($1)) }
            var first = (low..<high).first { abs(fresh[$0]) >= peak * 0.3 } ?? low
            let quiet = max(first - Int(0.006 * rate), 0)..<max(first - Int(0.0015 * rate), 0)
            let noise = fresh[quiet].reduce(Float(0)) { max($0, abs($1)) }
            while first > low, abs(fresh[first - 1]) > max(noise, peak * 0.05) { first -= 1 }
            let level = fresh[first..<min(first + Int(0.005 * rate), fresh.count)].reduce(Float(0)) { max($0, abs($1)) }
            // The note began somewhere between the last quiet sample and the first that stands out.
            func rms(_ from: Double, _ to: Double) -> Double {
                func place(_ time: Double) -> Int { min(max(first + Int(time * rate), 0), fresh.count) }
                let part = fresh[place(from)..<place(to)]
                return (part.reduce(0.0) { $0 + Double($1 * $1) } / Double(max(part.count, 1))).squareRoot()
            }
            let time = zero + (Double(first) - 0.5) / rate
            return Attack(time: startFromSilence(near: time, in: samples, from: from) ?? time, level: level,
                          half: half(of: fresh, from: first, rate: rate), rise: rms(0, 0.0015) / max(rms(0, 0.010), 1e-12),
                          contrast: rms(0, 0.010) / max(rms(-0.022, -0.002), 1e-9))
        }

        /// The first sample that stands out of silence, half a sample less: as exact as the latency measurement places its
        /// clicks. Nil when something sounded before.
        private func startFromSilence(near time: Double, in samples: UnsafeBufferPointer<Float>, from: Int) -> Double? {
            let center = Int(time * sampleRate) - from
            let millisecond = Int(sampleRate / 1000)
            let start = center - millisecond, end = min(center + 2 * millisecond, samples.count)
            let quiet = center - 12 * millisecond
            guard quiet >= 0, start < end else { return nil }
            func peak(_ range: Range<Int>) -> Float { range.reduce(Float(0)) { max($0, abs(samples[$1])) } }
            let loudest = peak(start..<end)
            let before = max(peak(quiet..<start), 0.00005)
            guard before <= loudest * 0.02, var first = (start..<end).first(where: { abs(samples[$0]) >= loudest * 0.3 }) else {
                return nil
            }
            while first > start, abs(samples[first - 1]) > before { first -= 1 }
            return (Double(first + from) - 0.5) / sampleRate
        }

        /// When half of what an attack adds to the sound is there, in seconds after it.
        private func half(of fresh: [Float], from: Int, rate: Double) -> Double {
            let first = max(from - Int(0.002 * rate), 0)
            let end = min(from + Int(NoteDetector.strumSeconds * rate), fresh.count)
            let quiet = max(first - Int(0.018 * rate), 0)..<first
            guard !quiet.isEmpty, first < end else { return 0 }
            // What went on before does not belong to it: the median of a squared noise is 0.455 of its mean.
            let squares = fresh[quiet].map { $0 * $0 }.sorted()
            let before = squares[squares.count / 2] / 0.455
            var sum: Float = 0
            let sums = fresh[first..<end].map { value -> Float in
                sum += value * value - before
                return sum
            }
            guard sum > 0, let half = sums.firstIndex(where: { $0 >= sum / 2 }) else { return 0 }
            return max(Double(first + half - from) / rate, 0)
        }
    }

    // MARK: Notes

    /// The notes among the attacks, one for everything within 60 ms: the first after which the sound goes on.
    private static func notes(from attacks: [Attack], steps: Steps) -> [Note] {
        var groups: [[Attack]] = []
        for attack in attacks {
            if let first = groups.last?.first, attack.time - first.time <= noteSeconds {
                groups[groups.count - 1].append(attack)
            } else {
                groups.append([attack])
            }
        }
        return marked(groups.compactMap { note(from: $0, steps: steps) })
    }

    /// Notes with those marked unsure that are much quieter than the others.
    static func marked(_ notes: [Note]) -> [Note] {
        let levels = notes.filter(\.isLouder).map(\.level).sorted()
        guard !levels.isEmpty else { return notes }
        let typical = levels[levels.count / 2]
        return notes.map { note in
            var note = note
            note.isClear = note.isClear && note.level >= typical * quietShare
            return note
        }
    }

    /// The middle of a strum whose new sound is half there after `half`. Every string's new sound fades in the same way, half
    /// of it within `singleString`; strings spread evenly over a strum add up to a sound whose half comes later than
    /// their middle by that much for a short strum and by up to 1.4 times as much for a long one.
    static func middle(ofStrumHalf half: Double) -> Double {
        let fade = singleString / log(2)
        /// When half the sound of a strum this long is there.
        func halfTime(_ strum: Double) -> Double {
            let atEnd = 1 - fade / strum * (1 - exp(-strum / fade))
            if atEnd <= 0.5 { return -fade * log(0.5 * (strum / fade) / (exp(strum / fade) - 1)) }
            var time = strum / 2
            for _ in 0..<30 { time = strum / 2 + fade * (1 - exp(-time / fade)) }
            return time
        }
        var low = 0.0005, high = 0.2
        for _ in 0..<30 {
            let strum = (low + high) / 2
            if halfTime(strum) < half { low = strum } else { high = strum }
        }
        return (low + high) / 4
    }

    private static func note(from group: [Attack], steps: Steps) -> Note? {
        // Sounds that follow each other closely belong together, like the strings of a chord.
        var chains: [[Attack]] = []
        for attack in group {
            if let last = chains.last?.last, attack.time - last.time <= stringSeconds {
                chains[chains.count - 1].append(attack)
            } else {
                chains.append([attack])
            }
        }
        func level(_ chain: [Attack]) -> Float { chain.map(\.level).max() ?? 0 }
        // A touch is faint against the note. And after a note the sound goes on; after the pick only touched or stopped
        // the string it is quiet until the note.
        let chain = chains.indices.first { index in
            guard index + 1 < chains.count else { return true }
            guard level(chains[index]) >= level(chains[index + 1]) * 0.35 else { return false }
            let end = chains[index][chains[index].count - 1].time, next = chains[index + 1][0].time
            return steps.loudness(from: end + 0.004, to: next - 0.002)
                >= 0.35 * steps.loudness(from: next + 0.004, to: next + 0.024)
        }.map { chains[$0] } ?? group
        let top = level(chain)
        guard let first = chain.first(where: { $0.level >= top * 0.25 }) else { return nil }
        // Hands damping the strings make a noise too, but the sound does not go on after it.
        let before = steps.loudness(from: group[0].time - 0.040, to: group[0].time - 0.003)
        guard steps.loudness(from: first.time + 0.010, to: first.time + 0.060) >= before * 0.5 else { return nil }
        let middle = first.half <= singleString + singleStringMargin ? 0 : middle(ofStrumHalf: first.half)
        // A swell or a legato note grows out of nothing. A strum may begin faintly too, but its next string jumps in.
        let next = chain.first { $0.time > first.time }
        let isPicked = first.rise >= slowestRise || next.map { $0.rise >= jumpingRise || $0.level >= first.level * 4 } ?? false
        let after = steps.loudness(from: first.time + 0.010, to: first.time + 0.050)
        return Note(start: first.time, time: first.time + middle, level: first.level, isLouder: after > before,
                    isClear: isPicked && first.contrast >= slightestContrast, contrast: first.contrast)
    }
}
