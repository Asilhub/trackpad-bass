#!/bin/sh
# Builds build/TrackpadBass.app for Apple Silicon and Intel.
set -e
cd "$(dirname "$0")"
APP=build/TrackpadBass.app
mkdir -p "$APP/Contents/MacOS"
for arch in arm64 x86_64; do
    swiftc -O -swift-version 5 -target "$arch-apple-macos14.2" Sources/*.swift -o "build/TrackpadBass-$arch"
done
lipo -create build/TrackpadBass-arm64 build/TrackpadBass-x86_64 -output "$APP/Contents/MacOS/TrackpadBass"
cp Info.plist "$APP/Contents/Info.plist"
codesign --force -s - "$APP"
echo "built $APP"
