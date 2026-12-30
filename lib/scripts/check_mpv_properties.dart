// Native-only regression check. No Flutter engine, UI, media or audio output.
// Run after building macOS with the project's SDK from the repository root:
// F="$PWD/build/macos/Build/Products/Debug/Yuri.app/Contents/Frameworks"
// DYLD_FRAMEWORK_PATH="$F" dart lib/scripts/check_mpv_properties.dart
import 'dart:ffi';
import 'dart:io';

import 'package:media_kit/ffi/ffi.dart';
import 'package:media_kit/generated/libmpv/bindings.dart';
import 'package:media_kit/src/player/native/core/string_property.dart';

final class _TrackedAllocator implements Allocator {
  final live = <int>{};
  int allocated = 0;

  @override
  Pointer<T> allocate<T extends NativeType>(int byteCount, {int? alignment}) {
    final p = malloc.allocate<T>(byteCount, alignment: alignment);
    live.add(p.address);
    allocated++;
    return p;
  }

  @override
  void free(Pointer<NativeType> pointer) {
    if (!live.remove(pointer.address)) throw StateError('Invalid key release');
    malloc.free(pointer);
  }
}

void main() {
  final frameworks = Platform.environment['DYLD_FRAMEWORK_PATH']!
      .split(':')
      .first;
  final mpv = MPV(DynamicLibrary.open('$frameworks/Mpv.framework/Mpv'));
  final ctx = mpv.mpv_create();
  if (ctx == nullptr) throw StateError('mpv_create failed');
  final keys = _TrackedAllocator();
  try {
    using((arena) {
      const options = {
        'config': 'no',
        'idle': 'yes',
        'video': 'no',
        'audio': 'no',
        'vo': 'null',
        'ao': 'null',
        'terminal': 'no',
      };
      for (final entry in options.entries) {
        final result = mpv.mpv_set_option_string(
          ctx,
          entry.key.toNativeUtf8(allocator: arena),
          entry.value.toNativeUtf8(allocator: arena),
        );
        if (result < 0) throw StateError('Cannot set ${entry.key}');
      }
    });
    if (mpv.mpv_initialize(ctx) < 0) throw StateError('mpv_initialize failed');
    for (final key in [
      'volume',
      'hwdec-current',
      'width',
      'yuri-unknown-property',
    ]) {
      for (var i = 0; i < 1000; i++) {
        final value = readMpvStringProperty(mpv, ctx, key, allocator: keys);
        if (key == 'volume' && double.tryParse(value) == null ||
            key == 'yuri-unknown-property' && value.isNotEmpty) {
          throw StateError('Unexpected $key value "$value"');
        }
        if (keys.live.isNotEmpty) throw StateError('Unreleased key: $key');
      }
      stdout.writeln(
        '$key: allocated=${keys.allocated} outstanding=${keys.live.length}',
      );
    }
    if (keys.allocated != 4000) throw StateError('Allocation count mismatch');
  } finally {
    mpv.mpv_terminate_destroy(ctx);
    for (final address in keys.live) {
      malloc.free(Pointer<Void>.fromAddress(address));
    }
  }
}
