import Foundation

extension TimingReview {
    /// How the player divides one beat, on the grid "Mixed".
    public enum BeatFeel: Equatable, Sendable {
        /// Eighths and sixteenths.
        case straight
        /// Two notes, the second at the player's own swing.
        case swung
        case triplet
        /// What was played between the beats fits two of these about equally, or is swung while the swing is not known
        /// yet. Only the beat itself is a grid point.
        case unclear

        /// Where the four grid points of the beat lie, as shares of it. Nil for one this feel does not have.
        func places(swing: Double) -> [Double?] {
            switch self {
            case .straight: return [0, 0.25, 0.5, 0.75]
            case .swung: return [0, nil, swing, nil]
            case .triplet: return [0, 1.0 / 3, 2.0 / 3, nil]
            case .unclear: return [0, nil, nil, nil]
            }
        }
    }

    /// The feel of every beat of a take, numbered from the first beat of its bars, 0 on. A beat outside them is straight.
    public struct BeatFeels: Equatable, Sendable {
        var firstBeat = 0
        var feels: [BeatFeel] = []

        public subscript(beat: Int) -> BeatFeel {
            feels.indices.contains(beat - firstBeat) ? feels[beat - firstBeat] : .straight
        }
    }

    /// What `mixture(of:on:)` found.
    struct Mixture {
        var feels = BeatFeels()
        /// Where the player's own beats lie against the click, positive later. The catch windows lie around it: those of
        /// sixteenths are too narrow for someone who plays well behind the click.
        var lead = 0.0
        /// Nil when nothing was swung, or in too few beats to measure it.
        var swing: Double?
        /// Beats were swung, but too few to know how far.
        var isFindingSwing = false
        /// At least a fifth of the beats with something between them are unclear.
        var isOftenUnclear = false
        /// Played too fast or too unevenly to tell the feels apart at all: every beat with something between it and the
        /// next is unclear.
        var isTooClose = false
    }

    /// How each beat was divided: straight, swung or in triplets, and how far the player swings.
    ///
    /// A single note between two beats does not say it: at 100 BPM a swung eighth and the last sixteenth lie 50 ms
    /// apart. So the feel goes on from beat to beat until the notes speak clearly for another one (the cheapest way
    /// through all beats, after Viterbi). Where the second best way is almost as good, the beat is unclear, and what lies
    /// between it and the next does not count: no number rather than a wrong one.
    ///
    /// The notes are compared where they would lie without the player's own distance from the click, and as strictly as
    /// the player is steady on the beats. So neither laid back playing nor a wide spread passes for another feel.
    static func mixture(of notes: [NoteDetector.Note], on grid: BeatGrid) -> Mixture {
        let beats = PlayedBeats(notes.filter { $0.isClear && $0.isLouder && !$0.isFaint }.map(\.time).sorted(), on: grid)
        guard !beats.between.isEmpty else { return Mixture() }
        guard beats.canTellFeels || beats.between.allSatisfy(\.isEmpty) else {
            let feels = beats.between.map { $0.isEmpty ? BeatFeel.straight : .unclear }
            return Mixture(feels: BeatFeels(firstBeat: beats.firstBeat, feels: feels), lead: beats.lead, isOftenUnclear: true, isTooClose: true)
        }

        var way = beats.cheapestWay(swing: .unknown)
        var swing: Double?
        for _ in 0..<4 {
            guard let found = beats.swing(in: way.feels), found != swing else { break }
            swing = found
            way = beats.cheapestWay(swing: .known(found))
        }
        // A swing is one more number to fit the notes with. It has to explain them clearly better than none. When it only
        // does so a little, the beats it would divide differently are unclear.
        var isDoubtful = [Bool](repeating: false, count: way.feels.count)
        if swing != nil {
            let without = beats.cheapestWay(swing: .none)
            if way.cost + PlayedBeats.worthASwing > without.cost {
                if way.cost < without.cost { isDoubtful = zip(way.feels, without.feels).map { $0 != $1 } }
                swing = nil
                way = without
            }
        }

        var mixture = Mixture(feels: BeatFeels(firstBeat: beats.firstBeat, feels: way.feels), lead: beats.lead, swing: swing)
        var divided = 0, unclear = 0
        for (index, played) in beats.between.enumerated() where !played.isEmpty {
            divided += 1
            let isUnmeasured = swing == nil && way.feels[index] == .swung
            if isUnmeasured { mixture.isFindingSwing = true }
            guard isUnmeasured || isDoubtful[index] || way.margins[index] < PlayedBeats.clearMargin else { continue }
            mixture.feels.feels[index] = .unclear
            unclear += 1
        }
        // Beats without anything between them take the feel around them; an unmeasured swing says nothing there either.
        if swing == nil {
            for index in mixture.feels.feels.indices where mixture.feels.feels[index] == .swung { mixture.feels.feels[index] = .straight }
        }
        mixture.isOftenUnclear = unclear * 5 >= divided && unclear > 0
        return mixture
    }

    /// The notes of a take, beat by beat, and what each feel would cost them.
    private struct PlayedBeats {
        enum Swing {
            case none, unknown
            case known(Double)
        }

        struct Way {
            var feels: [BeatFeel]
            var cost: Double
            /// How much more the best way with another feel in this beat costs.
            var margins: [Double]
        }

        /// How much more a clear beat's second best feel costs: about nine to two against it.
        static let clearMargin = 1.5
        /// How much cheaper a measured swing makes the whole take.
        static let worthASwing = 6.0

        private static let feels: [BeatFeel] = [.straight, .swung, .triplet]
        /// A note that fits nowhere, or a second one at the same place.
        private static let stray = 6.0
        /// From straight to swung or triplets and back. Swung and triplets are both ternary and mix easily.
        private static let change = 2.5, smallChange = 0.7
        /// While the swing is not known any place in the range is as good, so it must not be free.
        private static let unknownSwing = 1.0
        /// Closer to straight than this a swing cannot be told from late eighths, later not from sixteenths. The grid of
        /// its own, swing eighths, knows no such limits.
        private static let swingRange = 0.56...0.72

        private let grid: BeatGrid
        private(set) var firstBeat = 0
        /// The note on each beat, in seconds.
        private var onBeat: [Double?] = []
        /// The notes between each beat and the next, in seconds.
        private(set) var between: [[Double]] = []
        /// The player's own distance from the click, and how far their beats lie around it.
        private(set) var lead = 0.0
        private var steadiness = 0.018

        init(_ times: [Double], on grid: BeatGrid) {
            self.grid = grid
            let beat = grid.secondsPerBeat
            func nearestBeat(_ time: Double) -> Double { ((time - grid.offset) / beat).rounded() }
            let offsets = times.map { $0 - grid.offset - nearestBeat($0) * beat }.filter { abs($0) < beat / 8 }.sorted()
            if offsets.count >= 4 {
                lead = offsets[offsets.count / 2]
                // Half of a normal distribution lies within 0.67 standard deviations.
                let half = offsets[offsets.count * 3 / 4] - offsets[offsets.count / 4]
                steadiness = min(max(half / 1.35, 0.010), 0.030)
            }
            // A note up to half a sixteenth before a beat belongs to it.
            let places = times.map { ($0 - grid.offset - lead) / beat + 0.125 }.map { Int($0.rounded(.down)) }
            guard let first = places.first, let last = places.last else { return }
            firstBeat = first
            onBeat = Array(repeating: nil, count: last - first + 1)
            between = Array(repeating: [], count: last - first + 1)
            for (time, place) in zip(times, places) {
                let isOnBeat = share(of: time, in: place - first) < 0.125
                if !isOnBeat { between[place - first].append(time) } else if onBeat[place - first] == nil { onBeat[place - first] = time }
            }
        }

        /// Whether the player is steady enough for this tempo. The places of swung eighths and triplets lie a twelfth of a beat
        /// from those of sixteenths. In simulated playing with about 1.2 to 1.5 standard deviations between them shuffle
        /// put 13 to 42 % of the notes in a wrong place.
        var canTellFeels: Bool { grid.secondsPerBeat / 12 >= 1.9 * steadiness }

        /// How far into its beat a note lies, without the player's own distance from the click.
        private func share(of time: Double, in index: Int) -> Double {
            (time - grid.offset - lead) / grid.secondsPerBeat - Double(firstBeat + index)
        }

        /// The median swing over the beats that are swung, from the player's own beats. Nil with too few of them.
        func swing(in feels: [BeatFeel]) -> Double? {
            let shares = feels.indices.compactMap { index -> Double? in
                guard feels[index] == .swung, between[index].count == 1, index + 1 < onBeat.count,
                      let from = onBeat[index], let to = onBeat[index + 1], to > from else { return nil }
                return (between[index][0] - from) / (to - from)
            }.sorted()
            guard shares.count >= minimumSwungBeats else { return nil }
            let middle = shares.count / 2
            let median = shares.count % 2 == 1 ? shares[middle] : (shares[middle - 1] + shares[middle]) / 2
            return min(max(median, Self.swingRange.lowerBound), Self.swingRange.upperBound)
        }

        /// What a feel costs the notes between a beat and the next: half the square of each distance, in standard deviations
        /// of the player's beats.
        private func cost(_ index: Int, _ feel: BeatFeel, swing: Swing) -> Double {
            let shares = between[index].map { share(of: $0, in: index) }
            guard !shares.isEmpty else { return 0 }
            func price(_ distance: Double) -> Double {
                let deviations = distance * grid.secondsPerBeat / steadiness
                return min(deviations * deviations / 2, Self.stray)
            }
            var places = [0.25, 0.5, 0.75], extra = 0.0
            switch (feel, swing) {
            case (.straight, _): break
            case (.swung, .none): return .infinity
            case (.swung, .unknown):
                let range = Self.swingRange
                places = [min(max(shares[0], range.lowerBound), range.upperBound)]
                extra = Self.unknownSwing
            case (.swung, .known(let swing)): places = [swing]
            case (.triplet, _): places = [1.0 / 3, 2.0 / 3]
            case (.unclear, _): return .infinity
            }
            var taken = Set<Int>()
            let sum = shares.reduce(extra) { sum, share in
                let nearest = places.indices.min { abs(places[$0] - share) < abs(places[$1] - share) } ?? 0
                return sum + (taken.insert(nearest).inserted ? price(share - places[nearest]) : Self.stray)
            }
            // Without its middle note a triplet is a swung eighth.
            return feel == .triplet && !taken.contains(0) ? sum + Self.stray : sum
        }

        /// The cheapest feels for all beats, with a price on every change.
        func cheapestWay(swing: Swing) -> Way {
            let feels = Self.feels, count = between.count
            func change(_ from: Int, _ to: Int) -> Double {
                from == to ? 0 : feels[from] == .straight || feels[to] == .straight ? Self.change : Self.smallChange
            }
            let costs = (0..<count).map { index in feels.map { cost(index, $0, swing: swing) } }
            // The cheapest way up to each beat, and on from it, for each of its feels.
            var before = costs, after = costs
            for index in 1..<max(count, 1) {
                for to in feels.indices {
                    before[index][to] += feels.indices.map { before[index - 1][$0] + change($0, to) }.min() ?? 0
                }
            }
            for index in (0..<max(count - 1, 0)).reversed() {
                for from in feels.indices {
                    after[index][from] += feels.indices.map { after[index + 1][$0] + change(from, $0) }.min() ?? 0
                }
            }
            var way = Way(feels: [], cost: before.last?.min() ?? 0, margins: [])
            for index in 0..<count {
                let through = feels.indices.map { feel in
                    costs[index][feel].isFinite ? before[index][feel] + after[index][feel] - costs[index][feel] : .infinity
                }
                let best = feels.indices.min { through[$0] < through[$1] } ?? 0
                way.feels.append(feels[best])
                way.margins.append((feels.indices.filter { $0 != best }.map { through[$0] }.min() ?? .infinity) - through[best])
            }
            return way
        }
    }
}
