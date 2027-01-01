import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:yuri/http/fav.dart';
import 'package:yuri/http/member.dart';
import 'package:yuri/http/search.dart';
import 'package:yuri/models/search/result.dart';
import 'package:get/get.dart' show Get, GetNavigation;
import 'package:material_ui/material_ui.dart'
    show showDialog, AlertDialog, Text, TextButton, Navigator;
import 'package:yuri/http/follow.dart';
import 'package:yuri/http/user.dart';
import 'package:yuri/http/video.dart';
import 'package:yuri/utils/accounts.dart';

import 'package:yuri/extensions/bridge/lua_contract.dart';
import 'package:yuri_runtime/lua_data_analysis.dart';
import 'package:yuri/extensions/bridge/lua_data_contract.dart';
import 'package:yuri_runtime/lua_data_store.dart';
import 'package:yuri/extensions/bridge/lua_discovery.dart';
import 'package:yuri_runtime/lua_invocation.dart';
import 'package:yuri/extensions/bridge/lua_media.dart';
import 'package:yuri/extensions/bridge/lua_public_video.dart';

part 'lua_data_query.dart';

/// Invalidates ephemeral cursors even if a script is reinstalled under the
/// same ID. The storage writer orders deletion behind any pending commit.
Future<void> clearLuaDataDirectory(Directory directory) {
  _sessions.clear();
  return deleteLuaStoreDirectory(directory);
}

Future<Object?> runLuaData(LuaInvocation call) async {
  final operation = luaDataOperations[call.method];
  if (operation == null ||
      !call.active ||
      !operation.permissions.every(call.permissions.contains) ||
      operation.interactive && !call.interactive) {
    throw StateError('permission');
  }
  if (call.args.keys.any((k) => !operation.args.containsKey(k))) {
    throw const FormatException('argument');
  }
  switch (call.method) {
    case 'file.open':
    case 'file.save':
      return _choose(call);
    case 'object.types':
      final name = call.args['name'];
      if (name == null) return luaObjectTypes;
      if (name is! String) throw const FormatException('object type');
      return describeLuaObject(name) ??
          (throw const FormatException('unknown object'));
    case 'object.resolve':
      return _resolveObject(call);
    case 'data.analyze':
      return analyzeLuaRows(call.args);
    case 'data.search':
      return _search(call);
    case 'data.query':
    case 'data.batch':
      return _query(call);
    default:
      return runLuaStore(call);
  }
}

bool _picking = false;

Future<LuaRow> _choose(LuaInvocation call) async {
  if (_picking) throw StateError('busy');
  _picking = true;
  try {
    final max = luaDataLimits['fileBytes']!;
    if (call.method == 'file.open') {
      final file = await FilePicker.pickFile(type: FileType.any);
      if (!call.active) throw StateError('stale');
      if (file == null) return {'cancelled': true};
      if (!const {
            'md',
            'txt',
            'csv',
            'json',
            'lua',
          }.contains(file.extension?.toLowerCase()) ||
          (file.lengthSync() ?? 0) > max) {
        throw const FormatException('text file');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in file.readAsByteStream()) {
        if (!call.active) throw StateError('stale');
        if (bytes.length + chunk.length > max) {
          throw const FormatException('file size');
        }
        bytes.add(chunk);
      }
      if (!call.active) throw StateError('stale');
      return {'cancelled': false, 'text': utf8.decode(bytes.takeBytes())};
    }
    final format = call.args['format'] ?? 'txt';
    final text = call.args['text'];
    if (!const {'md', 'txt', 'csv', 'json'}.contains(format) ||
        text is! String ||
        utf8.encode(text).length > max) {
      throw const FormatException('text export');
    }
    final path = await FilePicker.saveFile(
      fileName: 'Yuri-export.$format',
      bytes: utf8.encode(text),
    );
    if (!call.active) throw StateError('stale');
    return {'cancelled': path == null};
  } on FormatException {
    throw const FormatException('invalid text or file size');
  } on StateError {
    rethrow;
  } catch (_) {
    throw StateError('file unavailable');
  } finally {
    _picking = false;
  }
}
