import Foundation
@testable import SparkCore

/// A made-up electric guitar: six plucked strings after Karplus and Strong, through a pickup, a cabinet and, when
/// wanted, a driven amp. A string is plucked while it still rings, as on a real guitar, so notes grow out of each
/// other instead of starting from silence.
struct SimulatedGuitar {
    struct Pluck {
        var time: Double
        /// 0 is the low E string.
        var string: Int
        var level: Double
    }

    static let frequencies = [82.4, 123.5, 164.8, 207.7, 246.9, 329.6]

    var rate = 44_100.0
    /// 1 is clean; more drives the amp.
    var drive = 1.0
    var plucks: [Pluck] = []

    /// A chord strummed over all six strings, `gap` seconds from string to string, from the low string or the high one.
    /// Returns the middle of the strum: its strings' starts, each weighed by the energy it was plucked with.
    @discardableResult
    mutating func strum(at time: Double, gap: Double, down: Bool, levels: [Double]) -> Double {
        var sum = 0.0, all = 0.0
        for (place, level) in levels.enumerated() {
            let start = time + Double(place) * gap
            plucks.append(Pluck(time: start, string: down ? place : 5 - place, level: level))
            sum += start * level * level
            all += level * level
        }
        return sum / all
    }

    func sound(seconds: Double, seed: UInt64 = 7) -> [Float] {
        var generator = SeededGenerator(seed: seed)
        var sound = [Float](repeating: 0, count: Int(seconds * rate))
        for (string, frequency) in Self.frequencies.enumerated() {
            let own = plucks.filter { $0.string == string }.sorted { $0.time < $1.time }
                .map { (frame: Int(($0.time * rate).rounded(.up)), level: $0.level) }
            guard let first = own.first else { continue }
            let length = Int(rate / frequency)
            var line = [Float](repeating: 0, count: length)
            var at = 0, next = 0, frame = first.frame
            line.withUnsafeMutableBufferPointer { line in
                sound.withUnsafeMutableBufferPointer { sound in
                    while frame < sound.count {
                        if next < own.count, own[next].frame == frame {
                            // The pick: a burst that is over within a few milliseconds and damps what still rang.
                            var smooth = 0.0
                            var index = 0
                            while index < length {
                                let fade = exp(-Double(index) / (rate * Self.pickSeconds))
                                let burst = (generator.uniform() * 2 - 1) * own[next].level * fade
                                smooth += 0.35 * (burst - smooth)
                                let place = (at + index) % length
                                line[place] = line[place] * 0.15 + Float(smooth)
                                index += 1
                            }
                            next += 1
                        }
                        let value = line[at], following = at + 1 == length ? 0 : at + 1
                        line[at] = 0.498 * (value + line[following])
                        at = following
                        sound[frame] += value
                        frame += 1
                    }
                }
            }
        }
        // Pickup and cabinet: four gentle low-passes.
        sound.withUnsafeMutableBufferPointer { sound in
            for _ in 0..<4 {
                var state: Float = 0, frame = 0
                while frame < sound.count {
                    state += 0.30 * (sound[frame] - state)
                    sound[frame] = state
                    frame += 1
                }
            }
        }
        let peak = max(sound.reduce(Float(0)) { max($0, abs($1)) }, 1e-6)
        return sound.map { tanh($0 / peak * Float(drive)) * 0.15 + Float(generator.gaussian() * 0.0001) }
    }

    /// How fast the pick's burst fades. With this a single string's new sound is half there after 6 ms, as on the
    /// owner's guitar (`NoteDetector.singleString`).
    static let pickSeconds = 0.010
}
