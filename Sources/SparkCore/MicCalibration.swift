import AmpText
import Foundation

/// The click latency found through the speakers and the Mac's microphone, without a cable.
///
/// What a take needs is the time from a beat handed to the click output until a note played on the heard click shows
/// up in the amp's signal. Two measurements give it, and the microphone's own delay, which nobody knows, is in both
/// and cancels:
///
///     total = (click in the mic - click sent) + (strum in the amp - strum in the mic) + ways through the air
///
/// The clicks are measured before a session, in a few seconds. The strums belong to the amp and the microphone and are
/// measured once. The ways through the air come from three distances the player measures with a tape.
public enum MicCalibration {
    /// How far sound has to travel from the click output, in meters.
    public struct Distances: Codable, Equatable, Sendable {
        public var speakerToMic: Double
        public var playerToSpeaker: Double

        public init(speakerToMic: Double = 0.40, playerToSpeaker: Double = 0.80) {
            self.speakerToMic = speakerToMic
            self.playerToSpeaker = playerToSpeaker
        }

        static let speedOfSound = 343.0
        public static let range = 0.05...5.0

        /// How far the ways through the air may be off: 5 cm for each of the two distances to the Mac, the speakers' and
        /// the strings', and 10 cm for the player's head, which moves, all in the same direction.
        public static let uncertainty = (0.05 + 0.05 + 0.10) / speedOfSound
    }

    /// What the strums say about an amp and a microphone.
    public struct Strums: Codable, Equatable, Sendable {
        /// Strum in the amp minus the same strum in the mic, the mean, in seconds.
        public var difference: Double
        /// Twice the standard error of that mean.
        public var uncertainty: Double
        public var count: Int
        /// How far the strings were from the mic, in meters: close, so it hears the strings and not the amp.
        public var stringsToMic: Double
        public var date: Date

        public static let closeToMic = 0.20

        public init(difference: Double, uncertainty: Double, count: Int, stringsToMic: Double = closeToMic, date: Date) {
            self.difference = difference
            self.uncertainty = uncertainty
            self.count = count
            self.stringsToMic = stringsToMic
            self.date = date
        }

        /// From single differences. Those that agree within 3 ms count; chance hits do not form a group. Nil until the
        /// mean is known well enough: at least `fewest` strums, `goodEnough` twice its standard error, and most of
        /// all strums among those that agree.
        public init?(differences: [Double], stringsToMic: Double = closeToMic, date: Date) {
            let good = MicCalibration.agreeing(differences)
            guard good.count >= Self.fewest, good.count * 2 >= differences.count else { return nil }
            guard let uncertainty = MicCalibration.uncertainty(ofMeanOf: good), uncertainty <= Self.goodEnough else { return nil }
            self.init(difference: good.reduce(0, +) / Double(good.count), uncertainty: uncertainty,
                      count: good.count, stringsToMic: stringsToMic, date: date)
        }

        /// The fewest strums, so a handful that agree by chance do not pass for a steady measurement.
        public static let fewest = 12
        /// 0.4 ms leaves room below ±2 ms for the other sources of error.
        public static let goodEnough = 0.0004
        /// After this many the player is told that it does not work this way, instead of strumming on.
        public static let most = 60
    }

    /// How late the clicks arrived in the mic before a session.
    public struct Clicks: Equatable, Sendable {
        /// From the click handed to the output until it shows up in the mic's signal, in seconds.
        public var lag: Double
        /// From the earliest to the latest click.
        public var spread: Double
        public var date: Date

        public init(lag: Double, spread: Double, date: Date) {
            self.lag = lag
            self.spread = spread
            self.date = date
        }
    }

    /// What is known once per amp, microphone and click output, stored for later sessions.
    public struct Setup: Codable, Equatable, Sendable {
        public var strums: Strums
        public var distances: Distances
        /// The clicks' lag when the distances were given. A different one later means that the Mac or the speakers stand
        /// elsewhere, or that the output delays differently.
        public var clickLag: Double

        public init(strums: Strums, distances: Distances, clickLag: Double) {
            self.strums = strums
            self.distances = distances
            self.clickLag = clickLag
        }

        /// The mic hears the click sooner than the player does, and the strings later than the pickup does.
        var airCorrection: Double {
            (strums.stringsToMic + distances.playerToSpeaker - distances.speakerToMic) / Distances.speedOfSound
        }
    }

    /// A finished calibration.
    public struct Result: Equatable, Sendable {
        /// From a beat handed to the click output until a note on the heard click shows up in the amp's signal.
        public var total: Double
        /// How far that may be off with a note's place, plus or minus: a timing review's accuracy.
        public var accuracy: Double
        public var date: Date
    }

    public enum Refusal: Error, Equatable, Sendable {
        /// The clicks arrive this much earlier or later than when the distances were given.
        case moved(by: Double)
        /// The errors add up to more than a timing review allows.
        case notGoodEnough(accuracy: Double)
        /// The measurement with the cable says something else, this far off.
        case againstTheCable(by: Double)

        public var text: String {
            switch self {
            case .moved(let seconds):
                return tr("The click arrives %+.1f ms from where it did at set-up. Were the Mac or the speakers moved? Set up the calibration again.", seconds * 1000)
            case .notGoodEnough(let accuracy):
                return tr("The calibration is only good to ±%.1f ms, too coarse for a timing review. Calibrate again in a quiet room.", accuracy * 1000)
            case .againstTheCable(let seconds):
                return tr("The calibration differs by %+.1f ms from the measurement with the cable. One of them is wrong, so it is not used.", seconds * 1000)
            }
        }
    }

    /// How far the clicks may have moved since the set-up: 0.5 ms are 17 cm.
    public static let movedTolerance = 0.0005

    /// Puts the parts together, or says why they do not fit. `cable` is the click latency the devices report plus the amp
    /// part measured with a cable, with its accuracy, when there is one: two ways to the same number, so they have to
    /// agree. The cable knows nothing of the way from the speakers to the player.
    ///
    /// The errors are bounds, not standard deviations, so they add up: half the clicks' spread, the strums' mean, the
    /// distances, what the clicks moved since the set-up, and the onset detector.
    public static func result(clicks: Clicks, setup: Setup, cable: (total: Double, accuracy: Double)? = nil) throws -> Result {
        let moved = clicks.lag - setup.clickLag
        guard abs(moved) <= movedTolerance else { throw Refusal.moved(by: moved) }
        let accuracy = clicks.spread / 2 + setup.strums.uncertainty + Distances.uncertainty + abs(moved)
            + TimingReview.detectorUncertainty
        guard accuracy <= TimingReview.worstAccuracy else { throw Refusal.notGoodEnough(accuracy: accuracy) }
        let total = clicks.lag + setup.strums.difference + setup.airCorrection
        if let cable {
            let off = total - setup.distances.playerToSpeaker / Distances.speedOfSound - cable.total
            guard abs(off) <= accuracy + cable.accuracy else { throw Refusal.againstTheCable(by: off) }
        }
        return Result(total: total, accuracy: accuracy, date: clicks.date)
    }

    // MARK: Strums

    /// Samples of an input with the moments they arrived at, on the clock all devices of the computer share.
    public struct TimedSound {
        public var samples: [Float]
        public var rate: Double
        /// Known moments, by sample, in order: `(sample, seconds)`.
        public var marks: [(sample: Double, time: Double)]

        public init(samples: [Float], rate: Double, marks: [(sample: Double, time: Double)]) {
            self.samples = samples
            self.rate = rate
            self.marks = marks
        }

        /// The moment a sample arrived, from the nearest known one.
        public func time(ofSample sample: Double) -> Double? {
            marks.min { abs($0.sample - sample) < abs($1.sample - sample) }.map { $0.time + (sample - $0.sample) / rate }
        }

        public func sample(at time: Double) -> Double? {
            marks.min { abs($0.time - time) < abs($1.time - time) }.map { $0.sample + (time - $0.time) * rate }
        }
    }

    /// A strum in the amp's signal, and how much earlier or later the mic heard it.
    public struct Strum: Equatable, Sendable {
        /// The moment it shows up in the amp's signal.
        public var time: Double
        /// Amp minus mic, nil when the mic heard nothing there.
        public var difference: Double?
    }

    /// Strums lie at least this far apart, so the amp's echo or a second stroke is not taken for one.
    static let strumDistance = 0.25
    /// Where the mic is searched around a strum in the amp. The mic's own delay can be longer than the amp's.
    static let micBefore = 0.040, micAfter = 0.060

    /// The muted strums in both signals that came after `after`, each with its difference. Strums too close to the end of
    /// what was heard are left for the next time. `strongest` is the loudest picking so far; an eighth of it counts.
    public static func strums(amp: TimedSound, mic: TimedSound, after: Double, strongest: inout Float) -> [Strum] {
        let attacks = pickingAttacks(in: amp.samples, rate: amp.rate)
        strongest = max(strongest, attacks.map(\.strength).max() ?? 0)
        let end = min(amp.time(ofSample: Double(amp.samples.count)) ?? 0, mic.time(ofSample: Double(mic.samples.count)) ?? 0)
        var strums: [Strum] = []
        for attack in attacks where attack.strength >= strongest / 8 && attack.strength > 0 {
            guard let time = amp.time(ofSample: attack.time * amp.rate), time - after >= strumDistance,
                  time - (strums.last?.time ?? -.infinity) >= strumDistance, end - time >= 0.15 else { continue }
            strums.append(Strum(time: time, difference: difference(ofStrumAt: time, in: mic)))
        }
        return strums
    }

    /// From the strum in the mic to the one in the amp at `time`. Only the first sound in the mic around it counts: the
    /// strings. The amp's own speaker comes later and far louder.
    private static func difference(ofStrumAt time: Double, in mic: TimedSound) -> Double? {
        guard let there = mic.sample(at: time) else { return nil }
        let from = max(Int(there - 0.25 * mic.rate), 0)
        let to = min(Int(there + (micAfter + 0.025) * mic.rate), mic.samples.count)
        guard to > from else { return nil }
        let earliest = (there - micBefore * mic.rate - Double(from)) / mic.rate
        let attacks = pickingAttacks(in: Array(mic.samples[from..<to]), rate: mic.rate)
        guard let first = attacks.first(where: { $0.time >= earliest }), first.time <= earliest + micBefore + micAfter,
              let heard = mic.time(ofSample: Double(from) + first.time * mic.rate) else { return nil }
        return time - heard
    }

    /// The largest group of differences within 3 ms of each other. Chance hits do not form one.
    static func agreeing(_ differences: [Double]) -> [Double] {
        differences.map { low in differences.filter { $0 >= low && $0 <= low + 0.003 } }.max { $0.count < $1.count } ?? []
    }

    /// Twice the standard error of a mean, nil below the fewest strums.
    static func uncertainty(ofMeanOf values: [Double]) -> Double? {
        guard values.count >= Strums.fewest else { return nil }
        let mean = values.reduce(0, +) / Double(values.count)
        let variance = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count - 1)
        return 2 * (variance / Double(values.count)).squareRoot()
    }

    struct PickingAttack {
        var time: Double
        /// The loudest picking noise in its first 5 ms, so what comes later does not count for it.
        var strength: Float
    }

    /// The attacks in the picking noise, found by the detector that also places the clicks.
    static func pickingAttacks(in samples: [Float], rate: Double) -> [PickingAttack] {
        let picking = picking(samples, rate: rate)
        return OnsetDetector.attacks(in: picking, sampleRate: rate).map { attack in
            let first = min(max(Int(attack.time * rate), 0), picking.count)
            let end = min(first + Int(0.005 * rate), picking.count)
            return PickingAttack(time: attack.time, strength: picking[first..<end].reduce(0) { max($0, abs($1)) })
        }
    }

    /// The picking noise without ringing strings: two high-passes at 2 kHz. Causal, so nothing shows up before it
    /// happens.
    static func picking(_ samples: [Float], rate: Double) -> [Float] { highPassed(samples, at: 2000, rate: rate) }

    /// Two second-order high-passes, one after the other.
    static func highPassed(_ samples: [Float], at frequency: Double, rate: Double) -> [Float] {
        let w = 2 * Double.pi * frequency / rate, alpha = sin(w) / 2.0.squareRoot()
        let a0 = 1 + alpha
        let b0 = (1 + cos(w)) / 2 / a0, b1 = -(1 + cos(w)) / a0
        let a1 = -2 * cos(w) / a0, a2 = (1 - alpha) / a0
        var result = samples
        result.withUnsafeMutableBufferPointer { result in
            for _ in 0..<2 {
                var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0
                var index = 0
                while index < result.count {
                    let x = Double(result[index])
                    let y = b0 * (x + x2) + b1 * x1 - a1 * y1 - a2 * y2
                    x2 = x1
                    x1 = x
                    y2 = y1
                    y1 = y
                    result[index] = Float(y)
                    index += 1
                }
            }
        }
        return result
    }
}

/// What the click calibration remembers for later sessions, and the calibration of this one.
///
/// The strums belong to an amp and a microphone, the distances to a microphone and a click output. The clicks count only
/// for the session: they are never stored, and go when a device goes.
public struct ClickCalibrations: Codable, Equatable, Sendable {
    struct Place: Codable, Equatable, Sendable {
        var distances: MicCalibration.Distances
        /// The clicks' lag when they were given.
        var clickLag: Double
    }

    struct Session: Equatable, Sendable {
        var mic: String
        var output: String
        var clicks: MicCalibration.Clicks
    }

    private var strums: [String: MicCalibration.Strums] = [:]
    private var places: [String: Place] = [:]
    private var session: Session?

    private enum CodingKeys: String, CodingKey {
        case strums, places
    }

    /// Clicks older than this have to be measured again: by then somebody has moved something.
    public static let longestSession = 12.0 * 3600

    public init() {}

    private static func key(_ first: String, _ second: String) -> String { "\(first)|\(second)" }

    public func strums(amp: String, mic: String) -> MicCalibration.Strums? { strums[Self.key(amp, mic)] }

    public func distances(mic: String, output: String) -> MicCalibration.Distances? {
        places[Self.key(mic, output)]?.distances
    }

    public mutating func keep(_ strums: MicCalibration.Strums, amp: String, mic: String) {
        self.strums[Self.key(amp, mic)] = strums
    }

    /// Keeps distances just measured, together with the clicks measured where everything stands now.
    public mutating func keep(_ distances: MicCalibration.Distances, clicks: MicCalibration.Clicks, mic: String, output: String) {
        places[Self.key(mic, output)] = Place(distances: distances, clickLag: clicks.lag)
        begin(clicks, mic: mic, output: output)
    }

    /// The clicks of this session.
    public mutating func begin(_ clicks: MicCalibration.Clicks, mic: String, output: String) {
        session = Session(mic: mic, output: output, clicks: clicks)
    }

    public mutating func endSession() { session = nil }

    /// Ends the session when its microphone or its output is gone: what comes back may be something else, such as
    /// earphones in the socket the speakers were in.
    public mutating func devicesChanged(present: Set<String>) {
        guard let session, !(present.contains(session.mic) && present.contains(session.output)) else { return }
        self.session = nil
    }

    public func isSetUp(amp: String, mic: String, output: String) -> Bool {
        strums(amp: amp, mic: mic) != nil && places[Self.key(mic, output)] != nil
    }

    public enum State: Equatable, Sendable {
        /// Strums or distances are missing.
        case notSetUp
        /// Set up, but the clicks were not measured in this session, or not with these devices.
        case notCalibrated
        case calibrated(MicCalibration.Result)
        case refused(MicCalibration.Refusal)
    }

    /// Whether the calibration fits these devices now. `cable` as in `MicCalibration.result`.
    public func state(amp: String, mic: String, output: String, cable: (total: Double, accuracy: Double)? = nil,
                      now: Date = Date()) -> State {
        guard let strums = strums(amp: amp, mic: mic), let place = places[Self.key(mic, output)] else { return .notSetUp }
        guard let session, session.mic == mic, session.output == output,
              now.timeIntervalSince(session.clicks.date) < Self.longestSession else { return .notCalibrated }
        let setup = MicCalibration.Setup(strums: strums, distances: place.distances, clickLag: place.clickLag)
        do {
            return .calibrated(try MicCalibration.result(clicks: session.clicks, setup: setup, cable: cable))
        } catch {
            return (error as? MicCalibration.Refusal).map(State.refused) ?? .notCalibrated
        }
    }
}
