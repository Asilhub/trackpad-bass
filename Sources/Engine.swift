import Foundation

// MARK: - Dvigatel

func seconds() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e9 }

/// Reads bass from `source` and plays it on the motor until `running` returns false.
func drive(_ motor: Motor, rate: Double, gain: () -> Double, running: () -> Bool, source: (Int, Double) -> [Float]) {
    var analyzer = Analyzer(rate: rate)
    let n = Int(rate * Analyzer.window), start = seconds()
    var due = 0.0
    while running() {
        autoreleasepool {
            var step = analyzer.next(source(n, due), at: due)
            step.level *= gain()
            if step.level > 0.01 { motor.play(step) }
            due += step.seconds
            let wait = start + due - seconds()
            if wait > 0 { usleep(useconds_t(wait * 1e6)) } else if wait < -0.05 { due = seconds() - start }
        }
    }
}

final class Engine {
    let audio: SystemAudio
    let motor: Motor
    private let lock = NSLock()
    private var on = true, level = 1.0
    var gain: Double {
        get { lock.lock(); defer { lock.unlock() }; return level }
        set { lock.lock(); level = newValue; lock.unlock() }
    }
    private var running: Bool { lock.lock(); defer { lock.unlock() }; return on }

    init(motor: Motor, gain: Double) throws {
        self.motor = motor
        audio = try SystemAudio()
        level = gain
        let thread = Thread { [self] in
            drive(motor, rate: audio.rate, gain: { self.gain }, running: { self.running }) { n, _ in self.audio.latest(n) }
        }
        thread.qualityOfService = .userInteractive
        thread.start()
    }
    func stop() { lock.lock(); on = false; lock.unlock() }
}
