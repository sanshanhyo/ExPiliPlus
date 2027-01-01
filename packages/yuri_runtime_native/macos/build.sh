#!/bin/bash
# Lua 5.5.1 (MIT). Embedded targets add deadline polls in lstrlib/ltablib.
# https://www.lua.org/ftp/lua-5.5.1.tar.gz
# SHA256 1c4b4068d67061f2a2231ad2b5422e77acea1487ea9890f6320af614f4373dce
# Omit the CLI, compiler CLI, full standard library loader, OS, IO, dynamic
# loading, coroutine and debugger. The license is embedded in the helper.
set -euo pipefail
cd "$(dirname "$0")"
out="${1:?Expected absolute output path}"
[[ "$out" == /* ]]
mkdir -p "$(dirname "$out")"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/yuri-lua.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT
sed -n '/^\* Copyright (C) /,/^\* SOFTWARE\./p' ../vendor/lua.h | sed 's/^\* *//' > "$tmp/LICENSE"
cmp ../LICENSE-Lua.txt "$tmp/LICENSE"
sources=()
while read -r name; do
  sources+=("../vendor/$name")
done < ../sources.txt
xcrun --sdk macosx clang -arch arm64 -arch x86_64 -mmacosx-version-min=12.0 \
  -Oz -DNDEBUG -fvisibility=hidden -I../vendor -std=gnu11 -framework Foundation \
  -Wl,-dead_strip -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __lua_license \
  -Xlinker "$tmp/LICENSE" Runner.m "${sources[@]}" -o "$tmp/YuriLua"
strip -x "$tmp/YuriLua"
if [[ "${2:-}" == '--test' ]]; then
  # A standalone command-line test has no sandboxed parent to inherit from.
  codesign --force --sign - "$tmp/YuriLua"
else
  codesign --force --sign "${2:--}" --timestamp=none --entitlements YuriLua.entitlements "$tmp/YuriLua"
fi
codesign --verify --strict "$tmp/YuriLua"
mv -f "$tmp/YuriLua" "$out"
