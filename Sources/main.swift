// TrackpadBass: plays the bass of whatever your Mac is playing on the trackpad's haptic motor.
//
//   TrackpadBass.app           the menu bar app
//   TrackpadBass --check       tests the analysis on synthetic signals (doesn't use the motor)
//   TrackpadBass --demo        plays a 4 second beat on the motor (needs no permission)

import AppKit

switch CommandLine.arguments.dropFirst().first {
case "--check":
    exit(selfCheck() ? 0 : 1)
case "--demo":
    guard let motor = Motor() else { print("No Force Touch trackpad found."); exit(1) }
    let rate = 48000.0, x = beat(seconds: 4, rate: rate, bass: 55, kicks: true, vocal: false), end = seconds() + 4
    drive(motor, rate: rate, gain: { 1 }, running: { seconds() < end }) { n, t in slice(x, n, Int(t * rate)) }
    print("motor: \(motor.played) sounds accepted, \(motor.failed) failed")
    exit(motor.failed == 0 && motor.played > 0 ? 0 : 1)
default:
    let app = NSApplication.shared, delegate = App()
    app.setActivationPolicy(.accessory)
    app.delegate = delegate
    app.run()
}
