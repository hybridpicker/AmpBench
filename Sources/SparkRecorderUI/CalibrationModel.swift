import AmpText
import Foundation
import SparkCore

/// The click calibration through the speakers and the Mac's microphone, as the window shows and runs it.
///
/// It never starts by itself: only a key opens the microphone, and it closes when the measurement ends, fails or is
/// cancelled. A recording that starts meanwhile ends it at once and never waits for it.
@MainActor
final class CalibrationModel: ObservableObject {
    struct Devices: Equatable {
        var amp: InputDevice
        var mic: InputDevice
        var output: OutputDevice
    }

    enum Step: Equatable {
        case clicks
        case strums(MicCalibrator.StrumProgress)
    }

    /// What is being measured now. Nil while nothing is, and then the microphone is closed.
    @Published private(set) var step: Step?
    @Published private(set) var stored: ClickCalibrations
    @Published var showSetup = false
    /// Why the last set-up ended without a result, for its sheet.
    @Published var problem: String?

    /// The microphone the calibration listens to. Tests replace it by a silent test device.
    let micPolicy: InputPolicy
    private let defaults: UserDefaults
    private var running: MicCalibrator?
    private static let key = "clickCalibrations"

    init(defaults: UserDefaults, micPolicy: InputPolicy) {
        self.defaults = defaults
        self.micPolicy = micPolicy
        stored = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(ClickCalibrations.self, from: $0) }
            ?? ClickCalibrations()
    }

    var isRunning: Bool { step != nil }

    /// Ends a running measurement at once; the microphone is closed when this returns.
    func cancel() {
        running?.stop()
        running = nil
        step = nil
    }

    func endSession() { stored.endSession() }

    func devicesChanged(present: Set<String>) {
        var changed = stored
        changed.devicesChanged(present: present)
        if changed != stored { stored = changed }
    }

    /// Measures the clicks of this session: a few seconds.
    func measureClicks(_ devices: Devices, click: MetronomeSettings) async throws {
        let clicks = try await run(.clicks) {
            try await $0.measureClicks(mic: devices.mic, output: devices.output, volume: click.volume, tempo: click.bpm,
                                       beatsPerBar: click.beatsPerBar, policy: micPolicy)
        }
        stored.begin(clicks, mic: devices.mic.uid, output: devices.output.uid)
    }

    /// Clicks, then the strums unless `keepingStrums`. Nothing is kept unless all of it worked.
    func setUp(_ devices: Devices, distances: MicCalibration.Distances, stringsToMic: Double, keepingStrums: Bool,
               click: MetronomeSettings, ampPolicy: InputPolicy) async throws {
        let clicks = try await run(.clicks) {
            try await $0.measureClicks(mic: devices.mic, output: devices.output, volume: click.volume, tempo: click.bpm,
                                       beatsPerBar: click.beatsPerBar, policy: micPolicy)
        }
        if !keepingStrums {
            let strums = try await run(.strums(.init())) { calibrator in
                try await calibrator.measureStrums(amp: devices.amp, mic: devices.mic, ampPolicy: ampPolicy, micPolicy: micPolicy,
                                                   stringsToMic: stringsToMic) { progress in
                    if running === calibrator { step = .strums(progress) }
                }
            }
            stored.keep(strums, amp: devices.amp.uid, mic: devices.mic.uid)
        }
        stored.keep(distances, clicks: clicks, mic: devices.mic.uid, output: devices.output.uid)
        save()
    }

    private func run<Value>(_ step: Step, _ measure: (MicCalibrator) async throws -> Value) async throws -> Value {
        cancel()
        let calibrator = MicCalibrator()
        running = calibrator
        self.step = step
        defer {
            // A later measurement, or a cancelled one, has cleaned up already.
            if running === calibrator { cancel() }
        }
        let value = try await measure(calibrator)
        guard running === calibrator else { throw CancellationError() }
        return value
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(stored) else { return }
        defaults.set(data, forKey: Self.key)
    }

    /// For the self-test, which has no guitar: a set-up as if it had been measured.
    func adoptForTesting(_ calibrations: ClickCalibrations) { stored = calibrations }
}
