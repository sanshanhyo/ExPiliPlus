import 'dart:ffi';
import 'dart:typed_data';

import 'package:media_kit/ffi/ffi.dart';
import 'package:media_kit/generated/libmpv/bindings.dart' as mpv;
import 'package:media_kit/media_kit.dart' show NativePlayer;

typedef LuaFrame = ({int width, int height, Uint8List rgba});

/// Same video-only snapshot and player lock as native media_kit screenshot().
/// Read only 1024 pixel locations before freeing mpv's native frame. Do not
/// allocate a second full-resolution buffer or upload it to Flutter's GPU.
Future<LuaFrame?> probeLuaFrame(NativePlayer player, bool Function() active) =>
    player.lock.synchronized(() {
      if (!active()) return null;
      player.throwIfDisposed();
      return readLuaFrame(NativePlayer.mpv, Pointer.fromAddress(player.handle));
    });

LuaFrame? readLuaFrame(mpv.MPV api, Pointer<mpv.mpv_handle> handle) {
  final args = calloc<Pointer<Uint8>>(3);
  args[0] = 'screenshot-raw'.toNativeUtf8();
  args[1] = 'video'.toNativeUtf8();
  final result = calloc<mpv.mpv_node>();
  try {
    if (api.mpv_command_ret(handle, args, result) < 0 ||
        result.ref.format != mpv.mpv_format.MPV_FORMAT_NODE_MAP) {
      return null;
    }
    final fields = result.ref.u.list.ref;
    int w = 0, h = 0, stride = 0;
    Uint8List? bytes;
    String? format;
    for (int i = 0; i < fields.num; i++) {
      final key = fields.keys[i].toDartString();
      final val = fields.values[i];
      if (val.format == mpv.mpv_format.MPV_FORMAT_INT64) {
        switch (key) {
          case 'w':
            w = val.u.int64;
          case 'h':
            h = val.u.int64;
          case 'stride':
            stride = val.u.int64;
        }
      } else if (key == 'data' &&
          val.format == mpv.mpv_format.MPV_FORMAT_BYTE_ARRAY) {
        final array = val.u.ba.ref;
        if (array.data == nullptr || array.size > 64 * 1024 * 1024) return null;
        bytes = array.data.cast<Uint8>().asTypedList(array.size);
      } else if (key == 'format' &&
          val.format == mpv.mpv_format.MPV_FORMAT_STRING) {
        format = val.u.string.toDartString();
      }
    }
    if (w <= 0 ||
        h <= 0 ||
        w > 4096 ||
        h > 4096 ||
        w * h > 4096 * 2160 ||
        bytes == null ||
        stride < w * 4 ||
        bytes.length < (h - 1) * stride + w * 4 ||
        !const {'bgr0', 'bgra', 'rgb0', 'rgba'}.contains(format)) {
      return null;
    }
    final blue = format!.startsWith('b') ? 0 : 2;
    final rgba = Uint8List(4096);
    for (int y = 0; y < 32; y++) {
      final row = ((2 * y + 1) * h ~/ 64) * stride;
      for (int x = 0; x < 32; x++) {
        final i = row + (2 * x + 1) * w ~/ 64 * 4;
        final j = (y * 32 + x) * 4;
        rgba[j] = bytes[i + 2 - blue];
        rgba[j + 1] = bytes[i + 1];
        rgba[j + 2] = bytes[i + blue];
        rgba[j + 3] = 255;
      }
    }
    return (width: w, height: h, rgba: rgba);
  } finally {
    api.mpv_free_node_contents(result);
    calloc
      ..free(result)
      ..free(args[0])
      ..free(args[1])
      ..free(args);
  }
}
