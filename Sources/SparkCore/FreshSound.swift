import Accelerate
import Foundation

/// What is new in a sound: everything its last moments do not predict.
///
/// A ringing string goes on the way it just did, so a linear prediction from the last 40 ms follows it, whole chords
/// too. A newly struck string does not, and stays in the difference however quietly it starts under the ringing ones.
/// Fed block by block, it keeps only the last 40 ms itself; what is new goes to `body`.
struct FreshSound {
    /// The rate the difference comes at: the sound's own, thinned out to about 15 kHz.
    let rate: Double
    /// How much later than in the sound something shows in the difference, in seconds, from the filters.
    let delay: Double

    private static let order = 64
    private static let windowSeconds = 0.040
    private static let hopSeconds = 0.005
    private static let highPass = 700.0
    /// A sixth-order Butterworth low-pass, as the qualities of its three parts.
    private static let lowPassQualities = [0.5176, 0.7071, 1.9319]

    private let factor: Int
    private let hop: Int
    private let hann: [Float]
    private var filter: vDSP.Biquad<Float>?
    private var phase = 0
    /// The filtered, thinned-out sound: the last window and what is not yet worked out.
    private var kept: [Float] = []

    init(sampleRate: Double) {
        factor = max(Int((sampleRate / 14_700).rounded()), 1)
        rate = sampleRate / Double(factor)
        hop = max(Int(Self.hopSeconds * rate), 1)
        hann = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized,
                           count: Int(Self.windowSeconds * rate), isHalfWindow: false)
        let edge = 0.8 * rate / 2
        let low = factor > 1 ? Self.lowPassQualities.map { Self.section(edge, q: $0, rate: sampleRate, high: false) } : []
        let sections = low + [Self.section(Self.highPass, q: 0.7071, rate: sampleRate, high: true)]
        filter = vDSP.Biquad(coefficients: sections.flatMap { $0 }, channelCount: 1,
                             sectionCount: vDSP_Length(sections.count), ofType: Float.self)
        delay = factor > 1 ? Self.lowPassQualities.reduce(0) { $0 + 1 / ($1 * 2 * .pi * edge) } : 0
    }

    /// The frames of the difference before the first real one: a window has to pass first. They are handed over as 0.
    var warmUp: Int { hann.count }
    private var isWarm = false

    /// Takes in more of the sound and hands over what is new in it, as far as it can be told.
    mutating func add(_ samples: UnsafeBufferPointer<Float>, _ body: (UnsafeBufferPointer<Float>) -> Void) {
        guard !samples.isEmpty, filter != nil else { return }
        let filtered = filter?.apply(input: samples) ?? []
        var index = (factor - phase) % factor
        while index < filtered.count {
            kept.append(filtered[index])
            index += factor
        }
        phase = (phase + filtered.count) % factor

        let window = hann.count
        guard kept.count >= window else { return }
        if !isWarm {
            isWarm = true
            [Float](repeating: 0, count: window).withUnsafeBufferPointer(body)
        }
        var start = window
        var fresh = [Float](repeating: 0, count: hop)
        kept.withUnsafeBufferPointer { kept in
            guard let base = kept.baseAddress else { return }
            while start + hop <= kept.count {
                let weights = Self.prediction(from: base + (start - window), hann: hann)
                // Each sample less what the 64 before it predict.
                vDSP_conv(base + (start - Self.order), 1, weights, 1, &fresh, 1, vDSP_Length(hop), vDSP_Length(Self.order))
                fresh.withUnsafeMutableBufferPointer { fresh in
                    guard let result = fresh.baseAddress else { return }
                    vDSP_vsub(result, 1, base + start, 1, result, 1, vDSP_Length(hop))
                    body(UnsafeBufferPointer(fresh))
                }
                start += hop
            }
        }
        kept.removeFirst(start - window)
    }

    /// The weights of the last `order` samples, oldest first, that predict the next one best over a window (Levinson
    /// and Durbin).
    private static func prediction(from window: UnsafePointer<Float>, hann: [Float]) -> [Float] {
        let part = vDSP.multiply(UnsafeBufferPointer(start: window, count: hann.count), hann)
        var correlation = [Double](repeating: 0, count: order + 1)
        part.withUnsafeBufferPointer { part in
            guard let base = part.baseAddress else { return }
            var lag = 0
            while lag <= order {
                var sum: Float = 0
                vDSP_dotpr(base, 1, base + lag, 1, &sum, vDSP_Length(hann.count - lag))
                correlation[lag] = Double(sum)
                lag += 1
            }
        }
        var weights = [Double](repeating: 0, count: order)
        var old = weights
        // A trace of noise keeps digital silence and pure tones solvable.
        var error = correlation[0] * (1 + 1e-6) + 1e-9
        correlation.withUnsafeBufferPointer { correlation in
            weights.withUnsafeMutableBufferPointer { weights in
                old.withUnsafeMutableBufferPointer { old in
                    guard let c = correlation.baseAddress, let w = weights.baseAddress, let o = old.baseAddress else { return }
                    var index = 0
                    while index < order {
                        var sum = 0.0
                        if index > 0 { vDSP_dotprD(w, 1, c + index, -1, &sum, vDSP_Length(index)) }
                        let reflection = (c[index + 1] - sum) / error
                        if index > 0 {
                            memcpy(o, w, index * MemoryLayout<Double>.stride)
                            var factor = -reflection
                            vDSP_vsmaD(o + (index - 1), -1, &factor, o, 1, w, 1, vDSP_Length(index))
                        }
                        w[index] = reflection
                        error *= 1 - reflection * reflection
                        if error <= 0 { break }
                        index += 1
                    }
                }
            }
        }
        return weights.reversed().map(Float.init)
    }

    /// A second-order filter as vDSP takes it: b0, b1, b2, a1, a2.
    private static func section(_ frequency: Double, q: Double, rate: Double, high: Bool) -> [Double] {
        let w = 2 * Double.pi * frequency / rate, alpha = sin(w) / (2 * q), a0 = 1 + alpha
        let b = high ? (1 + cos(w)) / 2 : (1 - cos(w)) / 2
        return [b / a0, (high ? -2 : 2) * b / a0, b / a0, -2 * cos(w) / a0, (1 - alpha) / a0]
    }
}
