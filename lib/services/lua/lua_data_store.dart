import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:synchronized/synchronized.dart';

import 'package:yuri/services/lua/lua_data_analysis.dart';
import 'package:yuri/services/lua/lua_data_contract.dart';
import 'package:yuri/services/lua/lua_invocation.dart';

part 'lua_document_store.dart';

// Files have host-controlled names. Collections and keys are always JSON keys.
// One writer prevents partially interleaved read-modify-write operations.
final _writer = Lock();

// An interrupted Windows replace can leave just the last committed copy.
// Both plugin reads and user-initiated exports must see the same snapshot.
Future<void> _recoverStore(File file, File backup) async {
  if (!file.existsSync() && backup.existsSync()) {
    await backup.rename(file.path);
  }
}

Future<void> deleteLuaStoreDirectory(Directory directory) =>
    _writer.synchronized(() async {
      if (directory.existsSync()) await directory.delete(recursive: true);
    });

Future<Object?> runLuaStore(LuaInvocation call) =>
    _writer.synchronized(() async {
      if (!call.active || !call.permissions.contains('storage.write')) {
        throw StateError('denied');
      }
      final cache = call.method.startsWith('cache.');
      final quota = luaDataLimits[cache ? 'cacheBytes' : 'storageBytes']!;
      final directory = Directory('${call.directory.path}/data');
      final file = File('${directory.path}/${cache ? 'cache' : 'store'}.json');
      final tmp = File('${file.path}.tmp');
      final backup = File('${file.path}.bak');
      await _recoverStore(file, backup);
      Uint8List? bytes;
      if (file.existsSync()) {
        if (await file.length() > quota) {
          throw const FormatException('Quota exceeded');
        }
        bytes = await file.readAsBytes();
      }
      if (!call.active) throw StateError('stale');
      final result = await _applyAsync(bytes, call.method, call.args, quota);
      if (!call.active) throw StateError('stale');
      if (result.$2 case final payload?) {
        await directory.create(recursive: true);
        try {
          await tmp.writeAsBytes(payload, flush: true);
          if (!call.active) throw StateError('stale');
          // POSIX rename replaces the destination atomically. Keep a recovery
          // copy on Windows where File.rename can remove its target first.
          if (Platform.isWindows && file.existsSync()) {
            await file.rename(backup.path);
          }
          try {
            await tmp.rename(file.path);
          } on FileSystemException {
            await _recoverStore(file, backup);
            rethrow;
          }
          // Commit is complete. A locked backup must not turn a successful
          // transaction into an apparent failure and prompt a duplicate retry.
          if (backup.existsSync()) {
            try {
              await backup.delete();
            } on FileSystemException {
              // A subsequent write can replace this stale backup.
            }
          }
        } finally {
          if (tmp.existsSync()) await tmp.delete();
        }
      }
      return result.$1;
    });

typedef _Mutation = (LuaRow, Uint8List?);

Future<_Mutation> _applyAsync(
  Uint8List? bytes,
  String method,
  LuaRow args,
  int quota,
) async {
  if ((bytes?.length ?? 0) < 32768 &&
      !const {
        'storage.transaction',
        'storage.update',
        'storage.index',
        'storage.delete',
      }.contains(method)) {
    return _apply(bytes, method, args, quota);
  }
  return Isolate.run(() => _apply(bytes, method, args, quota));
}

_Mutation _apply(Uint8List? bytes, String method, LuaRow args, int quota) {
  if (method.startsWith('storage.')) {
    return _DocumentStore(bytes).apply(method.substring(8), args, quota);
  }
  final now = DateTime.now().millisecondsSinceEpoch;
  final collection = args['collection'] ?? 'main';
  if (collection is! String || collection.isEmpty || collection.length > 64) {
    throw const FormatException('collection');
  }
  if (!method.startsWith('cache.')) throw const FormatException('method');
  final action = method.split('.').last;
  final key = args['key'];
  if (action != 'clear' &&
      (key is! String || key.isEmpty || key.length > 128)) {
    throw const FormatException('key');
  }
  final table = bytes == null
      ? <String, dynamic>{}
      : jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  for (final bucket in table.values.cast<Map>()) {
    bucket.removeWhere((k, v) => (v['until'] as int) <= now);
  }
  table.removeWhere((name, values) => (values as Map).isEmpty);
  final bucket =
      (table[collection] as Map<String, dynamic>?) ?? <String, dynamic>{};
  switch (action) {
    case 'get':
      return (
        {
          'found': bucket.containsKey(key),
          if (bucket.containsKey(key)) 'value': bucket[key]['data'],
        },
        null,
      );
    case 'put':
      final value = args['value'];
      if (value == null ||
          utf8.encode(jsonEncode(value)).length >
              luaDataLimits['recordBytes']!) {
        throw const FormatException('value');
      }
      final ttl = args['ttl'] ?? 3600;
      if (ttl is! int || ttl < 1 || ttl > luaDataLimits['maxTtlSeconds']!) {
        throw const FormatException('ttl');
      }
      bucket[key as String] = {
        'data': value,
        'until': now + ttl * 1000,
      };
      table[collection] = bucket;
    case 'remove':
      bucket.remove(key);
    case 'clear':
      bucket.clear();
    default:
      throw const FormatException('method');
  }
  if (bucket.isEmpty) table.remove(collection);
  final count = table.values.cast<Map>().fold<int>(0, (n, m) => n + m.length);
  if (count > luaDataLimits['records']!) {
    throw const FormatException('Record quota');
  }
  final payload = utf8.encode(jsonEncode(table));
  if (payload.length > quota) throw const FormatException('Byte quota');
  return ({'count': count, 'bytes': payload.length}, payload);
}

/// User-only export, never includes permissions, account IDs, code or cache.
Future<Uint8List> exportLuaDatabase(Directory root) =>
    _writer.synchronized(() async {
      final file = File('${root.path}/data/store.json');
      await _recoverStore(file, File('${file.path}.bak'));
      if (!file.existsSync()) return utf8.encode('{}');
      if (file.lengthSync() > luaDataLimits['storageBytes']!) {
        throw const FormatException('Quota');
      }
      final raw = await file.readAsBytes();
      // Export only collection data. Internal posting lists and revisions
      // are rebuilt on the next database write, not part of the user records.
      final decoded = jsonDecode(utf8.decode(raw));
      return decoded['_format'] == 2
          ? utf8.encode(jsonEncode(decoded['collections']))
          : raw;
    });
