#!/usr/bin/env bash
# Run with the project's Flutter SDK after building the macOS app.
set -euo pipefail
cd "$(dirname "$0")/.."
frameworks="${1:-$PWD/build/macos/Build/Products/Debug/Yuri.app/Contents/Frameworks}"
frameworks="$(cd "$frameworks" && pwd -P)"
test -f "$frameworks/Mpv.framework/Mpv"
test -f "$frameworks/media_kit_native_event_loop.framework/media_kit_native_event_loop"
work="$(mktemp -d "${TMPDIR:-/tmp}/yuri-mpv.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
for width in 320 480; do
  ffmpeg -nostdin -loglevel error -f lavfi -i "testsrc2=size=${width}x240:rate=24" \
    -t 3 -an -c:v libx264 -threads 1 -preset ultrafast -g 6 "$work/$width.mp4"
done
export DYLD_FRAMEWORK_PATH="$frameworks${DYLD_FRAMEWORK_PATH:+:$DYLD_FRAMEWORK_PATH}"
export LIBMPV_LIBRARY_PATH="$frameworks/Mpv.framework/Mpv"
export YURI_PLAYBACK_FIXTURES="$work"
sdk="${FLUTTER_ROOT:-$(cd "$(dirname "$(command -v flutter)")/.." && pwd -P)}"
"$sdk/bin/cache/dart-sdk/bin/dart" "$sdk/bin/cache/flutter_tools.snapshot" test --no-pub -j 1 -r expanded tool/macos_playback_stress.dart
