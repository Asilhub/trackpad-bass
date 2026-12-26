import Foundation

// MARK: - Bass analysis

/// One short sound for the motor.
struct Step {
    var tones: [(hz: Double, amp: Double)] = []
    var level = 0.0
    var seconds = 0.004
    var kick = false
}

/// Two-stage low-pass filter (150 Hz, 24 dB/octave).
struct LowPass {
    private var b0 = 0.0, a1 = 0.0, a2 = 0.0
    private var z = [0.0, 0.0, 0.0, 0.0]
    init(rate: Double) {
        let w = 2 * Double.pi * 150 / rate, alpha = sin(w) / (2 * 0.7071), a0 = 1 + alpha
        b0 = (1 - cos(w)) / 2 / a0; a1 = -2 * cos(w) / a0; a2 = (1 - alpha) / a0
    }
    mutating func run(_ input: Double) -> Double {
        var x = input
        for i in [0, 2] {
            let y = b0 * x + z[i]
            z[i] = 2 * b0 * x - a1 * y + z[i + 1]
            z[i + 1] = b0 * x - a2 * y
            x = y
        }
        return x
    }
}

/// Picks the motor's next short sound from the last 50 ms of bass.
struct Analyzer {
    static let window = 0.050
    /// Bass peak of an ordinary loud song: the level at which the motor plays at full strength.
    static let full = 0.3
    let rate: Double
    private var peak = 0.02, loud = Analyzer.full, punch = 0.0, slow = 0.0, kickAt = -1.0, last = 0.0

    init(rate: Double) { self.rate = rate }

    mutating func next(_ x: [Float], at t: Double) -> Step {
        let dt = max(0.001, min(0.1, t - last)); last = t
        let recent = x.suffix(Int(rate * 0.012)).reduce(Float(0)) { max($0, abs($1)) }
        let env = Double(recent)
        peak = max(env, 0.02, peak * exp(-dt / 5))      // adapts quickly, only used to find hits
        loud = max(env, Analyzer.full, loud * exp(-dt / 30))   // sets the strength: quiet parts stay quiet
        let isKick = env > 0.35 * peak && env > 1.3 * slow && t - kickAt > 0.13 && env > 0.008
        slow += (env - slow) * (1 - exp(-dt / 0.06))
        if isKick { kickAt = t; punch = 0 }

        // A hit: a fast pitch dive that you can both hear and feel.
        let age = t - kickAt
        if age < 0.075 {
            punch = max(punch, env / loud)
            let f = 120 + 780 * exp(-age / 0.02)
            return Step(tones: [(f, 1)], level: punch * exp(-age / 0.06), seconds: max(0.002, 1 / f), kick: isKick)
        }
        let level = env / loud
        guard env > 0.008, env > 0.12 * peak else { return Step() }

        // A bass note. Whole cycles only, so the pieces join smoothly. Below 100 Hz the motor is barely audible,
        // but the higher harmonics make the ear fill in the missing fundamental.
        let f = pitch(x)
        let cycles = max(1, (0.018 * f).rounded())
        return Step(tones: [(f, 0.45), (2 * f, 0.3), (3 * f, 0.25)], level: 0.75 * level, seconds: cycles / f)
    }

    private func pitch(_ x: [Float]) -> Double {
        let skip = max(1, Int(rate / 3000)), r = rate / Double(skip)
        let y = stride(from: 0, to: x.count, by: skip).map { Double(x[$0]) }
        let lo = Int(r / 160), hi = min(Int(r / 38), y.count - 20)
        guard lo > 1, hi > lo else { return 60 }
        let c = (lo - 1...hi + 1).map { lag -> Double in
            var a = 0.0, b = 0.0, e = 0.0
            for i in lag..<y.count { a += y[i] * y[i - lag]; b += y[i] * y[i]; e += y[i - lag] * y[i - lag] }
            return a / (sqrt(b * e) + 1e-12)
        }
        let best = c.max()!
        // Take the shortest period that fits, to avoid landing an octave too low.
        for i in 1..<c.count - 1 where c[i] >= c[i - 1] && c[i] >= c[i + 1] && c[i] > 0.92 * best {
            let d = c[i - 1] - 2 * c[i] + c[i + 1]
            let shift = d == 0 ? 0 : 0.5 * (c[i - 1] - c[i + 1]) / d
            return r / (Double(lo - 1 + i) + shift)
        }
        return 60
    }
}
