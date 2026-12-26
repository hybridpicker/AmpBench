import CoreAudio
import XCTest
@testable import SparkCore

/// The click calibration through the speakers and the microphone, on generated sound and made-up measurements.
final class MicCalibrationTests: XCTestCase {
    private let day = Date(timeIntervalSince1970: 1_798_286_400)

    // MARK: From the parts to the click latency

    private func setup(clickLag: Double = 0.0342, uncertainty: Double = 0.0004,
                       distances: MicCalibration.Distances = .init()) -> MicCalibration.Setup {
        MicCalibration.Setup(strums: .init(difference: -0.0082, uncertainty: uncertainty, count: 20, date: day),
                             distances: distances, clickLag: clickLag)
    }

    func testTheMicrophonesOwnDelayCancels() throws {
        // A room made up from its parts: whatever the microphone's own delay is, the same latency has to come out.
        let distances = MicCalibration.Distances(speakerToMic: 0.5, playerToSpeaker: 1.2)
        let output = 0.012, amp = 0.0215, sound = 343.0
        for microphone in [0.002, 0.019, 0.040] {
            let click = output + 0.5 / sound + microphone
            let strum = amp - (0.15 / sound + microphone)
            let setup = MicCalibration.Setup(strums: .init(difference: strum, uncertainty: 0.0003, count: 20, stringsToMic: 0.15, date: day),
                                             distances: distances, clickLag: click)
            let result = try MicCalibration.result(clicks: .init(lag: click, spread: 0.0002, date: day), setup: setup)
            // The click reaches the player's ears after the output and 1.2 m; a note played then arrives an amp later.
            XCTAssertEqual(result.total, output + 1.2 / sound + amp, accuracy: 1e-9)
        }
    }

    func testEveryErrorIsAddedAndTheSumStaysBelowTwoMilliseconds() throws {
        let result = try MicCalibration.result(clicks: .init(lag: 0.0343, spread: 0.0003, date: day), setup: setup())
        // Half the clicks' spread, the strums, 20 cm of distances, 0.1 ms the clicks moved, and the detector.
        XCTAssertEqual(result.accuracy, 0.00015 + 0.0004 + 0.2 / 343 + 0.0001 + 0.0005, accuracy: 1e-9)
        XCTAssertLessThan(result.accuracy, TimingReview.worstAccuracy)
    }

    func testACalibrationTooCoarseIsRefused() {
        // As the prototype measured it, with five strums: ±2.5 ms, which no review may rest on.
        XCTAssertThrowsError(try MicCalibration.result(clicks: .init(lag: 0.0342, spread: 0.0012, date: day),
                                                       setup: setup(uncertainty: 0.00077))) { error in
            guard case .notGoodEnough(let accuracy)? = error as? MicCalibration.Refusal else { return XCTFail("\(error)") }
            XCTAssertGreaterThan(accuracy, TimingReview.worstAccuracy)
        }
    }

    func testClicksFromElsewhereAreRefused() {
        for lag in [0.0342 + 0.0006, 0.0342 - 0.0006] {
            XCTAssertThrowsError(try MicCalibration.result(clicks: .init(lag: lag, spread: 0.0001, date: day), setup: setup())) {
                XCTAssertEqual($0 as? MicCalibration.Refusal, .moved(by: lag - 0.0342))
            }
        }
    }

    func testItHasToAgreeWithTheMeasurementWithTheCable() throws {
        let clicks = MicCalibration.Clicks(lag: 0.0342, spread: 0.0003, date: day)
        // The Spark MINI's own numbers: 25.4 ms with the cable, and the way from the speakers to the player on top.
        let result = try MicCalibration.result(clicks: clicks, setup: setup(), cable: (0.0254, 0.0011))
        XCTAssertEqual(result.total - 0.80 / 343, 0.0254, accuracy: 0.0002)
        XCTAssertThrowsError(try MicCalibration.result(clicks: clicks, setup: setup(), cable: (0.0304, 0.0011))) { error in
            guard case .againstTheCable? = error as? MicCalibration.Refusal else { return XCTFail("\(error)") }
        }
    }

    // MARK: Strums

    func testStrumsCountOnceTheirMeanIsKnownWellEnough() throws {
        var generator = SeededGenerator(seed: 11)
        // As steady as the owner's strums were: 0.86 ms.
        let differences = (0..<40).map { _ in -0.0082 + generator.gaussian() * 0.00086 }
        XCTAssertNil(MicCalibration.Strums(differences: Array(differences.prefix(11)), date: day), "eleven are too few")
        let needed = try XCTUnwrap((1...40).first { MicCalibration.Strums(differences: Array(differences.prefix($0)), date: day) != nil })
        XCTAssertGreaterThanOrEqual(needed, 12)
        let strums = try XCTUnwrap(MicCalibration.Strums(differences: Array(differences.prefix(needed)), date: day))
        XCTAssertLessThanOrEqual(strums.uncertainty, 0.0004)
        XCTAssertEqual(strums.difference, -0.0082, accuracy: 0.0004)
    }

    func testChanceHitsMakeNoStrums() {
        var generator = SeededGenerator(seed: 3)
        let scattered = (0..<60).map { _ in -0.040 + generator.uniform() * 0.100 }
        XCTAssertNil(MicCalibration.Strums(differences: scattered, date: day))
        let few = (0..<14).map { _ in -0.0082 + generator.gaussian() * 0.0002 } + scattered.prefix(24)
        XCTAssertNil(MicCalibration.Strums(differences: few, date: day), "most strums have to agree")
    }

    /// The amp's signal and the microphone's around strums at `times`: the strings faint and first in the microphone, the
    /// amp's speaker 8 ms later and far louder.
    private func strummed(at times: [Double], ampDelay: Double, micDelay: Double, seconds: Double, hears: Bool = true)
        -> (amp: MicCalibration.TimedSound, mic: MicCalibration.TimedSound) {
        let ampRate = 48_000.0, micRate = 44_100.0
        var generator = SeededGenerator(seed: 21)
        var amp = (0..<Int(seconds * ampRate)).map { _ in Float(generator.gaussian() * 0.0002) }
        var mic = (0..<Int(seconds * micRate)).map { _ in Float(generator.gaussian() * 0.0003) }
        func pluck(_ samples: inout [Float], rate: Double, at time: Double, level: Double, frequency: Double) {
            let first = Int((time * rate).rounded(.up))
            for frame in 0..<Int(0.2 * rate) where first + frame < samples.count {
                let t = Double(first + frame) / rate - time
                samples[first + frame] += Float(level * sin(2 * .pi * frequency * t + 0.9) * exp(-t * 30))
            }
        }
        for time in times {
            pluck(&amp, rate: ampRate, at: time + ampDelay, level: 0.4, frequency: 900)
            guard hears else { continue }
            pluck(&mic, rate: micRate, at: time + micDelay, level: 0.012, frequency: 1300)
            pluck(&mic, rate: micRate, at: time + ampDelay + 0.008, level: 0.4, frequency: 900)
        }
        // Known moments every 50 ms, on the clock both inputs share.
        func marks(_ rate: Double, from start: Double) -> [(sample: Double, time: Double)] {
            stride(from: 0.0, through: seconds, by: 0.05).map { ($0 * rate, start + $0) }
        }
        return (.init(samples: amp, rate: ampRate, marks: marks(ampRate, from: 100)),
                .init(samples: mic, rate: micRate, marks: marks(micRate, from: 100)))
    }

    func testAStrumIsPlacedInBothSignals() throws {
        let times = (0..<8).map { 0.8 + Double($0) * 0.53 }
        let sound = strummed(at: times, ampDelay: 0.025, micDelay: 0.0332, seconds: 5.2)
        var strongest: Float = 0
        let strums = MicCalibration.strums(amp: sound.amp, mic: sound.mic, after: 0, strongest: &strongest)
        XCTAssertEqual(strums.count, 8)
        for (strum, time) in zip(strums, times) {
            XCTAssertEqual(strum.time, 100 + time + 0.025, accuracy: 0.0005)
            XCTAssertEqual(try XCTUnwrap(strum.difference), -0.0082, accuracy: 0.0005, "the strings, not the amp's speaker")
        }
        // Heard before, they do not come again.
        let again = MicCalibration.strums(amp: sound.amp, mic: sound.mic, after: strums[4].time, strongest: &strongest)
        XCTAssertEqual(again.map(\.time), strums.suffix(3).map(\.time))
    }

    func testAMicrophoneThatHearsNothingGivesNoDifference() {
        let sound = strummed(at: [0.8, 1.4, 2.0], ampDelay: 0.025, micDelay: 0.033, seconds: 3, hears: false)
        var strongest: Float = 0
        let strums = MicCalibration.strums(amp: sound.amp, mic: sound.mic, after: 0, strongest: &strongest)
        XCTAssertEqual(strums.map(\.difference), [nil, nil, nil])
    }

    func testClicksTheMicrophoneHardlyHearsGiveNoCalibration() {
        XCTAssertThrowsError(try MicCalibrator.evaluate(.init(lags: [1500, 1501], played: 8), rate: 44_100)) {
            XCTAssertEqual($0 as? MicCalibratorError, .clickNotHeard(heard: 2, played: 8))
        }
        XCTAssertThrowsError(try MicCalibrator.evaluate(.init(lags: [1500, 1700, 1500, 1900, 1400, 1600, 1500, 1800], played: 8),
                                                        rate: 44_100)) { error in
            guard case .clicksUnsteady? = error as? MicCalibratorError else { return XCTFail("\(error)") }
        }
    }

    // MARK: Whether it still fits

    private func calibrations() -> ClickCalibrations {
        var all = ClickCalibrations()
        all.keep(.init(difference: -0.0082, uncertainty: 0.0004, count: 20, date: day), amp: "amp", mic: "mic")
        all.keep(.init(), clicks: .init(lag: 0.0342, spread: 0.0003, date: day), mic: "mic", output: "speakers")
        return all
    }

    func testACalibrationFitsOnlyItsDevices() {
        let all = calibrations()
        func state(_ amp: String = "amp", _ mic: String = "mic", _ output: String = "speakers") -> ClickCalibrations.State {
            all.state(amp: amp, mic: mic, output: output, now: day)
        }
        guard case .calibrated = state() else { return XCTFail("\(state())") }
        XCTAssertEqual(state("other amp"), .notSetUp)
        XCTAssertEqual(state("amp", "other mic"), .notSetUp)
        XCTAssertEqual(state("amp", "mic", "other speakers"), .notSetUp)
    }

    func testTheClicksCountOnlyForTheSession() throws {
        var all = calibrations()
        XCTAssertEqual(all.state(amp: "amp", mic: "mic", output: "speakers", now: day.addingTimeInterval(12.1 * 3600)),
                       .notCalibrated, "too old")
        let stored = try JSONDecoder().decode(ClickCalibrations.self, from: JSONEncoder().encode(all))
        XCTAssertEqual(stored.state(amp: "amp", mic: "mic", output: "speakers", now: day), .notCalibrated)
        XCTAssertTrue(stored.isSetUp(amp: "amp", mic: "mic", output: "speakers"), "strums and distances are kept")

        all.devicesChanged(present: ["amp", "mic", "speakers"])
        guard case .calibrated = all.state(amp: "amp", mic: "mic", output: "speakers", now: day) else { return XCTFail() }
        all.devicesChanged(present: ["amp", "mic"])
        all.devicesChanged(present: ["amp", "mic", "speakers"])
        XCTAssertEqual(all.state(amp: "amp", mic: "mic", output: "speakers", now: day), .notCalibrated,
                       "what was plugged in again may be something else")
    }

    func testMovedSpeakersShowInTheState() {
        var all = calibrations()
        all.begin(.init(lag: 0.0352, spread: 0.0003, date: day), mic: "mic", output: "speakers")
        guard case .refused(.moved) = all.state(amp: "amp", mic: "mic", output: "speakers", now: day) else { return XCTFail() }
    }

    // MARK: The review resting on it

    func testATakeRestsOnTheCalibrationsAccuracy() throws {
        func stamp(_ accuracy: Double) -> TimingStamp {
            TimingStamp(clickOnThroughout: true, latency: ClickLatency(amp: AmpPart(seconds: 0.02, origin: .calibrated(accuracy: accuracy, date: day))))
        }
        let grid = BeatGrid(bpm: 100, beatsPerBar: 4, offset: 0.15)
        XCTAssertEqual(TimingReview.accuracy(of: stamp(0.0017)), 0.0017)
        XCTAssertNil(TimingReview.reasonBeforeListening(grid: grid, stamp: stamp(0.0017)))
        XCTAssertEqual(TimingReview.reasonBeforeListening(grid: grid, stamp: stamp(0.0021)), .accuracyNotGoodEnough)
        XCTAssertEqual(try JSONDecoder().decode(TimingStamp.self, from: JSONEncoder().encode(stamp(0.0017))), stamp(0.0017))
    }

    // MARK: Listening only

    func testTheMicrophoneIsOnlyEverListenedTo() throws {
        let policy = InputPolicy.calibrationMicrophone
        XCTAssertFalse(policy.mayRecord)
        XCTAssertTrue(policy.allows(name: "MacBook Pro-Mikrofon", transport: kAudioDeviceTransportTypeBuiltIn))
        XCTAssertFalse(policy.allows(name: "USB Microphone", transport: kAudioDeviceTransportTypeUSB))
        XCTAssertFalse(policy.allows(name: "AirPods", transport: kAudioDeviceTransportTypeBluetooth))
        XCTAssertFalse(InputPolicy.listenOnly.mayRecord)
        XCTAssertTrue(InputPolicy.sparkOnly.mayRecord)
        XCTAssertFalse(InputPolicy.testDevices.listening.mayRecord)
        let folder = try TemporaryFolder()
        let url = folder.file("never.wav")
        XCTAssertThrowsError(try CaptureEngine(inputPolicy: policy).startRecording(to: url)) { error in
            guard case CaptureError.listeningOnly? = error as? CaptureError else { return XCTFail("\(error)") }
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }
}
