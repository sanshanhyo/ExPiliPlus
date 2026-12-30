#!/usr/bin/env bash

set -euo pipefail

readonly RECIPE="third_party/android-gif-libmpv/recipe"
readonly SOURCE_COMMIT="0bb77586769b9e882123197ef8dc940bae5de8b2"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUTPUT_DIR="${1:-$ROOT_DIR/build/android-gif-libmpv}"
if [[ "$OUTPUT_DIR" != /* ]]; then
  OUTPUT_DIR="$ROOT_DIR/$OUTPUT_DIR"
fi
export ANDROID_HOME="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
NDK="$ANDROID_HOME/ndk/28.2.13676358"
test -f "$NDK/source.properties" || { echo "Android NDK required at $NDK" >&2; exit 1; }
RUN_ROOT="$(mktemp -d "${RUNNER_TEMP:-/tmp}/yuri-android-gif.XXXXXX")"
trap 'rm -rf "$RUN_ROOT"' EXIT
SOURCE_DIR="$RUN_ROOT/libmpv-android-video-build"

mkdir -p "$OUTPUT_DIR"
rm -f "$OUTPUT_DIR"/*.jar "$OUTPUT_DIR"/build-metadata.txt \
  "$OUTPUT_DIR"/build.log "$OUTPUT_DIR"/licenses.txt \
  "$OUTPUT_DIR"/source-license.txt
rm -rf "$OUTPUT_DIR/licenses"

exec > >(tee "$OUTPUT_DIR/build.log") 2>&1

echo "source_recipe=$RECIPE"
echo "source_commit=$SOURCE_COMMIT"
cp -R "$ROOT_DIR/$RECIPE" "$SOURCE_DIR"
cd "$SOURCE_DIR"
git apply "$ROOT_DIR/third_party/android-gif-libmpv/enable-gif.patch"
cd buildscripts
mkdir -p sdk/bin
curl --fail --location --retry 3 \
  https://raw.githubusercontent.com/FFmpeg/gas-preprocessor/ac1836309c2e77023c228b7184485597286289d3/gas-preprocessor.pl \
  -o sdk/bin/gas-preprocessor.pl
echo '7124d70cdecba7c5612f9a71fbf3f28514dd9c2ca3022f58ad793f88bb925fcf  sdk/bin/gas-preprocessor.pl' | shasum -a 256 -c -
chmod +x sdk/bin/gas-preprocessor.pl
echo "build_phase=bundle_default_start"
./bundle_default.sh
echo "build_phase=bundle_default_complete"

for abi in arm64-v8a armeabi-v7a x86_64; do
  test -s "$SOURCE_DIR/output/default-${abi}.jar"
done

gif_config_files=("$SOURCE_DIR"/buildscripts/deps/ffmpeg/_build-*/ffbuild/config.mak)
gif_encoder_config=""
gif_muxer_config=""
for config_file in "${gif_config_files[@]}"; do
  [ -f "$config_file" ] || continue
  if grep -qE 'CONFIG_GIF_ENCODER[[:space:]]*=[[:space:]]*(1|yes)' "$config_file"; then
    gif_encoder_config="${config_file#"$SOURCE_DIR/"}"
  fi
  if grep -qE 'CONFIG_GIF_MUXER[[:space:]]*=[[:space:]]*(1|yes)' "$config_file"; then
    gif_muxer_config="${config_file#"$SOURCE_DIR/"}"
  fi
done
test -n "$gif_encoder_config"
test -n "$gif_muxer_config"
echo "build_phase=gif_config_verified encoder=$gif_encoder_config muxer=$gif_muxer_config"

mkdir -p "$OUTPUT_DIR"
for abi in arm64-v8a armeabi-v7a x86_64; do
  artifact="default-${abi}.jar"
  test -s "$SOURCE_DIR/output/$artifact"
  symbols_file="$RUN_ROOT/${artifact}.strings"
  unzip -p "$SOURCE_DIR/output/$artifact" "lib/$abi/libmpv.so" | strings > "$symbols_file"
  grep -F 'ff_gif_encoder' "$symbols_file" >/dev/null
  grep -F 'ff_gif_muxer' "$symbols_file" >/dev/null
  if grep -Ei 'ff_libx264|--enable-libx264|libx264-lossless' "$symbols_file" >/dev/null; then
    echo "GIF-only artifact contains x264 symbols: $artifact" >&2
    exit 1
  fi
  echo "artifact_symbols_verified=$artifact"
  cp "$SOURCE_DIR/output/$artifact" "$OUTPUT_DIR/$artifact"
done

mkdir -p "$OUTPUT_DIR/licenses"
{
  source_license="$SOURCE_DIR/LICENSE"
  if [ -f "$source_license" ]; then
    cp "$source_license" "$OUTPUT_DIR/source-license.txt"
    cp "$source_license" "$OUTPUT_DIR/licenses/libmpv-android-video-build-LICENSE"
    echo "LICENSE"
  fi
  while IFS= read -r -d '' license_file; do
    relative_path="${license_file#"$SOURCE_DIR/"}"
    destination="$OUTPUT_DIR/licenses/$relative_path"
    mkdir -p "$(dirname "$destination")"
    cp "$license_file" "$destination"
    echo "$relative_path"
  done < <(
    find "$SOURCE_DIR/buildscripts/deps" "$SOURCE_DIR/buildscripts/helper" -type f \
      \( -iname 'LICENSE*' -o -iname 'COPYING*' \) -print0 | sort -z
  )
} > "$OUTPUT_DIR/licenses.txt"

{
  echo "source_recipe=$RECIPE"
  echo "source_commit=$SOURCE_COMMIT"
  for checkout in "$SOURCE_DIR"/buildscripts/deps/*; do
    if [ -d "$checkout/.git" ]; then
      echo "dependency_${checkout##*/}=$(git -C "$checkout" rev-parse HEAD)"
    fi
  done
  echo "patch_sha256=$(shasum -a 256 "$ROOT_DIR/third_party/android-gif-libmpv/enable-gif.patch" | awk '{print $1}')"
  echo "ffmpeg_config_gif_encoder=$gif_encoder_config"
  echo "ffmpeg_config_gif_muxer=$gif_muxer_config"
  echo "build_command=buildscripts/bundle_default.sh"
  echo "gif_only=true"
  echo "gif_encoder=enabled"
  echo "gif_muxer=enabled"
  echo "gpl_encoder_set=disabled"
  echo "x264=disabled"
  echo "license_inventory=licenses.txt"
  echo "source_license=source-license.txt"
  echo "artifacts="
  for abi in arm64-v8a armeabi-v7a x86_64; do
    artifact="default-${abi}.jar"
    printf '%s %s %s bytes\n' \
      "$artifact" \
      "$(shasum -a 256 "$OUTPUT_DIR/$artifact" | awk '{print $1}')" \
      "$(wc -c < "$OUTPUT_DIR/$artifact" | tr -d ' ')"
  done
} > "$OUTPUT_DIR/build-metadata.txt"

python3 "$ROOT_DIR/lib/scripts/android_media_kit_native.py" \
  --artifacts "$OUTPUT_DIR" --rebuild \
  --ndk "$NDK"

echo "Android GIF libmpv artifacts written to $OUTPUT_DIR"
