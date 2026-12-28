import Foundation

/// Live timing: where the notes lie against the click while they are played.
///
/// It hears the same as a timing review and by the same rules, only a few seconds at a time: the notes come from
/// `NoteDetector`, their grid points from `TimingReview.match`. A note shows as soon as the detector has heard all it
/// needs of it, about 0.15 s after it was played. What it heard stays in memory, so the end of a run gets the review a
/// take of the same notes would get (`review`). It knows nothing of devices or the window.
public struct LiveTiming {
    /// A counted note.
    public struct Note: Equatable, Sendable, Identifiable {
        /// When it was played, in seconds from the beginning of the run.
        public var time: Double
        /// From its grid point, positive later.
        public var offset: Double

        public var id: Double { time }

        public init(time: Double, offset: Double) {
            self.time = time
            self.offset = offset
        }
    }

    /// Where the player tends to lie: the middle one of several notes, and between which places half of them are. A few
    /// wrong or stray notes move neither, unlike a mean and its standard deviation.
    public struct Tendency: Equatable, Sendable {
        public var offset: Double
        /// A quarter of the notes is earlier than the first, a quarter later than the last.
        public var half: ClosedRange<Double>

        /// How far the player varies around the tendency, to either side: half the width of `half`.
        public var variation: Double { (half.upperBound - half.lowerBound) / 2 }

        /// Nil below `fewest` notes.
        public init?(_ offsets: [Double]) {
            guard offsets.count >= LiveTiming.fewest else { return nil }
            let sorted = offsets.sorted()
            func place(_ share: Double) -> Double {
                let position = share * Double(sorted.count - 1), below = Int(position)
                let above = min(below + 1, sorted.count - 1)
                return sorted[below] + (position - Double(below)) * (sorted[above] - sorted[below])
            }
            offset = place(0.5)
            half = place(0.25)...place(0.75)
        }
    }

    /// What the window shows after each step.
    public struct Reading: Equatable, Sendable {
        /// The latest counted notes, the newest last.
        public var notes: [Note] = []
        /// The tendency after each of the latest notes, over the `averaged` notes up to it, the newest last.
        public var tendencies: [Tendency] = []
        /// The mean offset of the last `averaged` notes, and their standard deviation around it. Nil below `fewest`.
        public var placement: Double?
        public var spread: Double?
        /// How far into the beat the player puts the eighths between the beats, on swing eighths and in the swung beats of the
        /// mixed grid. Nil until it is known.
        public var swing: Double?
        /// Eighths are swung, but it is not known yet how far. So far they do not count.
        public var isFindingSwing = false
        /// On the mixed grid: too fast or too uneven to tell shuffle from sixteenths, so only the beats count.
        public var areFeelsTooClose = false
        /// Many of the last notes lie between the grid points, so the grid is probably not the one played.
        public var isOffTheGrid = false
        /// Seconds since the last note of any kind, or since bar 1 without one. Negative before bar 1.
        public var silence = 0.0

        /// The tendency now.
        public var tendency: Tendency? { tendencies.last }

        public init() {}
    }

    /// The notes the tendency, the placement and the spread rest on: a bar of eighths. With twice as many the needle
    /// followed a player who had moved only after 5 s and more, and still said "ahead" while the notes lay behind.
    public static let averaged = 8
    /// The notes that tell whether the grid is the one played.
    private static let gridNotes = 16
    /// The fewest notes they are given with.
    public static let fewest = 4
    /// The notes a reading hands over at most.
    public static let shown = 32
    /// The notes the swing is found from.
    private static let remembered = 96
    /// The longest stretch kept for the review at the end. Of a longer run the last bars are reviewed.
    public static let keptSeconds = 300.0

    public let sampleRate: Double
    /// Bar 1 and the tempo, in seconds from the beginning of the run.
    public let grid: BeatGrid
    public private(set) var resolution: TimingReview.Resolution
    private let keptSeconds: Double

    private var samples: [Float] = []
    /// The run's frame of `samples[0]`.
    private var firstFrame = 0
    private var follower: NoteDetector.Follower
    private var notes: [NoteDetector.Note] = []

    public init(sampleRate: Double, grid: BeatGrid, resolution: TimingReview.Resolution) {
        self.init(sampleRate: sampleRate, grid: grid, resolution: resolution, keptSeconds: Self.keptSeconds)
    }

    init(sampleRate: Double, grid: BeatGrid, resolution: TimingReview.Resolution, keptSeconds: Double) {
        self.sampleRate = sampleRate
        self.grid = grid
        self.resolution = resolution
        self.keptSeconds = keptSeconds
        follower = NoteDetector.Follower(sampleRate: sampleRate)
    }

    /// Takes in what was heard since the last time.
    public mutating func add(_ new: [Float]) -> Reading {
        samples.append(contentsOf: new)
        notes += new.withUnsafeBufferPointer { follower.add($0) }
        if notes.count > Self.remembered { notes.removeFirst(notes.count - Self.remembered) }
        forget()
        return reading
    }

    /// Another grid for the notes already played, and for those that come.
    public mutating func use(_ resolution: TimingReview.Resolution) -> Reading {
        self.resolution = resolution
        return reading
    }

    private var end: Double { Double(firstFrame + samples.count) / sampleRate }

    /// Drops the beginning once more is kept than the review needs, in larger steps.
    private mutating func forget() {
        guard Double(samples.count) / sampleRate > keptSeconds * 1.2 else { return }
        let surplus = samples.count - Int(keptSeconds * sampleRate)
        samples.removeFirst(surplus)
        firstFrame += surplus
    }

    private var reading: Reading {
        var reading = Reading()
        reading.silence = end - NoteDetector.Follower.settleSeconds - max(notes.last?.start ?? -.infinity, grid.offset)
        let heard = clearNotes
        var points = GridPoints(grid: grid, resolution: resolution)
        if resolution == .swing {
            if let swing = TimingReview.swing(of: heard, on: points) {
                points.swing = swing
                reading.swing = swing
            } else {
                points = GridPoints(grid: grid, resolution: .quarters)
            }
        }
        var isFindingSwing = resolution == .swing && reading.swing == nil
        if resolution == .mixed {
            let mixture = TimingReview.mixture(of: heard, on: grid)
            points.use(mixture)
            reading.swing = mixture.swing
            isFindingSwing = mixture.isFindingSwing
            reading.areFeelsTooClose = mixture.isTooClose
        }
        reading.isFindingSwing = isFindingSwing
        let onsets = TimingReview.match(heard, to: points)
        let counted = onsets.filter(\.isCounted).compactMap { onset in
            onset.offset.map { Note(time: onset.time, offset: $0) }
        }
        reading.notes = Array(counted.suffix(Self.shown))
        let offsets = counted.map(\.offset)
        reading.tendencies = (max(offsets.count - Self.shown, 0)..<offsets.count).compactMap { last in
            Tendency(Array(offsets[max(last + 1 - Self.averaged, 0)...last]))
        }
        let latest = offsets.suffix(Self.averaged)
        if latest.count >= Self.fewest, let numbers = TimingReview.Numbers(Array(latest)) {
            reading.placement = numbers.placement
            reading.spread = numbers.spread
        }
        // While the swing is unknown, the eighths lie between the points by themselves.
        if !isFindingSwing { reading.isOffTheGrid = Self.isOffTheGrid(heard, onsets) }
        return reading
    }

    /// The notes from bar 1 on; a quiet one is unsure against the others played so far, as in a take.
    private var clearNotes: [NoteDetector.Note] {
        NoteDetector.marked(notes.filter { $0.time > grid.offset - grid.secondsPerBeat / 2 })
    }

    /// Whether at least two in five of the last clear notes lie outside every catch window.
    private static func isOffTheGrid(_ notes: [NoteDetector.Note], _ onsets: [TimingReview.Onset]) -> Bool {
        let clear = zip(notes, onsets).filter { $0.0.isClear && $0.0.isLouder && !$0.0.isFaint }.suffix(gridNotes)
        let outside = clear.filter { $0.1.status == .outsideWindows }.count
        return clear.count >= 8 && outside * 5 >= clear.count * 2
    }

    /// The review of what was played, by the rules of a take's.
    public func review(stamp: TimingStamp) -> TimingReview.Outcome {
        // Whole bars that are still there. A run that was never cut keeps its count-in, as a take's file does.
        let cut = Double(firstFrame) / sampleRate
        var grid = grid
        grid.offset -= cut
        if firstFrame > 0, grid.offset < 0 {
            let bars = Int((-grid.offset / grid.secondsPerBar).rounded(.up))
            grid.offset += Double(bars) * grid.secondsPerBar
            grid.firstBar += bars
        }
        return TimingReview.review(samples: samples, sampleRate: sampleRate, grid: grid, stamp: stamp, resolution: resolution)
    }
}
