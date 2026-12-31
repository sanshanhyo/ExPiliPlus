// ignore_for_file: implementation_imports
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:media_kit/ffi/ffi.dart';
import 'package:media_kit/generated/libmpv/bindings.dart' as mpv;
import 'package:media_kit/src/player/native/core/native_library.dart';
import 'package:path/path.dart' as path;
import 'package:yuri/services/lua/lua_audio.dart';
import 'package:yuri/utils/path_utils.dart';

/// Uses a short-lived decoder, never changes the foreground player's af,
/// volume, pause or position. The source is a matching host-owned download,
/// never a script-supplied URI. No parallel network fetch or microphone use.
Future<Map<String, Object?>?> probeLuaAudio(String source, int startMs) {
  final library = NativeLibrary.path;
  final root = downloadPath;
  return Isolate.run(() => decodeLocalProbe(library, root, source, startMs));
}

/// For a worker isolate only. Optional PCM output is not built into every mpv.
Map<String, Object?>? decodeLocalProbe(
  String library,
  String root,
  String source,
  int startMs,
) {
  if (startMs < 0 ||
      !path.isAbsolute(source) ||
      !path.isAbsolute(root) ||
      !const {
        PathUtils.audioNameType2,
        PathUtils.videoNameType1,
      }.contains(path.basename(source)) ||
      !path.isWithin(root, source)) {
    return null;
  }
  final file = File(source);
  final resolved = file.resolveSymbolicLinksSync();
  if (!path.isWithin(Directory(root).resolveSymbolicLinksSync(), resolved) ||
      FileSystemEntity.typeSync(resolved) != FileSystemEntityType.file) {
    return null;
  }
  final head = File(resolved).openSync();
  try {
    final header = head.readSync(12);
    if (header.length != 12 || String.fromCharCodes(header, 4, 8) != 'ftyp') {
      return null;
    }
  } finally {
    head.closeSync();
  }
  final api = mpv.MPV(DynamicLibrary.open(library));
  final temp = Directory.systemTemp.createTempSync('yuri-probe-');
  try {
    final dest = File(path.join(temp.path, 'sample.pcm'));
    final ctx = api.mpv_create();
    if (ctx == nullptr) return null;
    try {
      final config = {
        'config': 'no',
        'terminal': 'no',
        'video': 'no',
        'sub': 'no',
        'audio-file-auto': 'no',
        'sub-auto': 'no',
        'idle': 'yes',
        'ao': 'pcm',
        'ao-pcm-waveheader': 'no',
        'ao-pcm-file': dest.path,
        'audio-format': 's16',
        'audio-samplerate': '16000',
        'audio-channels': 'mono',
        'start': (startMs / 1000).toStringAsFixed(3),
        'length': '0.500',
        'demuxer': 'lavf',
        'demuxer-lavf-format': 'mov',
        'demuxer-lavf-o': 'protocol_whitelist=file,enable_drefs=0',
      };
      for (final e in config.entries) {
        final key = e.key.toNativeUtf8(), val = e.value.toNativeUtf8();
        try {
          if (api.mpv_set_option_string(ctx, key, val) < 0) return null;
        } finally {
          calloc
            ..free(key)
            ..free(val);
        }
      }
      if (api.mpv_initialize(ctx) < 0) return null;
      final cmd = calloc<Pointer<Uint8>>(3);
      cmd[0] = 'loadfile'.toNativeUtf8();
      cmd[1] = resolved.toNativeUtf8();
      try {
        if (api.mpv_command(ctx, cmd) < 0) return null;
      } finally {
        calloc
          ..free(cmd[0])
          ..free(cmd[1])
          ..free(cmd);
      }
      final timer = Stopwatch()..start();
      while (true) {
        if (timer.elapsedMilliseconds > 1500) return null;
        final event = api.mpv_wait_event(ctx, .03).ref;
        if (event.event_id == mpv.mpv_event_id.MPV_EVENT_SHUTDOWN) return null;
        if (event.event_id == mpv.mpv_event_id.MPV_EVENT_END_FILE) {
          if (event.data == nullptr ||
              event.data.cast<mpv.mpv_event_end_file>().ref.reason !=
                  mpv.mpv_end_file_reason.MPV_END_FILE_REASON_EOF) {
            return null;
          }
          break;
        }
      }
    } finally {
      api.mpv_terminate_destroy(ctx);
    }
    if (!dest.existsSync() || dest.lengthSync() > 32768) return null;
    return analyzeLuaPcm(dest.readAsBytesSync(), startMs);
  } finally {
    temp.deleteSync(recursive: true);
  }
}
