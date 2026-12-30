#!/usr/bin/env bash
set -euo pipefail

./include/download-deps.sh
for patch in patches/*/*.patch; do
  dependency="${patch#patches/}"
  git -C "deps/${dependency%%/*}" apply "$PWD/$patch"
done

cp flavors/default.sh scripts/ffmpeg.sh
./build.sh
# Build the event-loop shim separately from the same local sources used by
# Yuri's Android validation. No generated Flutter example or remote fork.
mkdir -p ../output
for abi in arm64-v8a armeabi-v7a x86_64; do
  folder="lib/$abi"
  mkdir -p "$folder"
  ./helper/build.sh "$abi" "$folder/libmediakitandroidhelper.so"
  test -s "$folder/libmediakitandroidhelper.so"
  cp -L "prefix/$abi/lib/libmpv.so" "$folder/libmpv.so"
  zip -q -r "../output/default-$abi.jar" "$folder"
done
