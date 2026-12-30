# Android GIF-only native build licensing

This directory defines the licensing boundary for the Yuri Android
GIF-only libmpv build. The final native JARs must be produced by
`lib/scripts/build_android_gif_libmpv.sh` from the local recipe/ tree and
must not be replaced by the `encoders-gpl` flavor.

The recipe derives from the default flavor of [libmpv-android-video-build](https://github.com/bggRGjQaUbCoE/libmpv-android-video-build/tree/0bb77586769b9e882123197ef8dc940bae5de8b2). The local build uses the installed NDK and packages the JNI helper and mpv directly. It skips the legacy Flutter example project and its remote event-loop checkout. The historical compatibility patch only describes the existing JARs. Its only additional
FFmpeg selections are:

- `--enable-muxer=gif`
- `--enable-encoder=gif`

The Android JNI helper is built directly with NDK 28.2.13676358 from
[media-kit-android-helper](https://github.com/media-kit/media-kit-android-helper/tree/42054e5d479f39ccbb0ae604862e2bcaf59b74c2/app/src/main/cpp).
The original MIT license accompanies native-lib.cpp in recipe/buildscripts/helper.

The bundled media_kit event-loop library is rebuilt from the pinned source in
`third_party/android-media-kit-event-loop`, matching the Dart dependency lock.
Its MIT license is included in the native artifact inventory. Other JAR entries,
including the GIF-enabled libmpv library, are preserved by that rebuild step.

The build retains `--disable-gpl`, `--disable-nonfree`, and
`--enable-version3`. It does not enable x264, all encoders, or all muxers.
The upstream source license and every dependency license remain applicable to
the resulting native libraries.

The reproducible build output must contain:

- `source-license.txt`, copied from the pinned source tree;
- `licenses.txt`, listing the dependency license files used by the build;
- `licenses/`, containing those license files;
- `build-metadata.txt`, containing the source commit, patch hash, build
  command, and per-ABI artifact hashes;
- the corresponding source revision and `enable-gif.patch`.

The root Yuri project is distributed under GPLv3. This file is a
compliance guide for the native dependency boundary, not a relicensing of
upstream or dependency code. Before distributing a final APK, verify the
generated inventory and corresponding source against the exact JARs in that
APK.
