import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/painting.dart' show HSLColor;
import 'package:characters/characters.dart' show StringCharacters;
import 'package:yuri/utils/cache_manager.dart';
import 'package:yuri/utils/image_utils.dart';
import 'package:yuri_runtime/lua_audio.dart';
import 'package:yuri_runtime/lua_compute.dart';
import 'package:yuri_runtime/lua_invocation.dart';
import 'package:yuri/extensions/bridge/lua_media_contract.dart';

part 'lua_compute.dart';

typedef _Sources = ({String? avatar, String? cover, List<String> images});
typedef _Key = ({String id, String scope});

/// Only native model adapters attach URLs, and only to the in-memory object.
/// Neither JSON serialization, diagnostics, nor other subscribers see them.
abstract final class LuaMedia {
  static final _links = Expando<_Sources>();
  static final _handles = <_Key, String>{};
  static final _samples = <_Key, _Sample>{};
  static final _working = <_Key, Future<_Sample?>>{};
  static bool _picking = false;
  static final _cdn = RegExp(r'(^|\.)hdslb\.com$|(^|\.)biliimg\.com$');

  static void forget(String scope) {
    _handles.removeWhere((key, _) => key.scope == scope);
    _samples.removeWhere((key, _) => key.scope == scope);
  }

  static T link<T extends Map>(
    T value, {
    String? avatar,
    String? cover,
    Iterable<String?>? images,
  }) {
    if (avatar != null || cover != null || images != null) {
      _links[value] = (
        avatar: avatar,
        cover: cover,
        images:
            images
                ?.whereType<String>()
                .take(luaMediaLimits['maxContentImages']!)
                .toList() ??
            const [],
      );
    }
    return value;
  }

  static String _id(String scope, String key) => sha256
      .convert(utf8.encode('$scope\u0000$key'))
      .toString()
      .substring(0, 32);

  static Map<String, String>? _ref(String scope, String kind, String? input) {
    if (input == null || input.isEmpty || input.length > 2048) return null;
    final u = Uri.tryParse(input.startsWith('//') ? 'https:$input' : input);
    if (u == null ||
        u.userInfo.isNotEmpty ||
        u.hasPort ||
        !{'http', 'https'}.contains(u.scheme) ||
        !_cdn.hasMatch(u.host) ||
        u.path.isEmpty) {
      return null;
    }
    // CDN host, resize suffixes, tokens and query strings are not identities.
    final path = u.path.split('@').first;
    if (path.length <= 1) return null;
    final id = _id(scope, 'cdn:$path');
    final key = (scope: scope, id: id);
    _handles.remove(key);
    _handles[key] = u.replace(scheme: 'https').toString();
    while (_handles.length > luaMediaLimits['maxResourceHandles']!) {
      _handles.remove(_handles.keys.first);
    }
    return {'id': id, 'kind': kind};
  }

  /// This projection issues opaque handles synchronously. No URL access,
  /// filesystem probes or image decoding occur in the normal content path.
  static Map<String, Object?> project(
    Map<String, Object?> raw, {
    required String scope,
    required Iterable<String> permissions,
    List<String> fields = const [],
  }) {
    if (!permissions.contains('media.read')) return raw;
    Map<String, Object?> visit(Map data, int depth) {
      final result = Map<String, Object?>.of(data.cast<String, Object?>());
      bool wants(String field) =>
          depth != 0 || fields.isEmpty || fields.contains(field);
      final links = _links[data];
      if (links != null) {
        if (wants('avatar') && links.avatar != null) {
          if (_ref(scope, 'avatar', links.avatar) case final ref?) {
            result['avatar'] = ref;
          }
        }
        if (wants('cover') && links.cover != null) {
          if (_ref(scope, 'cover', links.cover) case final ref?) {
            result['cover'] = ref;
          }
        }
        if (wants('images') && links.images.isNotEmpty) {
          final refs = [
            for (final url in links.images) ?_ref(scope, 'image', url),
          ];
          if (refs.isNotEmpty) result['images'] = refs;
        }
      }
      if (depth < 2) {
        for (final f in const ['author', 'owner', 'resource', 'parent']) {
          if (!wants(f)) continue;
          final child = data[f];
          if (child is Map) {
            result[f] =
                f == 'owner' &&
                    identical(child, data['author']) &&
                    wants('author')
                ? result['author']
                : visit(child, depth + 1);
          }
        }
      }
      return result;
    }

    return visit(raw, 0);
  }

  // Cache lookup only. Do not use getSingleFile/getFileStream (network).
  static Future<Uint8List?> _cachedBytes(String url) async {
    String? thumb;
    try {
      thumb = ImageUtils.thumbnailUrl(url);
    } on Object {
      /* Startup */
    }
    for (final key in {?thumb, url}) {
      final hit = await CacheManager.manager.getFileFromCache(key);
      if (hit == null || hit.originalUrl != key) continue;
      final limit = luaMediaLimits['maxImageBytes']!;
      if (await hit.file.length() > limit) continue;
      return _read(hit.file.openRead());
    }
    return null;
  }

  static final _cdnOrigins = RegExp(r'^i[0-9]\.hdslb\.com$');
  static final _publicPath = RegExp(
    r'^/bfs/(?:face|archive|album|new_dyn|live|space|bangumi|article|garb)/[a-zA-Z0-9_/-]{1,192}\.(?:jpg|jpeg|png|webp|gif|avif)$',
  );

  // The only possible network request is reconstructed from a native model.
  // Do not forward query parameters, original host, headers, auth or cookies.
  static Uri? _thumbnail(String raw) {
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.hasPort ||
        uri.userInfo.isNotEmpty ||
        !_cdnOrigins.hasMatch(uri.host)) {
      return null;
    }
    final path = uri.path.split('@').first;
    if (!_publicPath.hasMatch(path)) return null;
    return Uri.https('i0.hdslb.com', '$path@64w_64h_0e.webp');
  }

  @visibleForTesting
  static Uri? thumbnailForTest(String url) => _thumbnail(url);

  static final _clock = Stopwatch()..start();
  static final _starts = <int>[];
  static Future<Uint8List?> _thumbnailBytes(
    String raw,
    LuaInvocation call,
  ) async {
    if (!call.active || !call.permissions.contains('media.fetch')) return null;
    final target = _thumbnail(raw);
    if (target == null) return null;
    final now = _clock.elapsedMilliseconds;
    _starts.removeWhere((t) => now - t >= 60000);
    if (_starts.length >= luaMediaLimits['cdnPerMinute']!) return null;
    _starts.add(now);
    final limit = luaMediaLimits['cdnBytes']!;
    final timeout = Duration(milliseconds: luaMediaLimits['cdnTimeoutMs']!);
    final client = HttpClient()
      ..badCertificateCallback = null
      ..connectionTimeout = timeout
      ..autoUncompress = false;
    final guard = Timer(timeout, () => client.close(force: true));
    try {
      final req = await client.getUrl(target);
      if (!call.active) return null;
      req.followRedirects = false;
      final res = await req.close();
      if (res.statusCode != HttpStatus.ok ||
          res.contentLength > limit ||
          !const {
            'image/webp',
            'image/jpeg',
            'image/png',
          }.contains(res.headers.contentType?.mimeType)) {
        return null;
      }
      return await _read(res, limit: limit);
    } finally {
      guard.cancel();
      client.close(force: true);
    }
  }

  static Future<Uint8List?> _read(
    Stream<List<int>> source, {
    int? limit,
  }) async {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in source) {
      if (bytes.length + chunk.length >
          (limit ?? luaMediaLimits['maxImageBytes']!)) {
        return null;
      }
      bytes.add(chunk);
    }
    return bytes.takeBytes();
  }

  static void _remember(_Key key, _Sample sample) {
    _samples.remove(key);
    _samples[key] = sample;
    while (_samples.length > luaMediaLimits['maxDescriptors']!) {
      _samples.remove(_samples.keys.first);
    }
  }

  static Future<_Sample?> _sample(
    _Key key,
    LuaInvocation call, {
    bool Function()? permitFetch,
  }) async {
    if (!call.active) return null;
    if (_samples[key] case final sample?) {
      _remember(key, sample);
      return sample;
    }
    if (_working[key] case final reading?) return reading;
    final url = _handles[key];
    if (url == null || _working.length >= 4) return null;
    Future<_Sample?> load() async {
      try {
        Uint8List? bytes;
        try {
          bytes = await _cachedBytes(url);
        } on Object {
          // Cache is not yet ready, or an entry was evicted during lookup.
        }
        if (bytes == null && call.active && permitFetch?.call() == true) {
          bytes = await _thumbnailBytes(url, call);
        }
        if (bytes == null || !call.active) return null;
        final result = await _Sample.decode(bytes);
        if (!call.active || !_handles.containsKey(key) || result == null) {
          return null;
        }
        _remember(key, result);
        return result;
      } on Object {
        // Unsupported format / evicted file / cold cache. Never expose paths.
        return null;
      } finally {
        _working.remove(key);
      }
    }

    return _working[key] = load();
  }

  static Future<List<Map<String, Object?>>> _analyze(LuaInvocation call) async {
    final values = call.args['ids'];
    if (values is! List ||
        values.isEmpty ||
        values.length > luaMediaLimits['maxAnalysisBatch']!) {
      invalidLuaArgument();
    }
    final ids = values.map(_handle).toList();
    final fetch = call.method == 'media.fetch';
    var remaining = fetch ? luaMediaLimits['cdnPerBatch']! : 0;
    final budget = fetch ? 420 : 150;
    final output = [
      for (final id in ids)
        <String, Object?>{'id': id, 'available': false, 'reason': 'budget'},
    ];
    final clock = Stopwatch()..start();
    int index = 0;
    Future<void> consume() async {
      while (call.active &&
          index < ids.length &&
          clock.elapsedMilliseconds < budget - 20) {
        final i = index++;
        final id = ids[i];
        final key = (scope: call.scope, id: id);
        var reason = _handles.containsKey(key) || _samples.containsKey(key)
            ? 'miss'
            : 'expired';
        final sample = await _sample(
          key,
          call,
          permitFetch: () {
            if (!fetch) return false;
            if (remaining <= 0 || clock.elapsedMilliseconds >= budget - 20) {
              reason = 'budget';
              return false;
            }
            remaining--;
            return true;
          },
        );
        if (call.active) {
          output[i] =
              sample?.summary(id) ??
              {'id': id, 'available': false, 'reason': reason};
        }
      }
    }

    await Future.wait<void>([
          consume(),
          consume(),
          if (fetch) ...[consume(), consume()],
        ])
        .then<void>((_) {})
        .timeout(Duration(milliseconds: budget), onTimeout: () {});
    // Ignore work that completed after a batch deadline.
    return List.unmodifiable(output);
  }

  static Future<Object?> _pick(LuaInvocation call) async {
    if (!call.interactive || _picking) throw const FormatException('需要交互操作');
    _picking = true;
    try {
      final file = await FilePicker.pickFile(type: FileType.image);
      if (file == null || !call.active) return null;
      if ((file.lengthSync() ?? 0) > luaMediaLimits['maxImageBytes']!) {
        invalidLuaArgument();
      }
      final bytes = await _read(file.readAsByteStream());
      if (bytes == null || !call.active) invalidLuaArgument();
      final sample = await _Sample.decode(bytes);
      if (sample == null || !call.active) invalidLuaArgument();
      final id = _id(call.scope, 'picked:${sample.hash}');
      _remember((scope: call.scope, id: id), sample);
      return sample.summary(id);
    } on Object {
      throw const FormatException('无法读取所选图片');
    } finally {
      _picking = false;
    }
  }

  static Future<Map<String, Object?>> waveform(LuaInvocation call) async {
    if (!call.interactive ||
        !call.active ||
        _picking ||
        !call.permissions.containsAll(const ['media.audio', 'media.pick'])) {
      throw const FormatException('user gesture required');
    }
    final offset = boundedLuaInteger(call.args['offsetMs'] ?? 0, 0, 86400000);
    _picking = true;
    try {
      final file = await FilePicker.pickFile(type: FileType.any);
      if (file == null || !call.active) {
        return {'available': false, 'reason': 'cancelled'};
      }
      final limit = luaMediaLimits['wavBytes']!;
      if (file.extension?.toLowerCase() != 'wav' ||
          (file.lengthSync() ?? 0) > limit) {
        invalidLuaArgument();
      }
      final bytes = await _read(file.readAsByteStream(), limit: limit);
      if (bytes == null || !call.active) invalidLuaArgument();
      final result = await _wave(bytes, offset);
      if (!call.active) throw StateError('expired');
      return result;
    } on Object {
      return {'available': false, 'reason': 'unsupported'};
    } finally {
      _picking = false;
    }
  }

  // Separate function so the closure cannot capture the picker or script.
  static Future<Map<String, Object?>> _wave(Uint8List bytes, int offset) =>
      Isolate.run(() => analyzeLuaWave(bytes, offset));

  /// Only a fixed 32×32 reduced sample survives, scoped to this script.
  static Map<String, Object?>? consumeFrame(
    LuaInvocation call,
    ({int width, int height, Uint8List rgba}) image,
  ) {
    if (!call.interactive ||
        !call.active ||
        !call.permissions.containsAll(const [
          'media.frame',
          'media.analyze',
          'media.read',
          'video.read',
        ]) ||
        image.rgba.length != 4096 ||
        image.width <= 0 ||
        image.height <= 0 ||
        image.width * image.height > luaMediaLimits['maxImageArea']!) {
      return null;
    }
    final sample = _Sample(image.width, image.height, false, image.rgba);
    final id = _id(call.scope, 'frame:${sample.hash}');
    _remember((scope: call.scope, id: id), sample);
    return sample.summary(id);
  }

  @visibleForTesting
  static Future<void> addTestImage(
    String scope,
    String id,
    Uint8List bytes,
  ) async {
    final sample = await _Sample.decode(bytes);
    if (sample == null) invalidLuaArgument();
    _remember((scope: scope, id: _handle(id)), sample);
  }
}

String _handle(Object? id) {
  if (id is! String || !RegExp(r'^[a-f0-9]{32}$').hasMatch(id)) {
    invalidLuaArgument();
  }
  return id;
}

final class _Sample {
  _Sample(this.width, this.height, this.animated, this.rgba);

  final int width, height;
  final bool animated;
  final Uint8List rgba;
  late final hash = sha256.convert(rgba).toString();

  static Future<_Sample?> decode(Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > luaMediaLimits['maxImageBytes']!) {
      return null;
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    ui.Image? image;
    try {
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      final w = descriptor.width, h = descriptor.height;
      final side = luaMediaLimits['maxImageSide']!;
      if (w <= 0 ||
          h <= 0 ||
          w > side ||
          h > side ||
          w * h > luaMediaLimits['maxImageArea']!) {
        return null;
      }
      codec = await descriptor.instantiateCodec(
        targetWidth: 32,
        targetHeight: 32,
      );
      final frame = await codec.getNextFrame();
      image = frame.image;
      if (image.width != 32 || image.height != 32) return null;
      final data = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      if (data == null) return null;
      return _Sample(w, h, codec.frameCount > 1, Uint8List.sublistView(data));
    } finally {
      image?.dispose();
      codec?.dispose();
      descriptor?.dispose();
      buffer.dispose();
    }
  }

  late final _features = _analyze();
  Map<String, Object?> summary(String id) => {
    'id': id,
    'available': true,
    'width': width,
    'height': height,
    'animated': animated,
    'hash': hash,
    'aspectRatio': width / height,
    ..._features,
  };

  Map<String, Object> _analyze() {
    final values = <int, int>{};
    final light = Uint8List(1024);
    int total = 0;
    for (int i = 0; i < 1024; i++) {
      final j = i * 4;
      final a = rgba[j + 3];
      // Composite transparent pixels on white for repeatable visual metrics.
      int composite(int k) => 255 - (255 - rgba[j + k]) * a ~/ 255;
      final r = composite(0), g = composite(1), b = composite(2);
      light[i] = (r * 299 + g * 587 + b * 114) ~/ 1000;
      total += light[i];
      final color = (r >> 4) << 8 | (g >> 4) << 4 | b >> 4;
      values[color] = (values[color] ?? 0) + 1;
    }
    final order = values.keys.toList()
      ..sort((a, b) {
        final d = values[b]!.compareTo(values[a]!);
        return d != 0 ? d : a.compareTo(b);
      });
    final palette = [
      for (final v in order.take(5))
        '#${v.toRadixString(16).padLeft(3, '0').split('').map((x) => x + x).join().toUpperCase()}',
    ];
    // 64 horizontal differences. Hex text avoids double precision loss in JSON.
    final bits = StringBuffer();
    for (var y = 2; y < 32; y += 4) {
      int current = 0;
      for (var x = 0; x < 8; x++) {
        final left = light[y * 32 + (x * 31 ~/ 8)];
        final right = light[y * 32 + ((x + 1) * 31 ~/ 8)];
        current = (current << 1) | (left > right ? 1 : 0);
      }
      bits.write(current.toRadixString(16).padLeft(2, '0'));
    }
    return {
      'brightness': total / (1024 * 255),
      'dominant': palette.first,
      'palette': palette,
      'dHash': bits.toString(),
    };
  }

  Map<String, Object> pixels(Map args) {
    final w = boundedLuaInteger(args['width'] ?? 16, 1, 32);
    final h = boundedLuaInteger(args['height'] ?? 16, 1, 32);
    final crop = args['crop'] ?? const [0, 0, 1, 1];
    if (crop is! List || crop.length != 4) invalidLuaArgument();
    final c = crop.map((v) => boundedLuaNumber(v, 1)).toList();
    if (c.any((v) => v < 0) ||
        c[2] <= 0 ||
        c[3] <= 0 ||
        c[0] + c[2] > 1 ||
        c[1] + c[3] > 1) {
      invalidLuaArgument();
    }
    final out = Uint8List(w * h * 4);
    for (int y = 0; y < h; y++) {
      final sy = ((c[1] + (y + .5) / h * c[3]) * 32).floor().clamp(0, 31);
      for (int x = 0; x < w; x++) {
        final sx = ((c[0] + (x + .5) / w * c[2]) * 32).floor().clamp(0, 31);
        final index = (sy * 32 + sx) * 4;
        out.setRange((y * w + x) * 4, (y * w + x + 1) * 4, rgba, index);
      }
    }
    return {'width': w, 'height': h, 'rgba': base64Encode(out)};
  }
}

Future<Object?> runLuaMedia(LuaInvocation call) async {
  final method = call.method;
  final op = luaMediaOperations[method];
  if (op == null ||
      !call.active ||
      !call.permissions.containsAll(op.permissions) ||
      (op.interactive && !call.interactive)) {
    throw const FormatException('未授权的媒体操作');
  }
  if (call.args.keys.any((key) => !op.args.containsKey(key))) {
    invalidLuaArgument();
  }
  if (method.startsWith('compute.')) return _compute(method, call.args);
  switch (method) {
    case 'media.waveform':
      return LuaMedia.waveform(call);
    case 'media.similarity':
      final left = boundedLuaText(call.args['left']);
      final right = boundedLuaText(call.args['right']);
      final format = RegExp(r'^[a-fA-F0-9]{16}$');
      if (!format.hasMatch(left) || !format.hasMatch(right)) {
        invalidLuaArgument();
      }
      int bits = 0;
      for (int i = 0; i < 16; i++) {
        int d = int.parse(left[i], radix: 16) ^ int.parse(right[i], radix: 16);
        while (d != 0) {
          bits++;
          d &= d - 1;
        }
      }
      return 1 - bits / 64;
    case 'media.pick':
      return LuaMedia._pick(call);
    case 'media.fetch':
    case 'media.analyze':
      return LuaMedia._analyze(call);
    case 'media.pixels':
      final sample = await LuaMedia._sample((
        scope: call.scope,
        id: _handle(call.args['id']),
      ), call);
      return call.active ? sample?.pixels(call.args) : null;
    default:
      invalidLuaArgument();
  }
}
