#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d "${TMPDIR:-/tmp}/yuri-lua-check.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT
packages/yuri_runtime_native/macos/build.sh "$tmp/YuriLua" --test
flutter test --no-pub --concurrency=1 --dart-define="YURI_LUA_TEST_HELPER=$tmp/YuriLua" \
    test/services/lua_runtime_test.dart "$@"
