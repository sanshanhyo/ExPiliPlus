#!/bin/bash
# Offline, package-only backend checks. No Flutter application is required.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d "${TMPDIR:-/tmp}/yuri-native-check.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT
case "$(uname -s)" in
  Darwin)
    macos/build.sh "$tmp/YuriLua" --test
    dart -DYURI_LUA_TEST_HELPER="$tmp/YuriLua" tool/check.dart
    library=libyuri_lua.dylib
    ;;
  Linux) library=libyuri_lua.so ;;
  *) echo "Use the Windows DLL verification job for MSVC." >&2; exit 1 ;;
esac
cmake -S native -B "$tmp/ffi" -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build "$tmp/ffi" --parallel 2
dart -DYURI_LUA_TEST_LIBRARY="$tmp/ffi/$library" tool/check.dart
