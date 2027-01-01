import AmpText
import Foundation

/// What a take remembers about its click, so its timing review can be judged later: whether the click was on for
/// the whole take, and the click latency its bars rest on. Written only by recordings made since the timing review.
public struct TimingStamp: Codable, Equatable, Sendable {
    /// False as soon as the click was switched off at any moment, or when it never ran from the start.
    public var clickOnThroughout: Bool
    /// The click sounded only on every second beat after the count-in, 2 and 4 in 4/4. False in older stamps.
    public var backbeatOnly: Bool
    /// The click latency the bars were corrected by: the parts, whether the amp's part was measured, the output's kind.
    public var latency: ClickLatency

    public init(clickOnThroughout: Bool, backbeatOnly: Bool = false, latency: ClickLatency) {
        self.clickOnThroughout = clickOnThroughout
        self.backbeatOnly = backbeatOnly
        self.latency = latency
    }

    /// A stamp that cannot be read in full never passes for one with the click on and the amp part measured.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        clickOnThroughout = (try? c.decodeIfPresent(Bool.self, forKey: .clickOnThroughout)) ?? false
        backbeatOnly = (try? c.decodeIfPresent(Bool.self, forKey: .backbeatOnly)) ?? false
        latency = (try? c.decodeIfPresent(ClickLatency.self, forKey: .latency)) ?? ClickLatency()
    }
}

/// Follows the click through a recording for the take's timing stamp. Once the click is off, even for a moment, the
/// take is no longer one with the click on throughout.
public struct ClickWatch: Equatable, Sendable {
    public private(set) var onThroughout: Bool
    private let backbeatOnly: Bool

    public init(clickOnAtStart: Bool, backbeatOnly: Bool = false) {
        onThroughout = clickOnAtStart
        self.backbeatOnly = backbeatOnly
    }

    public mutating func clickSwitched(on: Bool) {
        if !on { onThroughout = false }
    }

    public func stamp(latency: ClickLatency) -> TimingStamp {
        TimingStamp(clickOnThroughout: onThroughout, backbeatOnly: backbeatOnly, latency: latency)
    }
}

/// A take's samples as the timing review reads them: from the start, block by block, as often as it needs, so a
/// long take is never held in memory whole. `TakeFile` reads a file this way.
public protocol TakeAudio {
    var sampleRate: Double { get }
    /// Hands `body` the take block by block from the start, one buffer per channel, all of the same length. False
    /// when it stopped before the end, such as when cancelled.
    func read(_ body: ([UnsafeBufferPointer<Float>]) -> Void) throws -> Bool
}

/// The look at a finished take against its click: every onset with its offset, the placement and the spread.
///
/// One pure entry point, `review(samples:sampleRate:grid:stamp:resolution:soundHasDelay:lastBar:)`, so the Linux
/// port can follow it line by line; a long take comes in through `TakeAudio` instead of its samples, by the same
/// rules. It knows nothing of devices, files or the window. Times are seconds in the file, offsets seconds with
/// positive meaning later than the click.
public struct TimingReview: Equatable, Sendable {
    public enum Outcome: Equatable, Sendable {
        case review(TimingReview)
        case noReview(NoReviewReason)

        /// The review, nil when there is none.
        public var review: TimingReview? {
            if case .review(let review) = self { return review }
            return nil
        }
    }

    /// The grid points onsets are matched to. The raw value is stored with takes and pieces: points per beat, and for
    /// swing eighths and the mixed grid numbers no older version knows, which then opens the take on quarters.
    public enum Resolution: Int, Codable, CaseIterable, Sendable {
        case quarters = 1
        case eighths = 2
        /// Two notes per beat, the second as late as the player puts it: that is measured, not judged.
        case swing = 20
        case triplets = 3
        case sixteenths = 4
        /// Everything in turn, from quarters to sixteenths, straight, swung or in triplets: found beat by beat.
        case mixed = 40

        public var pointsPerBeat: Int {
            switch self {
            case .swing: return 2
            case .mixed: return 4
            default: return rawValue
            }
        }

        /// The grid's name, for choosing it.
        public var name: String {
            switch self {
            case .quarters: return tr("Quarters")
            case .eighths: return tr("Eighths")
            case .swing: return tr("Swing eighths")
            case .triplets: return tr("Triplets")
            case .sixteenths: return tr("Sixteenths")
            case .mixed: return tr("Mixed")
            }
        }

        /// How many notes the review counted, on this grid: "16 notes on eighths".
        public func notes(_ count: Int) -> String {
            switch self {
            case .quarters: return tr("%d notes on quarters", count)
            case .eighths: return tr("%d notes on eighths", count)
            case .swing: return tr("%d notes on swing eighths", count)
            case .triplets: return tr("%d notes on triplets", count)
            case .sixteenths: return tr("%d notes on sixteenths", count)
            case .mixed: return tr("%d notes, mixed", count)
            }
        }
    }

    public struct Onset: Equatable, Sendable {
        public enum Status: Equatable, Sendable {
            case counted
            /// A later onset in a catch window that already has one, such as a delay echo.
            case laterInWindow
            /// Between the catch windows, such as a fill or a passing note.
            case outsideWindows
            /// In a catch window before the note that counts, or without one: a quiet note, legato, a swell, or a hand or
            /// pick touching the strings.
            case unsure
        }

        /// Where the onset lies in the file.
        public var time: Double
        /// The number of its grid point from the first beat of the bars, 0 on, or nil outside every window.
        public var gridPoint: Int?
        /// From its grid point, positive later. Nil outside every window.
        public var offset: Double?
        public var status: Status

        public var isCounted: Bool { status == .counted }
    }

    /// Something to know about a review that does not stop it.
    public enum Hint: Hashable, Sendable {
        /// The take's sound has a delay switched on: its echoes may be taken for notes.
        case delayInTheSound
        /// Many of the counted notes are strums, or sound like it in a strongly driven sound.
        case strums
        /// On the mixed grid: many beats could be swung as well as straight.
        case unclearBeats

        public var text: String {
            switch self {
            case .delayInTheSound:
                return tr("Delay in the sound: echoes may count as notes. For exact practice choose a dry sound.")
            case .strums:
                return tr("Strums count by their middle, which is only known to about 3 ms.")
            case .unclearBeats:
                return tr("Some notes between the beats fit shuffle and sixteenths alike. They do not count.")
            }
        }
    }

    /// The counted onsets of one kind of grid point, with their own placement and spread.
    public struct Part: Equatable, Sendable {
        public enum Kind: Equatable, Sendable {
            /// The beats of a take on swing eighths or the mixed grid.
            case beats
            /// The eighths between them, against the player's own swing.
            case ands
            /// The beats the click sounded on, when it sounded only on 2 and 4.
            case beatsWithClick
            /// The beats it left out.
            case beatsWithoutClick
            /// On the mixed grid what lies between the beats: straight eighths, the second and fourth sixteenths, swung
            /// eighths against the player's own swing, and the second and third notes of triplets.
            case eighths, sixteenths, swungEighths, triplets
        }

        public var kind: Kind
        public var counted: Int
        public var placement: Double
        public var spread: Double

        /// As the status line shows it: "Beats +3.1 ms, spread 8.0".
        public var text: String {
            switch kind {
            case .beats: return tr("Beats %+.1f ms, spread %.1f", placement * 1000, spread * 1000)
            case .ands: return tr("Ands %+.1f ms, spread %.1f", placement * 1000, spread * 1000)
            case .beatsWithClick: return tr("Beats with click %+.1f ms, spread %.1f", placement * 1000, spread * 1000)
            case .beatsWithoutClick: return tr("without click %+.1f ms, spread %.1f", placement * 1000, spread * 1000)
            case .eighths: return tr("Eighths %+.1f ms, spread %.1f", placement * 1000, spread * 1000)
            case .sixteenths: return tr("Sixteenths %+.1f ms, spread %.1f", placement * 1000, spread * 1000)
            case .swungEighths: return tr("Swing eighths %+.1f ms, spread %.1f", placement * 1000, spread * 1000)
            case .triplets: return tr("Triplets %+.1f ms, spread %.1f", placement * 1000, spread * 1000)
            }
        }
    }

    public var resolution: Resolution
    /// How far into the beat the player put the eighths between the beats, on swing eighths: 0.5 is straight, 0.67
    /// are triplets. On the mixed grid that of its swung beats, nil without enough of them. Nil on every other grid.
    public var swing: Double?
    /// How each beat was divided, on the mixed grid.
    public var feels = BeatFeels()
    /// The click sounded only on every second beat of a bar, 2 and 4 in 4/4.
    public var backbeatOnly = false
    /// Beats and ands apart on swing eighths, beats and each kind of note between them apart on the mixed grid, beats with
    /// and without click apart after a click on 2 and 4. Empty otherwise.
    public var parts: [Part] = []
    public var onsets: [Onset]
    /// The mean offset of the counted onsets.
    public var placement: Double
    /// The standard deviation of the counted offsets around the placement: the main number.
    public var spread: Double
    public var counted: Int
    public var hints: [Hint]
    /// How far the offsets may be off, plus or minus, in seconds: see `accuracy(of:)`.
    public var accuracy: Double
    /// Every bar of the take, each with its own placement and spread.
    public var bars: [Bar]

    /// What the status line adds for swing eighths, the mixed grid and a click on 2 and 4: "Swing 60 % · Beats …". Nil without.
    public var details: String? {
        let texts = [swing.map { tr("Swing %d %%", Int(($0 * 100).rounded())) }].compactMap { $0 } + parts.map(\.text)
        return texts.isEmpty ? nil : texts.joined(separator: " · ")
    }

    /// The share of the grid spacing a catch window reaches to each side of its grid point.
    public static let catchWindow = 0.35
    /// Further than this share of the grid spacing from its grid point, a note gives way to one much closer.
    static let farAhead = 0.2
    /// The fewest counted onsets a review rests on: two bars of quarters (provisional, until the owner confirms it).
    public static let minimumCounted = 8
    /// The worst review accuracy a review is given with; above it there is none.
    public static let worstAccuracy = 0.002
    /// How far the detector may place a clear attack off its true beginning, in seconds.
    public static let detectorUncertainty = 0.0005

    /// The review accuracy a take's stamp allows: half the measurement's spread, which is the range from its
    /// earliest to its latest click, added to the detector's uncertainty. Both are bounds, not standard deviations,
    /// so they add up. A calibration through the microphone brings its accuracy along. Nil when the amp part was neither
    /// measured nor calibrated.
    public static func accuracy(of stamp: TimingStamp) -> Double? {
        switch stamp.latency.amp?.origin {
        case .measured(let spread, _): return spread / 2 + detectorUncertainty
        // The calibration adds up its own errors, the detector's among them.
        case .calibrated(let accuracy, _): return accuracy
        case .setByHand, nil: return nil
        }
    }

    /// The accuracy as the status line shows it, such as "Accuracy ±1.1 ms".
    public static func accuracyText(_ accuracy: Double) -> String {
        tr("Accuracy ±%.1f ms", accuracy * 1000)
    }

    public static func review(samples: [Float], sampleRate: Double, grid: BeatGrid?, stamp: TimingStamp?,
                              resolution: Resolution = .quarters, soundHasDelay: Bool = false,
                              lastBar: Int? = nil) -> Outcome {
        if let reason = reasonBeforeListening(grid: grid, stamp: stamp) { return .noReview(reason) }
        return judge(NoteDetector.hear(samples, sampleRate: sampleRate), duration: Double(samples.count) / sampleRate, grid: grid, stamp: stamp, resolution: resolution, soundHasDelay: soundHasDelay, lastBar: lastBar)
    }

    /// The same review of a take read block by block. Nil when the reading stopped before the end.
    public static func review(_ audio: some TakeAudio, grid: BeatGrid?, stamp: TimingStamp?,
                              resolution: Resolution = .quarters, soundHasDelay: Bool = false,
                              lastBar: Int? = nil) throws -> Outcome? {
        if let reason = reasonBeforeListening(grid: grid, stamp: stamp) { return .noReview(reason) }
        guard let detected = try NoteDetector.hear(sampleRate: audio.sampleRate, read: audio.read) else { return nil }
        return judge(detected, duration: Double(detected.frames) / audio.sampleRate, grid: grid, stamp: stamp,
                     resolution: resolution, soundHasDelay: soundHasDelay, lastBar: lastBar)
    }

    static func judge(_ hearing: NoteDetector.Hearing, duration: Double, grid: BeatGrid?, stamp: TimingStamp?,
                      resolution: Resolution, soundHasDelay: Bool, lastBar: Int?) -> Outcome {
        let notes = hearing.notes.sorted { $0.time < $1.time }
        // Always there once `reasonBeforeListening` found nothing.
        guard let grid, let stamp, let accuracy = accuracy(of: stamp) else { return .noReview(.noBars) }
        var points = GridPoints(grid: grid, resolution: resolution, duration: duration, lastBar: lastBar)
        var swing: Double?
        if resolution == .swing {
            guard let own = Self.swing(of: notes, on: points) else { return .noReview(.tooFewSwungBeats) }
            points.swing = own
            swing = own
        }
        var isOftenUnclear = false
        if resolution == .mixed {
            let mixture = mixture(of: notes.filter { points.covers($0.time) }, on: grid)
            guard !mixture.isTooClose else { return .noReview(.feelsTooClose) }
            points.use(mixture)
            swing = mixture.swing
            isOftenUnclear = mixture.isOftenUnclear
        }
        let onsets = match(notes, to: points)
        let offsets = onsets.filter(\.isCounted).compactMap(\.offset)
        guard offsets.count >= minimumCounted, let numbers = Numbers(offsets) else { return .noReview(.tooFewOnsets) }
        guard muddle(in: hearing, notes: notes, onsets: onsets, on: points) <= mostMuddle else {
            return .noReview(.notesRunTogether)
        }
        guard !isCutOff(notes, onsets: onsets, by: points) else { return .noReview(.notesOffTheGrid) }
        return .review(TimingReview(resolution: resolution, swing: swing, feels: points.feels, backbeatOnly: stamp.backbeatOnly,
                                    parts: parts(of: onsets, on: points, backbeatOnly: stamp.backbeatOnly), onsets: onsets, placement: numbers.placement,
                                    spread: numbers.spread, counted: offsets.count,
                                    hints: hints(soundHasDelay: soundHasDelay, notes: notes, onsets: onsets)
                                        + (isOftenUnclear ? [.unclearBeats] : []), accuracy: accuracy,
                                    bars: bars(of: onsets, on: points, takeSpread: numbers.spread)))
    }

    /// The reason a take gets no review that is known without its samples, so a window need not read the file for it.
    public static func reasonBeforeListening(grid: BeatGrid?, stamp: TimingStamp?) -> NoReviewReason? {
        guard grid != nil else { return .noBars }
        guard let stamp else { return .recordedBeforeTheStamp }
        guard stamp.clickOnThroughout else { return .clickNotOnThroughout }
        guard let accuracy = accuracy(of: stamp) else { return .ampPartNotMeasured }
        switch stamp.latency.outputKind {
        case .wired: break
        case .bluetooth: return .clickOnBluetooth
        case .airPlay: return .clickOnAirPlay
        }
        // A tiny margin, so an accuracy that is 2 ms on paper is not refused for a rounding error.
        guard accuracy <= worstAccuracy + 1e-9 else { return .accuracyNotGoodEnough }
        return nil
    }

    /// Gives each note its grid point: the nearest one, when the note lies in its catch window. One note counts in each
    /// window: the first that makes the sound louder, since a hand or pick touching the strings before the note does
    /// not; without such a one the first clear note. When none is clear, none counts. A first note far ahead of the grid
    /// point gives way to one much closer: on quarters it is the swung eighth before the beat.
    static func match(_ notes: [NoteDetector.Note], to points: GridPoints) -> [Onset] {
        let reach = points.shortestSpacing * catchWindow
        let notes = notes.sorted { $0.time < $1.time }
        var windows: [Int: [Int]] = [:]
        var onsets = notes.enumerated().map { index, note -> Onset in
            let point = points.nearest(to: note.time)
            let offset = note.time - points.time(of: point)
            guard points.range.contains(point), abs(offset - points.lead) <= reach else {
                return Onset(time: note.time, gridPoint: nil, offset: nil, status: .outsideWindows)
            }
            windows[point, default: []].append(index)
            return Onset(time: note.time, gridPoint: point, offset: offset, status: .laterInWindow)
        }
        for indices in windows.values {
            let clear = indices.filter { notes[$0].isClear }
            let louder = clear.filter { notes[$0].isLouder }
            // A faint note may be in the wrong place. It never counts, nor does a softer sound beside it in its stead.
            let first = louder.first { !notes[$0].isFaint } ?? (louder.isEmpty ? clear.first : louder.first)
            func distance(_ index: Int) -> Double { abs((onsets[index].offset ?? .infinity) - points.lead) }
            let closer = first.flatMap { first in
                distance(first) <= points.shortestSpacing * farAhead ? nil
                    : louder.first { $0 > first && distance($0) < distance(first) / 2 }
            }
            let chosen = (closer ?? first).flatMap { notes[$0].isFaint ? nil : $0 }
            for index in indices where index <= chosen ?? indices[0] {
                onsets[index].status = index == chosen ? .counted : .unsure
            }
        }
        return onsets
    }

    private static func hints(soundHasDelay: Bool, notes: [NoteDetector.Note], onsets: [Onset]) -> [Hint] {
        let counted = zip(notes, onsets).filter { $0.1.isCounted }
        let strums = counted.filter { $0.0.isStrum }.count
        return (soundHasDelay ? [.delayInTheSound] : []) + (strums * 4 >= counted.count ? [.strums] : [])
    }

    /// How much of what was played could not be told apart, as a share of the grid points played: notes that hardly stand
    /// out from the sound before them, counted or not, and grid points without a note although about as much new sound
    /// comes there as with one. Full chords in sixteenths and strongly driven chords are like that: notes are found, but
    /// some at the wrong place, and nothing in a single note says so.
    static func muddle(in hearing: NoteDetector.Hearing, notes: [NoteDetector.Note], onsets: [Onset], on points: GridPoints) -> Double {
        let reach = points.shortestSpacing * catchWindow
        func newSound(at time: Double) -> Double { hearing.loudestNew(from: time - 0.002, to: time + 0.012) }
        var played = Set<Int>(), faint = 0, loudness: [Double] = []
        for (note, onset) in zip(notes, onsets) where note.isClear {
            if onset.isCounted, let point = onset.gridPoint {
                played.insert(point)
                loudness.append(newSound(at: note.start))
            } else if note.isFaint, note.isLouder || onset.gridPoint != nil, points.range.contains(points.nearest(to: note.time)) {
                faint += 1
                if let point = onset.gridPoint { played.insert(point) }
            }
        }
        guard let first = played.min(), let last = played.max(), !hearing.fresh.isEmpty else {
            return played.isEmpty ? 0 : Double(faint) / Double(played.count)
        }
        let typical = loudness.isEmpty ? 0 : loudness.sorted()[loudness.count / 2]
        let missed = (first...last).filter { point in
            guard !played.contains(point), points.has(point) else { return false }
            let time = points.time(of: point) + points.lead
            return hearing.loudestNew(from: time - reach, to: time + reach) >= typical / 2
        }.count
        return Double(faint + missed) / Double(played.count + missed)
    }

    static let mostMuddle = 0.27

    /// Whether a catch window cuts through the player's notes: some lie just inside its edge and more just outside it, on
    /// the same side. Then the counted ones are only the part that happened to fit, and their numbers would be wrong.
    /// Notes on their own place between the grid points, such as eighths on quarters, do not reach up to the edge.
    private static func isCutOff(_ notes: [NoteDetector.Note], onsets: [Onset], by points: GridPoints) -> Bool {
        let spacing = points.shortestSpacing
        var inside = (early: 0, late: 0), outside = (early: 0, late: 0), counted = 0
        for (note, onset) in zip(notes, onsets) {
            if let offset = onset.offset.map({ $0 - points.lead }) {
                guard onset.isCounted else { continue }
                counted += 1
                if offset > spacing * innerEdge { inside.late += 1 }
                if offset < -spacing * innerEdge { inside.early += 1 }
            } else if note.isClear {
                let point = points.nearest(to: note.time)
                let offset = note.time - points.time(of: point) - points.lead
                guard points.range.contains(point), abs(offset) < spacing * outerEdge else { continue }
                if offset > 0 { outside.late += 1 } else { outside.early += 1 }
            }
        }
        let many = max(2, counted / 20)
        return inside.late >= 2 && outside.late >= many || inside.early >= 2 && outside.early >= many
    }

    private static let innerEdge = 0.28
    private static let outerEdge = 0.42

    /// How far into the beat the player puts the eighths between the beats: from one of their own beats to the next, the
    /// median over the take. So neither lying behind the click nor drifting changes it. Nil with too few beats that
    /// have an eighth between them.
    ///
    /// Which note is an "and" depends on the swing, so it is found in rounds, from several beginnings; the one that
    /// leaves the fewest notes without a place wins, then the steadiest.
    static func swing(of notes: [NoteDetector.Note], on points: GridPoints) -> Double? {
        var best: (share: Double, counted: Int, spread: Double)?
        for beginning in [0.50, 0.58, 0.66, 0.74] {
            var points = points
            points.swing = beginning
            var found: (share: Double, counted: Int, spread: Double)?
            for _ in 0..<3 {
                let counted = match(notes, to: points).filter(\.isCounted)
                let times = Dictionary(counted.map { ($0.gridPoint ?? 0, $0.time) }, uniquingKeysWith: { first, _ in first })
                let shares = times.compactMap { point, time -> Double? in
                    guard point % 2 == 1, let from = times[point - 1], let to = times[point + 1], to > from else { return nil }
                    return (time - from) / (to - from)
                }.sorted()
                guard shares.count >= minimumSwungBeats, let numbers = Numbers(counted.compactMap(\.offset)) else {
                    found = nil
                    break
                }
                let middle = shares.count / 2
                let median = shares.count % 2 == 1 ? shares[middle] : (shares[middle - 1] + shares[middle]) / 2
                points.swing = min(max(median, swingRange.lowerBound), swingRange.upperBound)
                found = (points.swing, counted.count, numbers.spread)
            }
            guard let found else { continue }
            if let known = best, (known.counted, -known.spread) >= (found.counted, -found.spread) { continue }
            best = found
        }
        return best?.share
    }

    /// The swing looked for: from a little ahead of straight to a dotted eighth and beyond.
    static let swingRange = 0.45...0.80
    /// The fewest beats with an eighth between them a swing rests on.
    static let minimumSwungBeats = 6

    /// Beats and ands apart on swing eighths, and on the mixed grid what lies between the beats by its kind; after a click
    /// on 2 and 4 the beats with click apart from those without.
    static func parts(of onsets: [Onset], on points: GridPoints, backbeatOnly: Bool) -> [Part] {
        let backbeatOnly = backbeatOnly && MetronomeSettings.hasBackbeat(beatsPerBar: points.grid.beatsPerBar)
        let isSwing = points.resolution == .swing, isMixed = points.resolution == .mixed
        guard backbeatOnly || isSwing || isMixed else { return [] }
        var offsets: [(kind: Part.Kind, values: [Double])] = backbeatOnly ? [(.beatsWithClick, []), (.beatsWithoutClick, [])]
            : [(.beats, [])]
        if isSwing { offsets.append((.ands, [])) }
        if isMixed { offsets += [.eighths, .sixteenths, .swungEighths, .triplets].map { ($0, []) } }
        for onset in onsets where onset.isCounted {
            guard let point = onset.gridPoint, let offset = onset.offset else { continue }
            let kind: Part.Kind
            if point % points.pointsPerBeat != 0 {
                kind = isMixed ? points.kind(of: point) : .ands
            } else if backbeatOnly {
                kind = points.hasClick(point, backbeatOnly: true) ? .beatsWithClick : .beatsWithoutClick
            } else {
                kind = .beats
            }
            guard let index = offsets.firstIndex(where: { $0.kind == kind }) else { continue }
            offsets[index].values.append(offset)
        }
        return offsets.compactMap { kind, values in
            guard values.count >= minimumInPart, let numbers = Numbers(values) else { return nil }
            return Part(kind: kind, counted: values.count, placement: numbers.placement, spread: numbers.spread)
        }
    }

    /// The fewest counted onsets a part shows numbers for: half of what the whole review needs.
    static let minimumInPart = minimumCounted / 2

    /// The mean of some offsets and their standard deviation around it. Nil without any.
    struct Numbers {
        var placement: Double
        var spread: Double

        init?(_ offsets: [Double]) {
            guard !offsets.isEmpty else { return nil }
            let count = Double(offsets.count)
            let mean = offsets.reduce(0, +) / count
            placement = mean
            spread = (offsets.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / count).squareRoot()
        }
    }
}

/// The grid points of a take's bars on one grid, numbered from the first beat of its bars, 0 on: those that lie in
/// the file, and for bars recorded again only those of the bars recorded, not of what rings out after them. On the
/// mixed grid every beat has four numbers, and its feel says which of them are grid points and where they lie.
struct GridPoints: Equatable {
    let grid: BeatGrid
    let resolution: TimingReview.Resolution
    let pointsPerBeat: Int
    /// The time from one grid point to the next, on swing eighths in the mean, on the mixed grid between sixteenths.
    let spacing: Double
    /// How far into the beat the eighths between the beats lie. Only swing eighths and the swung beats of the mixed grid
    /// move them from the middle.
    var swing = 0.5
    /// How each beat is divided on the mixed grid.
    private(set) var feels = TimingReview.BeatFeels()
    /// Where the middle of the catch windows lies from the grid points: on the mixed grid where the player's own beats lie,
    /// otherwise on them. Offsets count from the click all the same.
    private(set) var lead = 0.0
    /// The numbers of the take's grid points; empty when none lies in the file.
    let range: Range<Int>

    init(grid: BeatGrid, resolution: TimingReview.Resolution, duration: Double = .infinity, lastBar: Int? = nil) {
        self.grid = grid
        self.resolution = resolution
        pointsPerBeat = resolution.pointsPerBeat
        spacing = grid.secondsPerBeat / Double(resolution.pointsPerBeat)
        let inFile = duration.isFinite ? Int(((duration - grid.offset) / spacing).rounded(.down)) + 1 : Int.max
        let inBars = lastBar.map { ($0 - grid.firstBar + 1) * grid.beatsPerBar * resolution.pointsPerBeat } ?? Int.max
        range = 0..<max(min(inFile, inBars), 0)
    }

    var pointsPerBar: Int { grid.beatsPerBar * pointsPerBeat }

    /// Takes over what was found out about the beats of the mixed grid.
    mutating func use(_ mixture: TimingReview.Mixture) {
        use(mixture.feels, swing: mixture.swing)
        lead = mixture.lead
    }

    mutating func use(_ feels: TimingReview.BeatFeels, swing: Double?) {
        self.feels = feels
        if let swing { self.swing = swing }
    }

    /// The beat of a number, and its place among the numbers of that beat.
    private func split(_ point: Int) -> (beat: Int, step: Int) {
        let beat = Int((Double(point) / Double(pointsPerBeat)).rounded(.down))
        return (beat, point - beat * pointsPerBeat)
    }

    /// Whether a number is a grid point. Only on the mixed grid some are not.
    func has(_ point: Int) -> Bool {
        guard resolution == .mixed else { return true }
        let (beat, step) = split(point)
        return feels[beat].places(swing: swing)[step] != nil
    }

    /// What kind of note belongs to a grid point between the beats of the mixed grid.
    func kind(of point: Int) -> TimingReview.Part.Kind {
        let (beat, step) = split(point)
        switch feels[beat] {
        case .swung: return .swungEighths
        case .triplet: return .triplets
        case .straight, .unclear: return step == 2 ? .eighths : .sixteenths
        }
    }

    /// The time between the two closest grid points, on the mixed grid a sixteenth in every beat.
    var shortestSpacing: Double {
        resolution == .swing ? grid.secondsPerBeat * min(swing, 1 - swing) : spacing
    }

    func time(of point: Int) -> Double {
        let time = grid.offset + Double(point) * spacing
        if resolution == .mixed {
            let (beat, step) = split(point)
            guard let place = feels[beat].places(swing: swing)[step] else { return time }
            return grid.offset + (Double(beat) + place) * grid.secondsPerBeat
        }
        guard resolution == .swing, point % 2 != 0 else { return time }
        return time + (swing - 0.5) * grid.secondsPerBeat
    }

    /// Whether the click sounds on a grid point: on beats, and with a click on 2 and 4 only on every second of a bar.
    func hasClick(_ point: Int, backbeatOnly: Bool) -> Bool {
        guard point % pointsPerBeat == 0 else { return false }
        return !backbeatOnly || !MetronomeSettings.hasBackbeat(beatsPerBar: grid.beatsPerBar)
            || point / pointsPerBeat % grid.beatsPerBar % 2 == 1
    }

    /// Whether a moment lies in the take's bars, each from half a sixteenth before it on.
    func covers(_ time: Double) -> Bool {
        let before = grid.secondsPerBeat / 8
        return time >= grid.offset - before && time < grid.offset + Double(range.upperBound) * spacing - before
    }

    /// The grid point nearest to a moment of the file, whether the take has it or not.
    func nearest(to time: Double) -> Int {
        if resolution == .mixed {
            let time = time - lead
            let beat = Int(((time - grid.offset) / grid.secondsPerBeat).rounded(.down)) * pointsPerBeat
            return (beat...beat + pointsPerBeat).filter(has).min { abs(time - self.time(of: $0)) < abs(time - self.time(of: $1)) } ?? beat
        }
        let even = Int(((time - grid.offset) / spacing).rounded())
        guard resolution == .swing else { return even }
        return (even - 1...even + 1).min { abs(time - self.time(of: $0)) < abs(time - self.time(of: $1)) } ?? even
    }

    /// Where a moment lies among the grid points: 2.5 is halfway from the third to the fourth. It runs evenly from each
    /// grid point to the next, and numbers that are no grid point on the mixed grid are passed on the way.
    func place(at time: Double) -> Double {
        let first = Int(((time - grid.offset) / grid.secondsPerBeat).rounded(.down)) * pointsPerBeat
        let points = (first...first + pointsPerBeat).filter { $0 % pointsPerBeat == 0 || has($0) }
        let after = points.dropFirst().first { self.time(of: $0) > time } ?? first + pointsPerBeat
        let before = points.last { $0 < after } ?? first
        let start = self.time(of: before)
        return Double(before) + (time - start) / (self.time(of: after) - start) * Double(after - before)
    }

    /// The first grid point of a bar.
    func first(ofBar bar: Int) -> Int {
        (bar - grid.firstBar) * pointsPerBar
    }
}

/// Why a take has no timing review. The first that applies is the one shown, in the order of the cases.
public enum NoReviewReason: Hashable, Sendable {
    /// Recorded without the click, so the take has no bars to review against.
    case noBars
    /// Recorded before takes kept a timing stamp; whether the click stayed on cannot be known. Checked before the
    /// click, since only the stamp knows whether it stayed on.
    case recordedBeforeTheStamp
    /// The click was switched off at some moment, or started only during the take.
    case clickNotOnThroughout
    /// The amp's part of the click latency was set by hand or is not known, so the bars may lie off.
    case ampPartNotMeasured
    /// The click went to a Bluetooth output, whose delay is not steady enough to judge against.
    case clickOnBluetooth
    /// The click went to an AirPlay output, whose delay is not steady enough either.
    case clickOnAirPlay
    /// The review accuracy the measurement allows is worse than ±2 ms.
    case accuracyNotGoodEnough
    /// On swing eighths: too few beats with an eighth between them to tell how far the player swings.
    case tooFewSwungBeats
    /// On the mixed grid: too fast or too uneven to tell shuffle, triplets and sixteenths apart.
    case feelsTooClose
    /// Fewer clear notes on the grid points than a placement and a spread can rest on.
    case tooFewOnsets
    /// Too many notes hardly stand out from the sound before them to tell where they are.
    case notesRunTogether
    /// The notes reach beyond the catch windows, so those that count are only a part of them.
    case notesOffTheGrid

    /// The one line the window shows instead of a review.
    public var text: String {
        switch self {
        case .noBars: return tr("No timing review: recorded without the click.")
        case .recordedBeforeTheStamp: return tr("No timing review: recorded before the measurement.")
        case .clickNotOnThroughout: return tr("No timing review: the click was not on for the whole take.")
        case .ampPartNotMeasured: return tr("No timing review: click latency not measured.")
        case .clickOnBluetooth: return tr("No timing review: the click went to a Bluetooth output.")
        case .clickOnAirPlay: return tr("No timing review: the click went to an AirPlay output.")
        case .accuracyNotGoodEnough:
            return tr("No timing review: accuracy not good enough. Measure the click latency again.")
        case .tooFewOnsets: return tr("No timing review: too few clear notes.")
        case .notesRunTogether:
            return tr("No timing review: the notes run into each other. Play slower or with a cleaner sound.")
        case .notesOffTheGrid:
            return tr("No timing review: the notes lie too far from the grid. Choose another grid.")
        case .tooFewSwungBeats: return tr("No timing review: too few beats with an eighth between them to measure the swing.")
        case .feelsTooClose:
            return tr("No timing review: too fast or too uneven to tell shuffle from sixteenths. Choose the grid you play.")
        }
    }
}

/// Finds the first attack of each note in a recorded signal.
///
/// The signal is followed in steps of a millisecond: an attack is a step at least twice as loud as the loudest of the
/// 25 ms before it, and clearly above the take's floor. The attack is first placed where it reaches 30 % of its peak
/// in its first milliseconds, then followed back to the first sample that stands out from what sounded before, so
/// its time is where the note begins and not where it has grown loud: half a sample before that first sample, since
/// the note began between it and the last quiet one.
///
/// An attack is clear when it is not far quieter than the take's typical attack and rises fast: a picked note
/// reaches a quarter of its level within a few samples, a legato note or a swell takes many milliseconds.
///
/// A take is read twice, block by block: first for the loudness of every channel in steps, then the loudest channel
/// only around each attack. So a long take is never held whole, only its steps (4 bytes per millisecond and channel).
enum OnsetDetector {
    struct Attack: Equatable {
        /// Where the note begins, in seconds in the file.
        var time: Double
        /// The loudest sample in the attack's first 20 ms.
        var level: Float
        /// Seconds from the beginning until the attack reaches a quarter of its level.
        var rise: Double
        var isClear = true
    }

    private static let levelSeconds = 0.020
    private static let riseShare: Float = 0.25
    /// The slowest rise of a clear attack.
    private static let slowestRise = 0.002
    /// Quieter than this share of the take's median attack (18 dB below it), an attack is unsure.
    private static let quietShare: Float = 0.125

    private static let stepSeconds = 0.001
    private static let lookBackSteps = 25
    private static let rise: Float = 2
    private static let holdSteps = 15
    /// How far past the step that set it off the attack's peak is looked for: short, so the later strings of a
    /// strum, a few milliseconds behind, do not raise it.
    private static let peakSeconds = 0.001
    private static let peakShare: Float = 0.3
    /// The blocks samples held in memory are handed over in, as a file is read.
    private static let blockFrames = 65_536

    /// The attacks in samples held in memory.
    static func attacks(in samples: [Float], sampleRate: Double) -> [Attack] {
        attacks(sampleRate: sampleRate) { body in
            samples.withUnsafeBufferPointer { buffer in
                var start = 0
                while start < buffer.count {
                    let end = min(start + blockFrames, buffer.count)
                    body([UnsafeBufferPointer(rebasing: buffer[start..<end])])
                    start = end
                }
            }
            return true
        }?.attacks ?? []
    }

    /// The attacks in a take that `read` hands over block by block from the start, one buffer per channel, twice.
    /// Nil when reading stopped before the end.
    static func attacks(sampleRate: Double, read: (([UnsafeBufferPointer<Float>]) -> Void) throws -> Bool) rethrows
        -> (attacks: [Attack], frames: Int)? {
        let step = max(Int((sampleRate * stepSeconds).rounded()), 1)
        var steps = Steps(step: step)
        guard try read({ steps.add($0) }) else { return nil }
        let channel = steps.loudestChannel
        let envelope = channel.map { steps.channels[$0] } ?? []
        let loudest = envelope.max() ?? 0
        let floor = max(loudest * 0.02, 0.001)
        let triggers = Self.triggers(in: envelope, step: step, floor: floor)
        guard let channel, !triggers.isEmpty else { return ([], steps.frames) }

        var refiner = Refiner(triggers: triggers, frames: steps.frames, sampleRate: sampleRate, step: step, floor: floor)
        guard try read({ refiner.add($0[channel]) }) else { return nil }
        return (classified(refiner.attacks), steps.frames)
    }

    /// Marks the attacks too quiet against the take's typical one, or rising too slowly, as not clear.
    private static func classified(_ attacks: [Attack]) -> [Attack] {
        let levels = attacks.map(\.level).sorted()
        guard !levels.isEmpty else { return [] }
        let typical = levels[levels.count / 2]
        return attacks.map { attack in
            var attack = attack
            attack.isClear = attack.level >= typical * quietShare && attack.rise <= slowestRise
            return attack
        }
    }

    /// The loudest sample of every channel in each whole step.
    private struct Steps {
        let step: Int
        var channels: [[Float]] = []
        private var partial: [Float] = []
        private var inStep = 0
        private(set) var frames = 0

        init(step: Int) {
            self.step = step
        }

        /// The channel with the loudest sample, nil without any.
        var loudestChannel: Int? {
            let peaks = channels.indices.map { max(channels[$0].max() ?? 0, partial[$0]) }
            return peaks.indices.max { peaks[$0] < peaks[$1] }
        }

        mutating func add(_ block: [UnsafeBufferPointer<Float>]) {
            if channels.isEmpty {
                channels = Array(repeating: [], count: block.count)
                partial = Array(repeating: 0, count: block.count)
            }
            guard block.count == channels.count, let length = block.first?.count, length > 0,
                  block.allSatisfy({ $0.count == length && $0.baseAddress != nil }) else { return }
            var filled = inStep
            for channel in channels.indices {
                guard let samples = block[channel].baseAddress else { continue }
                // Taken out while it grows, so it is not copied.
                var steps = channels[channel]
                channels[channel] = []
                var peak = partial[channel]
                filled = inStep
                // A plain loop over a pointer: a range would look up generic metadata on every sample in a debug
                // build, and this runs once per sample of the take.
                var frame = 0
                while frame < length {
                    let value = abs(samples[frame])
                    if value > peak { peak = value }
                    filled += 1
                    if filled == step {
                        steps.append(peak)
                        peak = 0
                        filled = 0
                    }
                    frame += 1
                }
                channels[channel] = steps
                partial[channel] = peak
            }
            inStep = filled
            frames += length
        }
    }

    /// A step that sets off an attack: where its search starts, and the loudest of the steps before it.
    private struct Trigger {
        var start: Int
        var background: Float
    }

    private static func triggers(in envelope: [Float], step: Int, floor: Float) -> [Trigger] {
        guard envelope.count > lookBackSteps else { return [] }
        var triggers: [Trigger] = []
        var index = 1
        while index < envelope.count {
            // The step just before belongs to the attack when it starts late in it, so it is not the background.
            let background = envelope[max(index - 1 - lookBackSteps, 0)..<(index - 1)].max() ?? 0
            guard envelope[index] >= floor, envelope[index] >= rise * max(background, floor / rise) else {
                index += 1
                continue
            }
            triggers.append(Trigger(start: (index - 1) * step, background: background))
            index += holdSteps
        }
        return triggers
    }

    /// Places each attack in the samples around its trigger, keeping only those of the block read and the next
    /// trigger's.
    private struct Refiner {
        let triggers: [Trigger]
        let frames: Int
        let sampleRate: Double
        let step: Int
        let floor: Float
        private(set) var attacks: [Attack] = []
        private var next = 0
        private var buffer: [Float] = []
        private var bufferStart = 0

        init(triggers: [Trigger], frames: Int, sampleRate: Double, step: Int, floor: Float) {
            self.triggers = triggers
            self.frames = frames
            self.sampleRate = sampleRate
            self.step = step
            self.floor = floor
        }

        private var peakLength: Int { Int(sampleRate * peakSeconds) }
        private var levelLength: Int { Int(sampleRate * levelSeconds) }

        mutating func add(_ block: UnsafeBufferPointer<Float>) {
            buffer.append(contentsOf: block)
            let position = bufferStart + buffer.count
            while next < triggers.count {
                let trigger = triggers[next]
                let end = min(trigger.start + 2 * step + peakLength + levelLength, frames)
                guard end <= position else { break }
                if let attack = buffer.withUnsafeBufferPointer({ place(trigger, in: $0) }) { attacks.append(attack) }
                next += 1
            }
            let keep = next < triggers.count ? triggers[next].start : position
            let dropped = min(max(keep - bufferStart, 0), buffer.count)
            buffer.removeFirst(dropped)
            bufferStart += dropped
        }

        private func place(_ trigger: Trigger, in samples: UnsafeBufferPointer<Float>) -> Attack? {
            let base = bufferStart
            let start = trigger.start - base
            let end = min(trigger.start + 2 * step + peakLength, frames) - base
            guard start >= 0, end <= samples.count, start < end else { return nil }
            var peak: Float = 0
            for index in start..<end { peak = max(peak, abs(samples[index])) }
            let threshold = max(peak * peakShare, trigger.background * 1.5)
            guard var first = (start..<end).first(where: { abs(samples[$0]) >= threshold }) else { return nil }
            let before = max(trigger.background, floor * 0.05)
            while first > start, abs(samples[first - 1]) > before { first -= 1 }
            let levelEnd = min(first + levelLength, samples.count)
            var level: Float = 0
            for index in first..<levelEnd { level = max(level, abs(samples[index])) }
            let risen = (first..<levelEnd).first { abs(samples[$0]) >= level * riseShare } ?? first
            // The note began somewhere between the last quiet sample and the first that stands out.
            return Attack(time: (Double(first + base) - 0.5) / sampleRate, level: level,
                          rise: Double(risen - first) / sampleRate)
        }
    }
}
