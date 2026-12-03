# Android media_kit event loop

The three files in `src/` are copied unchanged from
[`My-Responsitories/media-kit`, commit 73771ec](https://github.com/My-Responsitories/media-kit/tree/73771ec38176be2d984a3049c28177bce23b54a0/media_kit_native_event_loop/src).
`SOURCE_COMMIT` must match the native-event-loop Git ref in `pubspec.lock` and
the media_kit Git ref or `third_party/media_kit/SOURCE_COMMIT` for a local override.
The MIT license is included here and in the native artifact inventory.

The local `src/include/client.h` supplies the opaque `mpv_handle` declaration
used by the callback. The shim calls Dart's supplied function pointer and libc.
It needs no libmpv API calls or shared C++ runtime.

Rebuild only the event-loop library in all three existing GIF JARs with

```sh
python3 lib/scripts/android_media_kit_native.py --rebuild \
  --ndk "$ANDROID_HOME/ndk/28.2.13676358"
```

The script pins NDK 28.2.13676358, targets Android API 21, and aligns ELF load
segments to 16 KiB. It preserves every other JAR entry byte for byte and updates
the artifact hashes. The full GIF libmpv build invokes this step too.

Check JARs and final APKs with

```sh
python3 lib/scripts/android_media_kit_native.py \
  --apk build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

Validation reads exported ELF dynamic symbols for both Dart FFI entry points,
checks the ABI, and checks that libmpv still contains the GIF encoder and muxer.
The Android plugin also rejects JARs missing either event-loop entry point.
When updating media_kit, copy the matching upstream source and license, update
`SOURCE_COMMIT`, rebuild, and review the source and artifact changes together.
