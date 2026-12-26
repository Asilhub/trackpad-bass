import CoreAudio
import Foundation

// MARK: - System audio (Core Audio tap)

struct TapError: Error { let what: String; let code: OSStatus }

final class SystemAudio {
    private(set) var rate = 48000.0
    private var tap = AudioObjectID(kAudioObjectUnknown), device = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?
    private let size = 16384
    private let ring: UnsafeMutablePointer<Float>
    private var written = 0
    private var heard = false
    private let lock: UnsafeMutablePointer<os_unfair_lock>

    init() throws {
        ring = .allocate(capacity: size); ring.initialize(repeating: 0, count: size)
        lock = .allocate(capacity: 1); lock.initialize(to: os_unfair_lock())
        let about = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        about.name = "TrackpadBass"
        about.isPrivate = true
        about.muteBehavior = .unmuted
        try check(AudioHardwareCreateProcessTap(about, &tap), "tap")

        var format = AudioStreamBasicDescription()
        var bytes = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var addr = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat, mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        try check(AudioObjectGetPropertyData(tap, &addr, 0, nil, &bytes, &format), "format")
        rate = format.mSampleRate

        // The tap only, with no real device added, so a microphone can never be captured.
        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "TrackpadBass", kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true, kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: about.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]],
        ]
        try check(AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &device), "aggregate")

        var filter = LowPass(rate: rate)
        let ring = ring, size = size, lock = lock
        try check(AudioDeviceCreateIOProcIDWithBlock(&proc, device, nil) { [unowned self] _, input, _, _, _ in
            let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            guard let first = buffers.first, let data = first.mData?.assumingMemoryBound(to: Float.self) else { return }
            let ch = max(1, Int(first.mNumberChannels)), frames = Int(first.mDataByteSize) / 4 / ch
            os_unfair_lock_lock(lock)
            for i in 0..<frames {
                var s: Float = 0
                for c in 0..<ch { s += data[i * ch + c] }
                if s != 0 { heard = true }
                ring[written % size] = Float(filter.run(Double(s) / Double(ch)))
                written += 1
            }
            os_unfair_lock_unlock(lock)
        }, "ioproc")
        try check(AudioDeviceStart(device, proc), "start")
    }

    private func check(_ code: OSStatus, _ what: String) throws {
        if code != noErr { throw TapError(what: what, code: code) }
    }

    func latest(_ n: Int) -> [Float] {
        os_unfair_lock_lock(lock); defer { os_unfair_lock_unlock(lock) }
        guard written >= n else { return [Float](repeating: 0, count: n) }
        return (written - n..<written).map { ring[$0 % size] }
    }
    /// Frames received, and whether any was not silent (without permission, macOS delivers only silence).
    var status: (frames: Int, heard: Bool) {
        os_unfair_lock_lock(lock); defer { os_unfair_lock_unlock(lock) }
        return (written, heard)
    }

    deinit {
        if let proc { AudioDeviceStop(device, proc); AudioDeviceDestroyIOProcID(device, proc) }
        if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device) }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        ring.deallocate(); lock.deallocate()
    }
}
