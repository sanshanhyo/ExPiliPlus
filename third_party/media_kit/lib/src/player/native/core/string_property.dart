// Part of Yuri's local media_kit patch. See LICENSE for the MIT license.

import 'dart:ffi';

import 'package:media_kit/ffi/ffi.dart';
import 'package:media_kit/generated/libmpv/bindings.dart';

/// The caller owns the UTF-8 key, while libmpv owns the returned string.
String readMpvStringProperty(
  MPV mpv,
  Pointer<mpv_handle> ctx,
  String property, {
  Allocator allocator = malloc,
}) {
  final name = property.toNativeUtf8(allocator: allocator);
  try {
    final value = mpv.mpv_get_property_string(ctx, name);
    if (value == nullptr) return '';
    try {
      return value.toDartString();
    } finally {
      mpv.mpv_free(value.cast());
    }
  } finally {
    allocator.free(name);
  }
}
