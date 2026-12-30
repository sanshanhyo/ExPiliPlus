# Local native player patches

The package is vendored from `My-Responsitories/media-kit`, commit
`73771ec38176be2d984a3049c28177bce23b54a0`. The upstream MIT license is
included in `LICENSE`.

Android native destruction runs serially in a Dart worker isolate after the
existing event-loop and surface cleanup. A player submits its handle once.
Native destruction is scheduled five seconds after cleanup. The public dispose
future completes after stopping playback, closing resources and scheduling that
task. Repeated Android dispose calls for one player share the same future.

A pending destruction retains ownership until the native call returns. The
warning measures ten seconds of wall-clock time from queue submission,
including queue wait. It reports unfinished cleanup without cancelling or
retrying the handle. Worker failures reach the caller's error zone and allow
the queue to continue. A native call that stays blocked retains its handle and
keeps later destruction tasks queued, with their own pending warnings.

Local runtime changes are limited to

- `lib/src/player/native/core/android_native_disposer.dart`
- `lib/src/player/native/core/string_property.dart`
- `lib/src/player/native/player/real.dart`

The source commit must match `third_party/android-media-kit-event-loop`.
When updating this dependency, review the local disposal patch alongside the
upstream changes and rebuild the Android event-loop libraries.

Run the FFI regression check from the repository root after `flutter pub get`

```sh
dart run lib/scripts/check_android_native_disposer.dart
```

This macOS/Linux check compiles a temporary blocking C library. It verifies
that the UI ticker continues, disposal calls execute serially, duplicate pending
submissions share one future and one native call, every task completes, and an
observable worker failure allows subsequent tasks to proceed.

## Native property ownership

All native platforms now release the property key even when libmpv returns
null. The returned string is also released if UTF-8 conversion fails. Property
values, including the empty string on failure, are unchanged. The macOS check
in `lib/scripts/check_mpv_properties.dart` uses the built app's Mpv framework
with audio and video disabled.
