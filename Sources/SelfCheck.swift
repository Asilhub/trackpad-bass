import Foundation

// MARK: - Test signals

/// A 120 BPM kick (every 0.5 s) with a `bass` Hz note between hits, and a 1 kHz "vocal" on top.
func beat(seconds: Double, rate: Double, bass: Double?, kicks: Bool, vocal: Bool = true) -> [Float] {
    var filter = LowPass(rate: rate), phase = 0.0
    return (0..<Int(seconds * rate)).map { i in
        let t = Double(i) / rate, k = t.truncatingRemainder(dividingBy: 0.5)
        var s = vocal ? 0.2 * sin(2 * .pi * 1000 * t) : 0
        if kicks { phase += (50 + 90 * exp(-k / 0.03)) / rate; s += 0.7 * exp(-k / 0.09) * sin(2 * .pi * phase) }
        if let bass { s += (kicks && k < 0.2 ? 0.05 : 0.3) * sin(2 * .pi * bass * t) }
        return Float(filter.run(s))
    }
}
func slice(_ x: [Float], _ n: Int, _ end: Int) -> [Float] {
    (end - n..<end).map { $0 >= 0 && $0 < x.count ? x[$0] : 0 }
}

func selfCheck() -> Bool {
    let rate = 48000.0
    var ok = true
    func simulate(_ x: [Float]) -> [(t: Double, s: Step)] {
        var a = Analyzer(rate: rate), t = 0.0, all: [(Double, Step)] = []
        while t < Double(x.count) / rate { let s = a.next(slice(x, 2400, Int(t * rate)), at: t); all.append((t, s)); t += s.seconds }
        return all
    }
    func report(_ name: String, _ pass: Bool, _ info: String) { print(pass ? "ok  " : "FAIL", name, info); ok = ok && pass }
    for hz in [41.2, 55, 82.4, 110] {
        let got = simulate(beat(seconds: 2, rate: rate, bass: hz, kicks: false)).filter { $0.t > 0.5 && $0.s.level > 0 }.map { $0.s.tones[0].hz }.sorted()
        let mid = got.isEmpty ? 0 : got[got.count / 2]
        report("note \(hz) Hz", abs(mid / hz - 1) < 0.03, String(format: "-> %.1f Hz", mid))
    }
    let kicks = simulate(beat(seconds: 6, rate: rate, bass: 55, kicks: true)).filter { $0.s.kick }.map { $0.t }
    let late = kicks.map { $0.truncatingRemainder(dividingBy: 0.5) * 1000 }
    // The bass note comes in sharply 200 ms after each kick; its start may be played as a hit too.
    let onBeat = late.filter { $0 < 40 }, stray = late.filter { $0 >= 40 && !(200...240).contains($0) }
    report("kicks", onBeat.count == 12 && stray.isEmpty, "\(onBeat.count)/12, delay \(onBeat.map { Int($0) }) ms, stray \(stray.count)")
    let steady = simulate(beat(seconds: 4, rate: rate, bass: 41.2, kicks: false)).filter { $0.s.kick && $0.t > 0.2 }.count
    report("false kicks on a steady note", steady == 0, "-> \(steady)")
    let quiet = simulate(beat(seconds: 2, rate: rate, bass: nil, kicks: false)).filter { $0.t > 0.2 && $0.s.level > 0 }.count
    report("vocal only", quiet == 0, "-> \(quiet) sounds")
    // A loud part, then one 10 times quieter: the motor should drop by about as much.
    let song = beat(seconds: 8, rate: rate, bass: 55, kicks: true).enumerated().map { $0.offset < 4 * 48000 ? $0.element : $0.element * 0.1 }
    let run = simulate(song)
    func strongest(_ from: Double, _ to: Double) -> Double { run.filter { $0.t > from && $0.t < to }.map { $0.s.level }.max() ?? 0 }
    let hi = strongest(1, 3.9), lo = strongest(4.2, 8)
    report("quiet part", hi > 0.6 && lo > 0 && lo < 0.15, String(format: "-> loud %.2f, quiet %.2f", hi, lo))
    return ok
}
