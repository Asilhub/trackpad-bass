// The way the motor is driven comes from nospeaker by Cody Collier (MIT, https://github.com/os6/nospeaker).

import Foundation

// MARK: - Motor (MultitouchSupport, a private macOS framework)

final class Motor {
    private typealias CreateList = @convention(c) () -> Unmanaged<CFArray>?
    private typealias GetID = @convention(c) (UnsafeMutableRawPointer, UnsafeMutablePointer<UInt64>) -> Int32
    private typealias ActuatorCreate = @convention(c) (UInt64) -> Unmanaged<CFTypeRef>?
    private typealias ActuatorCall = @convention(c) (CFTypeRef) -> Int32
    private typealias ActuationCreate = @convention(c) (CFDictionary, Int32) -> UnsafeMutableRawPointer?
    private typealias ActuationPlay = @convention(c) (UnsafeMutableRawPointer, UnsafeMutableRawPointer, UInt32, Float, Float) -> Int32

    private let ref: CFTypeRef
    private let create: ActuationCreate
    private let actuate: ActuationPlay
    private let close: ActuatorCall?
    private(set) var played = 0
    private(set) var failed = 0

    init?() {
        let lib = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
        func sym<T>(_ name: String, _: T.Type) -> T? {
            guard let lib, let p = dlsym(lib, name) else { return nil }
            return unsafeBitCast(p, to: T.self)
        }
        guard let list = sym("MTDeviceCreateList", CreateList.self),
              let getID = sym("MTDeviceGetDeviceID", GetID.self),
              let make = sym("MTActuatorCreateFromDeviceID", ActuatorCreate.self),
              let open = sym("MTActuatorOpen", ActuatorCall.self),
              let create = sym("MTActuationCreateFromDictionary", ActuationCreate.self),
              let actuate = sym("MTActuationActuate", ActuationPlay.self),
              let devices = list()?.takeRetainedValue() else { return nil }
        var found: CFTypeRef?
        for i in 0..<CFArrayGetCount(devices) where found == nil {
            guard let raw = CFArrayGetValueAtIndex(devices, i) else { continue }
            var id: UInt64 = 0
            if getID(UnsafeMutableRawPointer(mutating: raw), &id) == 0,
               let r = make(id)?.takeRetainedValue(), open(r) == 0 { found = r }
        }
        guard let found else { return nil }
        ref = found
        self.create = create
        self.actuate = actuate
        close = sym("MTActuatorClose", ActuatorCall.self)
    }

    deinit { _ = close?(ref) }

    /// Tone strengths are scaled to add up to 1 and the level is capped at 1, so the motor is never driven past
    /// its normal maximum. Please keep it that way.
    func play(_ s: Step) {
        let sum = max(s.tones.reduce(0) { $0 + $1.amp }, 0.0001), ms = s.seconds * 1000
        let shape: [String: Any] = [
            "BaseWaveform": ["Type": "Gaussian", "Amplitude": 0.0, "DurationMS": ms],
            "Tones": s.tones.map {
                ["Type": "Sine", "Amplitude": $0.amp / sum, "DurationMS": ms, "DelayMS": 0.0, "FrequencykHz": $0.hz / 1000] as [String: Any]
            },
        ]
        guard let act = create(shape as CFDictionary, 0) else { failed += 1; return }
        let err = actuate(act, Unmanaged.passUnretained(ref as AnyObject).toOpaque(), 0, Float(min(1, max(0, s.level))), 0)
        Unmanaged<AnyObject>.fromOpaque(act).release()
        if err == 0 { played += 1 } else { failed += 1 }
    }
}
