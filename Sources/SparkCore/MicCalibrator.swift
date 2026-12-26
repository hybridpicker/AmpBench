#if os(macOS)
import AmpText
import CoreAudio
import Foundation
import os

public enum MicCalibratorError: LocalizedError, Equatable {
    case clickDidNotStart
    case clickNotHeard(heard: Int, played: Int)
    /// Nothing but zeros came from the microphone.
    case microphoneIsSilent
    case clicksUnsteady(spreadMilliseconds: Double)
    case soundLost
    /// Strummed on and on without the two signals agreeing.
    case strumsDoNotAgree
    case tookTooLong

    public var errorDescription: String? {
        switch self {
        case .clickDidNotStart: return tr("The click did not start.")
        case .clickNotHeard(let heard, let played):
            return tr("The microphone heard %d of %d clicks. Are the speakers on and loud enough? Headphones cannot be calibrated this way.", heard, played)
        case .microphoneIsSilent:
            return tr("The microphone delivers no sound at all. Check its input level and the permission in System Settings.")
        case .clicksUnsteady(let spread):
            return tr("The clicks arrived unevenly in the microphone (spread %.1f ms). Keep still and calibrate again.", spread)
        case .soundLost: return tr("Sound was lost while listening. Calibrate again.")
        case .strumsDoNotAgree:
            return tr("The microphone does not hear the strums steadily enough. Hold the guitar close to the Mac, turn the amp down and strum the muted strings hard.")
        case .tookTooLong: return tr("No more strums came, so the calibration stopped.")
        }
    }
}

/// Listens to an input without ever writing it: the latest seconds stay in memory and go when it closes.
@MainActor
final class ListeningInput {
    private let engine: CaptureEngine
    private let tap = AudioTap(capacityFrames: 1 << 18)
    private let keepSeconds: Double
    private var samples: [Float] = []
    /// The input frame of `samples[0]`.
    private var firstFrame = 0
    /// Input frames and the moments they arrived at, in seconds of the clock all devices share.
    private var marks: [(frame: Double, time: Double)] = []
    private var buffer = [Float](repeating: 0, count: 1 << 18)
    private(set) var isSilent = true

    private static let ticksPerSecond = AudioGetHostClockFrequency()

    init(_ device: InputDevice, policy: InputPolicy, raiseRate: Bool, keepSeconds: Double) throws {
        engine = CaptureEngine(inputPolicy: policy.listening)
        self.keepSeconds = keepSeconds
        // Attached before opening, so the first sample is the clock's frame 0.
        engine.attach(tap)
        try engine.open(device: device, raiseRate: raiseRate)
    }

    var rate: Double { engine.sampleRate }
    var clock: InputClock? { engine.clock }
    var isOpen: Bool { engine.isOpen }

    /// Takes over what arrived since the last time. Has to come at least every second.
    func poll() throws {
        guard engine.isOpen else { throw CancellationError() }
        let count = buffer.withUnsafeMutableBufferPointer { tap.read(into: $0) }
        guard tap.overruns == 0 else { throw MicCalibratorError.soundLost }
        samples.append(contentsOf: buffer[0..<count])
        if isSilent { isSilent = !buffer[0..<count].contains { $0 != 0 } }
        let frame = Double(engine.framesReceived)
        if let host = engine.clock?.hostTime(ofFrame: frame) { marks.append((frame, host / Self.ticksPerSecond)) }
        let surplus = samples.count - Int(keepSeconds * rate)
        // In larger steps, so not every poll moves the whole memory.
        guard surplus > Int(rate) else { return }
        samples.removeFirst(surplus)
        firstFrame += surplus
        marks.removeAll { $0.frame < Double(firstFrame) }
    }

    /// What is kept, each sample with its moment.
    var sound: MicCalibration.TimedSound {
        MicCalibration.TimedSound(samples: samples, rate: rate,
                                  marks: marks.map { ($0.frame - Double(firstFrame), $0.time) })
    }

    /// The samples kept from an input frame on, and the frame the first one is.
    func samples(from frame: Double) -> (samples: ArraySlice<Float>, first: Int) {
        let start = min(max(Int(frame) - firstFrame, 0), samples.count)
        return (samples[start...], firstFrame + start)
    }

    func close() {
        engine.close()
        samples = []
        marks = []
    }
}

/// Runs the two measurements of a click calibration. The microphone is open only meanwhile, nothing of it reaches a
/// file, and `stop` ends everything at once, so a recording can start in the same moment.
@MainActor
public final class MicCalibrator {
    public struct StrumProgress: Equatable, Sendable {
        /// Strums the amp and the mic both heard and that agree with each other.
        public var agreeing = 0
        /// Strums in the amp's signal.
        public var heard = 0
        /// Twice the standard error so far, nil below the fewest strums.
        public var uncertainty: Double?
        /// Nothing at all comes from the amp.
        public var ampIsSilent = false

        public init(agreeing: Int = 0, heard: Int = 0, uncertainty: Double? = nil, ampIsSilent: Bool = false) {
            self.agreeing = agreeing
            self.heard = heard
            self.uncertainty = uncertainty
            self.ampIsSilent = ampIsSilent
        }
    }

    private var inputs: [ListeningInput] = []
    private var click: ClickEngine?
    private var isStopped = false

    public init() {}

    /// Ends a running measurement at once and closes the microphone.
    public func stop() {
        isStopped = true
        close()
    }

    private func close() {
        click?.stop()
        click = nil
        for input in inputs { input.close() }
        inputs = []
    }

    /// Lets time pass, taking over what the inputs deliver.
    private func listen(_ seconds: Double) async throws {
        let end = ProcessInfo.processInfo.systemUptime + seconds
        repeat {
            try await Task.sleep(nanoseconds: 40_000_000)
            guard !isStopped else { throw CancellationError() }
            for input in inputs { try input.poll() }
        } while ProcessInfo.processInfo.systemUptime < end
    }

    /// The Mac's own microphone, the only one a calibration listens to.
    public static func microphone(among devices: [InputDevice] = AudioDevices.inputDevices(),
                                  policy: InputPolicy = .calibrationMicrophone) -> InputDevice? {
        devices.first(where: policy.allows)
    }

    // MARK: Clicks

    static let clicks = 8

    /// Plays eight clicks and measures how late they arrive in the microphone. They have the tempo and the bars played to
    /// afterwards, so they lead into it: six seconds at 120 BPM. Clicks that were not heard get a second try, louder.
    public func measureClicks(mic device: InputDevice, output: OutputDevice, volume: Float = 0.6,
                              tempo: Double = 120, beatsPerBar: Int = 4,
                              policy: InputPolicy = .calibrationMicrophone) async throws -> MicCalibration.Clicks {
        var settings = MetronomeSettings(bpm: tempo, beatsPerBar: beatsPerBar, volume: volume)
        do {
            return try await listenToClicks(mic: device, output: output, settings: settings, policy: policy)
        } catch MicCalibratorError.clickNotHeard {
            settings.volume = max(volume, Self.louder)
            return try await listenToClicks(mic: device, output: output, settings: settings, policy: policy)
        }
    }

    static let louder: Float = 0.85

    private func listenToClicks(mic device: InputDevice, output: OutputDevice, settings: MetronomeSettings,
                                policy: InputPolicy) async throws -> MicCalibration.Clicks {
        try LatencyProbe.checkOutput(output.clickKind)
        defer { close() }
        guard !isStopped else { throw CancellationError() }
        let duration = Double(Self.clicks) * 60 / settings.bpm
        let mic = try ListeningInput(device, policy: policy, raiseRate: false, keepSeconds: duration + 5)
        inputs = [mic]
        // What sounds before the first click is the room.
        try await listen(0.6)
        guard let clock = mic.clock else { throw CaptureError.notOpen }
        let engine = ClickEngine()
        click = engine
        try engine.start(device: output.id, settings: settings, clock: clock)
        guard let anchor = await engine.waitForAnchor() else {
            throw isStopped ? CancellationError() : MicCalibratorError.clickDidNotStart
        }
        engine.muteAfter(beats: Self.clicks)
        try await listen(duration + 0.2)
        return try Self.clicks(in: mic, anchor: anchor, tempo: settings.bpm)
    }

    private static func clicks(in mic: ListeningInput, anchor: Double, tempo: Double) throws -> MicCalibration.Clicks {
        let interval = ClickTiming.beatInterval(bpm: tempo, inputRate: mic.rate)
        let heard = mic.samples(from: anchor - 0.4 * mic.rate)
        let expected = (0..<clicks).map { anchor + Double($0) * interval - Double(heard.first) }
        guard !mic.isSilent else { throw MicCalibratorError.microphoneIsSilent }
        return try find(in: Array(heard.samples), rate: mic.rate, expected: expected)
    }

    private nonisolated static let log = Logger(subsystem: "local.ampbench", category: "calibration")
    /// Below the click's 1175 Hz. A room's hum, steps and most of a voice lie under it: in the owner's room the clicks
    /// stood 5 times above the room, and 50 times without what is below.
    nonisolated static let roomEnds = 900.0

    /// The clicks in what the microphone heard. A room too loud for them is listened to again without its low sounds.
    nonisolated static func find(in samples: [Float], rate: Double, expected: [Double],
                                 date: Date = Date()) throws -> MicCalibration.Clicks {
        do {
            return try evaluate(LatencyProbe.analyze(samples: samples, sampleRate: rate, expected: expected), rate: rate, date: date)
        } catch {
            // The filter's own beginning is not the room.
            let skipped = min(Int(0.05 * rate), samples.count)
            let clear = Array(MicCalibration.highPassed(samples, at: roomEnds, rate: rate)[skipped...])
            let expected = expected.map { $0 - Double(skipped) }
            // Levels only, so a failure can be explained without anyone's sound.
            log.notice("Clicks not clear: \(levels(Array(samples[skipped...]), expected, rate), privacy: .public); above 900 Hz \(levels(clear, expected, rate), privacy: .public)")
            return try evaluate(LatencyProbe.analyze(samples: clear, sampleRate: rate, expected: expected,
                                                     noise: steadyNoise(clear, before: expected.first ?? 0, rate: rate)),
                                rate: rate, date: date)
        }
    }

    /// How loud the room usually is before the first click: the middle one of the peaks of 10 ms each, so a single knock
    /// does not count. The clicks still have to agree with each other.
    private nonisolated static func steadyNoise(_ samples: [Float], before first: Double, rate: Double) -> Float {
        let step = max(Int(0.01 * rate), 1), end = min(max(Int(first) - step, 0), samples.count)
        let peaks = stride(from: 0, to: end - step + 1, by: step).map { start in
            samples[start..<start + step].reduce(Float(0)) { max($0, abs($1)) }
        }.sorted()
        return peaks.isEmpty ? 0 : peaks[peaks.count / 2]
    }

    /// The loudest sample before the first click and during each.
    private nonisolated static func levels(_ samples: [Float], _ expected: [Double], _ rate: Double) -> String {
        func peak(_ from: Double, _ to: Double) -> String {
            let first = min(max(Int(from), 0), samples.count), end = min(max(Int(to), first), samples.count)
            return String(format: "%.4f", samples[first..<end].reduce(Float(0)) { max($0, abs($1)) })
        }
        return "room \(peak(0, expected.first ?? 0)), clicks " + expected.map { peak($0, $0 + 0.1 * rate) }.joined(separator: " ")
    }

    /// The clicks' lag by the rules of the measurement with the cable, with words for the microphone.
    nonisolated static func evaluate(_ analysis: LatencyProbe.Analysis, rate: Double, date: Date = Date()) throws -> MicCalibration.Clicks {
        do {
            let result = try LatencyProbe.evaluate(analysis, sampleRate: rate, reported: 0)
            return MicCalibration.Clicks(lag: result.measured, spread: result.spread, date: date)
        } catch LatencyProbeError.unstable(let spread) {
            throw MicCalibratorError.clicksUnsteady(spreadMilliseconds: spread)
        } catch LatencyProbeError.noSignal {
            throw MicCalibratorError.clickNotHeard(heard: analysis.lags.count, played: analysis.played)
        }
    }

    // MARK: Strums

    /// Listens to muted strums in the amp and the microphone until their distance is known well enough. The amp is
    /// opened as for a recording, so its delay is the same.
    public func measureStrums(amp ampDevice: InputDevice, mic micDevice: InputDevice, ampPolicy: InputPolicy,
                              micPolicy: InputPolicy = .calibrationMicrophone,
                              stringsToMic: Double = MicCalibration.Strums.closeToMic, timeout: Double = 180,
                              progress: (StrumProgress) -> Void) async throws -> MicCalibration.Strums {
        defer { close() }
        guard !isStopped else { throw CancellationError() }
        let amp = try ListeningInput(ampDevice, policy: ampPolicy, raiseRate: true, keepSeconds: 3)
        inputs = [amp]
        let mic = try ListeningInput(micDevice, policy: micPolicy, raiseRate: false, keepSeconds: 3)
        inputs = [amp, mic]
        // The switch of the amp's rate and the opening make sounds of their own.
        try await listen(0.7)
        let begun = ProcessInfo.processInfo.systemUptime
        var last = amp.sound.time(ofSample: Double(amp.sound.samples.count)) ?? 0
        last -= MicCalibration.strumDistance
        var strongest: Float = 0
        var strums: [MicCalibration.Strum] = []
        while true {
            try await listen(0.3)
            let new = MicCalibration.strums(amp: amp.sound, mic: mic.sound, after: last, strongest: &strongest)
            strums += new
            last = new.last?.time ?? last
            let differences = strums.compactMap(\.difference)
            let elapsed = ProcessInfo.processInfo.systemUptime - begun
            let good = MicCalibration.agreeing(differences)
            progress(StrumProgress(agreeing: good.count, heard: strums.count,
                                   uncertainty: MicCalibration.uncertainty(ofMeanOf: good),
                                   ampIsSilent: elapsed > 3 && amp.isSilent))
            if let result = MicCalibration.Strums(differences: differences, stringsToMic: stringsToMic, date: Date()) {
                return result
            }
            if strums.count >= MicCalibration.Strums.most { throw MicCalibratorError.strumsDoNotAgree }
            if elapsed > timeout { throw MicCalibratorError.tookTooLong }
        }
    }
}
#endif
