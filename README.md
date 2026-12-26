# TrackpadBass

Feel the bass of your music through your MacBook's trackpad.

A Force Touch trackpad has a small haptic motor under the glass. TrackpadBass listens to whatever your Mac is
playing (Spotify, YouTube, anything), picks out the bass, and plays it on that motor in real time.

It won't replace a subwoofer. Below about 100 Hz the motor is barely audible, so deep bass is something you
feel under your hand, while kicks come through as soft thumps you can hear.

## Try it

You need a Mac with a Force Touch trackpad, macOS 14.2 or later, and Xcode or the Command Line Tools
(`xcode-select --install`).

```sh
./build.sh
open build/TrackpadBass.app
```

macOS asks for permission to capture system audio the first time. Then play something with a strong bass line,
put the Mac on a table and rest your hand next to the trackpad. The speaker icon in the menu bar has the on/off
switch and the strength slider.

To hear the motor alone, with no music and no permission:

```sh
build/TrackpadBass.app/Contents/MacOS/TrackpadBass --demo
```

## How it works

```text
system audio ──▶ low-pass ──▶ kick or note? ──▶ tones ──▶ haptic motor
 Core Audio       150 Hz        last 50 ms                MultitouchSupport
```

- **Kicks** become a fast pitch dive, from 900 Hz towards 120 Hz.
- **Bass notes** are played at their own pitch plus two harmonics, which help the ear fill in the low note the
  motor can't produce.
- **Quiet parts stay quiet.** Strength follows the bass level of the song. The Mac's volume doesn't change it;
  the slider does.

| File | What it does |
|---|---|
| `Sources/SystemAudio.swift` | Captures system audio |
| `Sources/Analyzer.swift` | Finds kicks and notes, and chooses what the motor plays |
| `Sources/Motor.swift` | Drives the haptic motor |
| `Sources/Engine.swift` | The real-time loop |
| `Sources/App.swift` | The menu bar app |
| `Sources/SelfCheck.swift` | Tests on synthetic signals |

## Good to know

- **Privacy:** audio is analysed in memory. Nothing is recorded, and the app makes no network connections.
- **Motor safety:** the motor is never driven past its normal maximum strength. It is built for short taps
  though, and nobody has tested what hours of continuous use do to it. Use it at your own risk.
- **Private API:** MultitouchSupport is undocumented, so a macOS update could break this.
- **Rebuilding:** builds are signed locally, so macOS may ask for the audio permission again after each one.
- **Tested on:** a MacBook Air M2 (Mac14,2) with macOS 27. The Intel build compiles but has not been tried on a
  real Mac.

## Controlling it from another app

Post a distributed notification named `io.github.trackpad-bass.set` whose object is `"<strength 0…1>|<on 0/1>"`,
for example `"0.65|1"`. TrackpadBass answers with `io.github.trackpad-bass.state` in the same format.

## Contributing

Issues and pull requests are welcome. Some places to start:

- reports from other MacBooks and Magic Trackpads: does it work, and how does it feel?
- lower latency
- better kick detection on real songs
- tuning the tones for each trackpad model
- a signed, notarized release

Run `build/TrackpadBass.app/Contents/MacOS/TrackpadBass --check` before opening a pull request. Changes must keep
the motor within its normal maximum strength.

## Credits

The way the motor is driven comes from [nospeaker](https://github.com/os6/nospeaker) by Cody Collier (MIT).

[MIT license](LICENSE)
