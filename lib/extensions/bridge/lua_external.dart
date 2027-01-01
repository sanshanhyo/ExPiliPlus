import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:get/get.dart' show Get, GetNavigation;
import 'package:material_ui/material_ui.dart';
import 'package:yuri/extensions/bridge/lua_contract.dart';
import 'package:yuri/extensions/bridge/lua_external_contract.dart';
import 'package:yuri_runtime/lua_invocation.dart';

import 'package:yuri_runtime/yuri_runtime.dart'
    show LuaRecipient, LuaSessionAccess;

export 'package:yuri_runtime/yuri_runtime.dart' show LuaRecipient;

part 'lua_external_grants.dart';

final _recent = <int>[];
final _clock = Stopwatch()..start();
bool _showing = false;

void _check(LuaInvocation call) {
  if (!call.active || !call.interactive) throw StateError('inactive');
}

/// Script IDs and recipient selection never come from the payload.
/// These operations are deliberately independent of the app's authenticated
/// requests, history data and URL handlers. There is no scripted endpoint,
/// persisted network permission, reply channel or automatic forwarding.
Future<Object?> runLuaExternal(
  LuaInvocation call, {
  required Map<String, LuaRecipient> recipients,
  LuaExternalAccess? access,
  Map<String, String> services = const {},
  Future<Object> Function(Uri, LuaInvocation) loader = _readPublicJson,
}) async {
  if (!call.active) throw StateError('inactive');
  final op = luaExternalOperations[call.method];
  if (op == null ||
      !op.permissions.every(call.permissions.contains) ||
      call.permissions.any(luaContentPrivatePermissions.contains) ||
      call.permissions.any(luaExternalExclusive.contains)) {
    throw StateError('permission');
  }
  if (call.args.keys.any((k) => !op.args.containsKey(k))) {
    throw const FormatException('invalid arguments');
  }
  if (call.method == 'service.bindings') {
    return [for (final binding in access!.bindings) binding._view()];
  }
  _check(call);
  final key = call.args['key'];
  if (luaBoundMethods.contains(call.method) &&
      (access == null || key is! String || !services.containsKey(key))) {
    throw const FormatException('unknown service');
  }
  if (call.method == 'service.revoke') {
    return {'revoked': access!.revoke(key! as String)};
  }
  final context = Get.context;
  if (_showing || context == null || !context.mounted) throw StateError('busy');
  final now = _clock.elapsedMilliseconds;
  _recent.removeWhere((at) => now - at >= 60000);
  if (_recent.length >= luaExternalLimits['perMinute']! ||
      access?._acquire() == false) {
    throw StateError('busy');
  }
  _recent.add(now);
  _showing = true;
  try {
    if (call.method == 'service.readBound') {
      return await access!._read(key! as String, call, loader);
    }
    if (call.method == 'message.share') {
      final topic = (call.args['topic'] ?? 'default') as String;
      final payload = call.args['payload'];
      validateExternalTree(payload, message: true);
      if (recipients.isEmpty) return {'sent': false};
      final target = await showDialog<String>(
        context: context,
        builder: (ctx) => _ShareDialog(
          sender: call.scriptId,
          topic: topic,
          payload: jsonEncode(payload),
          targets: recipients.keys.toList(),
        ),
      );
      _check(call);
      final sent = target != null && recipients[target]?.call(payload!) == true;
      if (sent) access?.record('转交  $target / $topic');
      return {'sent': sent};
    }
    final bound = call.method == 'service.bind';
    final result = await showDialog<(Uri, int)>(
      context: context,
      builder: (ctx) => _ResourceDialog(
        sender: call.scriptId,
        purpose: bound ? services[key] : null,
      ),
    );
    _check(call);
    if (result == null) return {'cancelled': true};
    if (bound) {
      final grant = access!._bind(key! as String, result.$1, result.$2);
      return {'cancelled': false, 'binding': grant._view()};
    }
    final data = await loader(result.$1, call);
    _check(call);
    access?.record('单次读取  GET');
    return {'cancelled': false, 'data': data};
  } finally {
    _showing = false;
  }
}

void validateExternalTree(Object? value, {bool message = false}) {
  if (value is! Map && value is! List) throw const FormatException('table');
  var left = luaExternalLimits['nodes']!;
  void walk(Object? item, int depth) {
    if (--left < 0 || depth > luaExternalLimits['depth']!) {
      throw const FormatException('tree');
    }
    if (item is Map) {
      for (final pair in item.entries) {
        if (pair.key is! String) throw const FormatException('key');
        walk(pair.value, depth + 1);
      }
    } else if (item is List) {
      for (final child in item) {
        walk(child, depth + 1);
      }
    } else if (item is num && !item.isFinite ||
        item != null && item is! num && item is! String && item is! bool) {
      throw const FormatException('primitive');
    }
  }

  walk(value, 0);
  if (utf8.encode(jsonEncode(value)).length >
      luaExternalLimits[message ? 'messageBytes' : 'jsonBytes']!) {
    throw const FormatException('size');
  }
}

/// The script cannot provide this input. Use a deliberately small grammar so
/// that the URL shown before consent is the resource being read.
Uri? parseLuaPublicResource(String text) {
  if (text.length > 1024 ||
      !RegExp(r'^https://[A-Za-z0-9.-]+(?::443)?(?:/[a-zA-Z0-9._~/-]*)?$')
          .hasMatch(text)) {
    return null;
  }
  final uri = Uri.tryParse(text);
  if (uri == null || uri.host.length > 253) return null;
  final parts = uri.host.split('.');
  if (parts.length < 2 ||
      !RegExp(r'^[a-z]{2,63}$').hasMatch(parts.last) ||
      const {
        'local',
        'localhost',
        'internal',
        'lan',
        'home',
        'arpa',
      }.contains(parts.last) ||
      parts.any(
        (p) => !RegExp(r'^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$').hasMatch(p),
      ) ||
      text.split('/').any((p) => p == '.' || p == '..')) {
    return null;
  }
  return uri;
}

bool luaPublicAddress(InternetAddress address) {
  final b = address.rawAddress;
  if (address.type == InternetAddressType.IPv6) {
    // Global unicast only, excluding transition, documentation and protocol space.
    return b[0] & 0xe0 == 0x20 &&
        !(b[0] == 0x20 &&
            (b[1] == 2 ||
                b[1] == 1 && (b[2] < 2 || b[2] == 13 && b[3] == 184))) &&
        !(b[0] == 0x3f && b[1] == 0xff);
  }
  if (address.type != InternetAddressType.IPv4) return false;
  final a = b[0], second = b[1], third = b[2];
  return !(a == 0 ||
      a == 10 ||
      a == 127 ||
      a >= 224 ||
      a == 100 && second >= 64 && second < 128 ||
      a == 169 && second == 254 ||
      a == 172 && second >= 16 && second <= 31 ||
      a == 192 &&
          (second == 0 || second == 168 || second == 88 && third == 99) ||
      a == 198 &&
          (second == 18 || second == 19 || second == 51 && third == 100) ||
      a == 203 && second == 0 && third == 113);
}

Future<Object> _readPublicJson(Uri uri, LuaInvocation call) async {
  final timeout = Duration(seconds: luaExternalLimits['timeoutSeconds']!);
  final max = luaExternalLimits['jsonBytes']!;
  var running = true;
  void check() {
    if (!running) throw StateError('timeout');
    _check(call);
  }

  final client = HttpClient()
    ..badCertificateCallback = null
    ..findProxy = ((_) => 'DIRECT')
    ..autoUncompress = false
    ..userAgent = null
    ..connectionTimeout = timeout
    // Pin the validated peer address, but authenticate TLS using the original
    // hostname. Never inherit the host application's optional certificate bypass.
    ..connectionFactory = (target, host, port) async {
      check();
      if (host != null || target != uri) throw StateError('peer');
      final addresses = await InternetAddress.lookup(uri.host);
      check();
      if (addresses.isEmpty || !addresses.every(luaPublicAddress)) {
        throw StateError('peer');
      }
      final task = await Socket.startConnect(addresses.first, 443);
      if (!running || !call.active) task.cancel();
      check();
      Socket? pending;
      final tls = task.socket.then((s) async {
        pending = s;
        try {
          check();
          final secure = await SecureSocket.secure(s, host: uri.host);
          pending = secure;
          check();
          return secure;
        } catch (_) {
          pending?.destroy();
          rethrow;
        }
      });
      return ConnectionTask.fromSocket<Socket>(tls, () {
        task.cancel();
        pending?.destroy();
      });
    };
  Future<Object> load() async {
    final request = await client.getUrl(uri);
    check();
    request.followRedirects = false;
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    final response = await request.close();
    check();
    if (response.statusCode != 200 ||
        response.contentLength > max ||
        response.headers.contentType?.mimeType != 'application/json' ||
        (response.headers.value(HttpHeaders.contentEncodingHeader) ??
                'identity') !=
            'identity') {
      throw StateError('response');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      check();
      if (bytes.length + chunk.length > max) throw StateError('response size');
      bytes.add(chunk);
    }
    check();
    final value = jsonDecode(utf8.decode(bytes.takeBytes()));
    validateExternalTree(value);
    return value as Object;
  }

  try {
    return await load().timeout(timeout);
  } finally {
    running = false;
    client.close(force: true);
  }
}

class _ResourceDialog extends StatefulWidget {
  const _ResourceDialog({required this.sender, required this.purpose});
  final String sender;
  final String? purpose;
  @override
  State<_ResourceDialog> createState() => _ResourceDialogState();
}

class _ResourceDialogState extends State<_ResourceDialog> {
  Uri? resource;
  int minutes = 15;
  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(
      '${widget.sender} / ${widget.purpose == null ? '读取' : '授权'}公开 JSON',
    ),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.purpose != null) ...[
          Text(widget.purpose!),
          DropdownButton<int>(
            isExpanded: true,
            value: minutes,
            items: [
              for (final duration in [
                15,
                luaExternalLimits['grantMaxMinutes']!,
              ])
                DropdownMenuItem(
                  value: duration,
                  child: Text(
                    '$duration 分钟 / ${luaExternalLimits['grantReads']} 次',
                  ),
                ),
            ],
            onChanged: (v) => setState(() => minutes = v!),
          ),
        ],
        TextField(
          keyboardType: TextInputType.url,
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(hintText: 'https://'),
          onChanged: (s) =>
              setState(() => resource = parseLuaPublicResource(s.trim())),
        ),
        if (resource != null) Text('GET  $resource'),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      TextButton(
        onPressed: resource == null
            ? null
            : () => Navigator.pop(context, (resource!, minutes)),
        child: Text(widget.purpose == null ? '读取' : '授权'),
      ),
    ],
  );
}

class _ShareDialog extends StatefulWidget {
  const _ShareDialog({
    required this.sender,
    required this.payload,
    required this.targets,
    required this.topic,
  });
  final String sender, payload, topic;
  final List<String> targets;
  @override
  State<_ShareDialog> createState() => _ShareDialogState();
}

class _ShareDialogState extends State<_ShareDialog> {
  String? selected;
  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text('从 ${widget.sender} 转交数据'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.topic),
        Text(
          widget.payload.replaceAllMapped(
            RegExp(r'[\u202a-\u202e\u2066-\u2069]'),
            (m) => '\\u${m[0]!.codeUnitAt(0).toRadixString(16)}',
          ),
        ),
        DropdownButton<String>(
          value: selected,
          isExpanded: true,
          hint: const Text('接收脚本'),
          items: [
            for (final target in widget.targets)
              DropdownMenuItem(value: target, child: Text(target)),
          ],
          onChanged: (value) => setState(() => selected = value),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      TextButton(
        onPressed: selected == null
            ? null
            : () => Navigator.pop(context, selected),
        child: const Text('转交'),
      ),
    ],
  );
}
