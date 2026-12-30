#!/usr/bin/env bash
# Build the JNI bridge directly from its MIT sources, without generating an APK.
set -euo pipefail
host=linux-x86_64
[[ "$OSTYPE" == darwin* ]] && host=darwin-x86_64
bin="$ANDROID_HOME/ndk/28.2.13676358/toolchains/llvm/prebuilt/$host/bin"
abi="$1"
case "$abi" in
  arm64-v8a) target=aarch64-linux-android ;;
  armeabi-v7a) target=armv7a-linux-androideabi ;;
  x86_64) target=x86_64-linux-android ;;
  *) echo "Invalid JNI helper ABI: $abi" >&2; exit 1 ;;
esac
"$bin/${target}21-clang++" -std=c++17 -O2 -DNDEBUG -shared -fPIC -static-libstdc++ \
  -Wl,--no-undefined -Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384 \
  -Wl,-soname,libmediakitandroidhelper.so -Wl,--exclude-libs,ALL \
  "$(dirname "$0")/native-lib.cpp" -llog -landroid -o "$2"
"$bin/llvm-strip" --strip-unneeded "$2"
