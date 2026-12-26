import AmpText
import Foundation
import SparkCore

enum LiveTimingError: LocalizedError {
    case noOutput
    case interrupted

    var errorDescription: String? {
        switch self {
        case .noOutput: return tr("No safe output found for the click.")
        case .interrupted: return tr("The connection to the amp or the click's output changed, so live timing stopped. Start it again.")
        }
    }
}

/// Listens and judges away from the main thread, one piece of sound after the other.
private actor LiveTimingWorker {
    private var live: LiveTiming

    init(_ live: LiveTiming) { self.live = live }

    func add(_ samples: [Float], resolution: TimingReview.Resolution) -> LiveTiming.Reading {
        if live.resolution != resolution { _ = live.use(resolution) }
        return live.add(samples)
    }

    func review(stamp: TimingStamp, resolution: TimingReview.Resolution) -> (LiveTiming.Reading, TimingReview.Outcome) {
        (live.use(resolution), live.review(stamp: stamp))
    }
}

/// The area Timing: a click with a count-in, and after every note where it lay.
///
/// It reads the recorder's input as the tuner does, plays the recorder's click on that input's clock and corrects by the
/// same click latency, so its numbers are those of a take's timing review. Nothing is recorded. It listens only between
/// Start and Stop; a recording or a take that plays ends it.
@MainActor
final class LiveTimingModel: ObservableObject {
    enum Phase: Equatable {
        case idle
        /// The input and the click are being opened.
        case starting
        case running
    }

    /// The click and the bars of a run. Another tempo or meter begins a new one.
    private struct Pace: Equatable {
        var bpm: Double
        var beatsPerBar: Int
        var backbeatOnly: Bool

        init(_ settings: MetronomeSettings) {
            bpm = settings.bpm
            beatsPerBar = settings.beatsPerBar
            backbeatOnly = settings.clicksOnBackbeatOnly
        }
    }

    @Published private(set) var phase = Phase.idle
    @Published private(set) var reading = LiveTiming.Reading()
    /// The exact review of the last run, by the rules of a take's. Nil while playing and before the first run.
    @Published private(set) var outcome: TimingReview.Outcome?
    @Published private(set) var isReviewing = false
    /// Why it did not start or stopped by itself.
    @Published private(set) var problem: String?
    @Published private(set) var resolution: TimingReview.Resolution
    /// Beats before bar 1 of the current run.
    @Published private(set) var countInBeats = 4

    weak var app: AppModel?
    private let defaults: UserDefaults
    private var runID = 0
    private var tap: AudioTap?
    private var worker: LiveTimingWorker?
    private var stamp: TimingStamp?
    /// The click of the current or last run.
    private(set) var click: AppModel.PracticeClick?
    private var activity: NSObjectProtocol?
    private static let gridKey = "liveTimingGrid"
    /// How long another tempo has to stand before the run begins again on it.
    private static let settleSeconds = 0.7

    init(defaults: UserDefaults) {
        self.defaults = defaults
        resolution = (defaults.object(forKey: Self.gridKey) as? Int).flatMap(TimingReview.Resolution.init) ?? .quarters
    }

    var isActive: Bool { phase != .idle }

    func choose(_ resolution: TimingReview.Resolution) {
        guard resolution != self.resolution else { return }
        self.resolution = resolution
        defaults.set(resolution.rawValue, forKey: Self.gridKey)
        // The notes of the last run on the new grid; while playing, the next piece of sound brings them.
        if phase == .idle { reviewLastRun() }
    }

    // MARK: Start and stop

    /// What the main key and Space do.
    func toggle() {
        guard let app else { return }
        if isActive { return stop() }
        if app.calibration.isRunning { return app.calibration.cancel() }
        switch app.practiceReadiness {
        case .ready: start()
        case .toCalibrate:
            problem = nil
            app.calibrate { [weak self] in self?.start() }
        case .toSetUp: setUp()
        case .blocked: break
        }
    }

    func setUp() {
        guard let app, app.canCalibrate else { return }
        stop()
        app.calibration.problem = nil
        app.calibration.showSetup = true
    }

    func start() {
        guard let app, app.phase == .idle, !app.isMeasuring, !app.calibration.isRunning else { return }
        end()
        app.prepareForPractice()
        problem = nil
        outcome = nil
        isReviewing = false
        reading = LiveTiming.Reading()
        reading.silence = -1
        phase = .starting
        activity = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .userInitiated, .latencyCritical],
                                                         reason: tr("Live timing"))
        let id = runID
        Task { await run(id) }
    }

    /// Ends the run and reviews what was played.
    func stop() {
        guard isActive else { return }
        let played = phase == .running && !reading.notes.isEmpty
        end()
        if played { reviewLastRun() }
    }

    /// Closes everything at once; a run that is still starting notices by its number.
    private func end() {
        runID += 1
        if isActive { app?.stopPracticeClick() }
        if let tap { app?.stopTuning(with: tap) }
        tap = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        phase = .idle
    }

    private func reviewLastRun() {
        guard let worker, let stamp else { return }
        isReviewing = true
        let id = runID, resolution = resolution
        Task {
            let (reading, result) = await worker.review(stamp: stamp, resolution: resolution)
            guard id == runID, resolution == self.resolution else { return }
            self.reading = reading
            outcome = result
            isReviewing = false
        }
    }

    // MARK: Running

    private func run(_ id: Int) async {
        guard let app else { return }
        // Read from its first sample, so it holds five seconds at 192 kHz too: a run must not end because the Mac was busy.
        let tap = AudioTap(capacityFrames: 1 << 20)
        do {
            try await app.startTuning(with: tap)
            guard id == runID else { return app.stopTuning(with: tap) }
            self.tap = tap
            let pace = Pace(app.metronome)
            let beats = pace.beatsPerBar
            countInBeats = beats
            let click = try await app.startPracticeClick(countInBeats: beats)
            guard id == runID else { return }
            self.click = click
            var first = tap.firstFrame
            while first == nil {
                try await Task.sleep(nanoseconds: 10_000_000)
                guard id == runID else { return }
                first = tap.firstFrame
            }
            let offset = ClickTiming.gridOffset(anchorFrame: click.anchor, beatsBefore: beats, bpm: pace.bpm, inputRate: click.inputRate,
                                                fileFirstFrame: first ?? 0, latency: click.latency)
            let grid = BeatGrid(bpm: pace.bpm, beatsPerBar: pace.beatsPerBar, offset: offset)
            let worker = LiveTimingWorker(LiveTiming(sampleRate: click.inputRate, grid: grid, resolution: resolution))
            self.worker = worker
            stamp = TimingStamp(clickOnThroughout: true, backbeatOnly: pace.backbeatOnly, latency: click.latency)
            phase = .running
            try await listen(id, app: app, tap: tap, click: click, worker: worker, pace: pace)
        } catch {
            guard id == runID else { return }
            stop()
            if !(error is CancellationError) { problem = error.localizedDescription }
        }
    }

    private func listen(_ id: Int, app: AppModel, tap: AudioTap, click: AppModel.PracticeClick, worker: LiveTimingWorker,
                        pace: Pace) async throws {
        let epoch = tap.epoch
        var buffer = [Float](repeating: 0, count: tap.capacity)
        var changedAt: TimeInterval?
        while true {
            try await Task.sleep(nanoseconds: 40_000_000)
            guard id == runID else { return }
            guard app.isTuning(with: tap), tap.epoch == epoch, tap.overruns == 0, app.practiceClickPlays(on: click.output) else {
                throw LiveTimingError.interrupted
            }
            let count = buffer.withUnsafeMutableBufferPointer { tap.read(into: $0) }
            var fresh = await worker.add(Array(buffer[0..<count]), resolution: resolution)
            guard id == runID else { return }
            // Only what the window shows is worth drawing it again.
            fresh.silence = fresh.silence.rounded(.down)
            if fresh != reading { reading = fresh }

            // The bars rest on the tempo, so another one begins anew, once it stands.
            let now = ProcessInfo.processInfo.systemUptime
            if Pace(app.metronome) == pace {
                changedAt = nil
            } else if let since = changedAt {
                if now - since > Self.settleSeconds { return start() }
            } else {
                changedAt = now
            }
        }
    }

    // MARK: Pictures

    func showDemo(_ demo: TimingDemo?) {
        guard phase == .idle || worker == nil else { return }
        reading = demo?.reading ?? LiveTiming.Reading()
        outcome = demo?.outcome
        resolution = demo?.resolution ?? .quarters
        phase = demo?.isRunning == true ? .running : .idle
    }
}

/// Made-up notes for pictures of the area Timing: plucked strings, judged as real ones are.
public struct TimingDemo {
    var reading: LiveTiming.Reading
    var outcome: TimingReview.Outcome?
    var resolution: TimingReview.Resolution
    var isRunning: Bool

    /// Eighths a little behind the click, one of them far off, while playing or after the stop.
    public static func eighths(isRunning: Bool) -> TimingDemo {
        let rate = 44_100.0, grid = BeatGrid(bpm: 100, beatsPerBar: 4, offset: 0.35)
        let wobble = [0.006, -0.011, 0.014, -0.003, 0.009, -0.016, 0.002, 0.019, -0.007, 0.004, -0.013, 0.011]
        var samples = [Float](repeating: 0, count: Int(10.5 * rate))
        for note in 0..<32 {
            let time = grid.offset + Double(note) * 0.3 + 0.012 + (note == 25 ? 0.075 : wobble[note % wobble.count])
            let pluck = TunerTestSignal.karplusStrong(frequency: 196, sampleRate: rate, seconds: 0.3, amplitude: 0.35, ringTime: 0.1,
                                                      seed: UInt64(note % 4 + 1))
            let start = Int((time * rate).rounded())
            for (step, value) in pluck.enumerated() where start + step < samples.count { samples[start + step] += value }
        }
        var live = LiveTiming(sampleRate: rate, grid: grid, resolution: .eighths)
        let reading = live.add(samples)
        let stamp = TimingStamp(clickOnThroughout: true, latency: ClickLatency(
            amp: AmpPart(seconds: 0.02, origin: .calibrated(accuracy: 0.0016, date: Date()))))
        return TimingDemo(reading: reading, outcome: isRunning ? nil : live.review(stamp: stamp), resolution: .eighths,
                          isRunning: isRunning)
    }
}
