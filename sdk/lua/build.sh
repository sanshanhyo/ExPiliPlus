#!/bin/bash
# Build a standalone SDK for the current macOS architecture. Requires the
# project's normal pub package_config, Dart SDK and command line tools.
set -euo pipefail
cd "$(dirname "$0")/../.."
target="${1:?Provide an absolute, unused SDK destination}"
[[ "$target" == /* && ! -e "$target" && ! -L "$target" ]] || { echo "目标目录已存在或不是绝对路径" >&2; exit 1; }
parent="$(dirname "$target")"
mkdir -p "$parent"
tmp="$(mktemp -d "$parent/.yuri-sdk.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT
dart sdk/lua/generate.dart --check
mkdir "$tmp/bin"
dart compile exe sdk/lua/cli.dart -o "$tmp/bin/yuri-lua"
macos/Lua/build.sh "$tmp/Helpers/YuriLua" --test
cp -R sdk/lua/{api.json,types,API.md,GUIDE.md} "$tmp/"
dart_root="$(dart sdk/lua/verify.dart "$tmp")"
cp "$dart_root/LICENSE" "$tmp/LICENSE-Dart.txt"
sed -n '/^\* Copyright (C) /,/^\* SOFTWARE\./p' macos/Lua/vendor/lua.h | sed 's/^\* *//' > "$tmp/LICENSE-Lua.txt"
grep -q PUC-Rio "$tmp/LICENSE-Lua.txt"
"$tmp/bin/yuri-lua" api > "$tmp/api-check.json"
cmp "$tmp/api-check.json" "$tmp/api.json"
rm "$tmp/api-check.json"
[[ ! -e "$target" ]]
mv "$tmp" "$target"
