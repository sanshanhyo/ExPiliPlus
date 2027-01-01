import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:pub_semver/pub_semver.dart';
import 'package:yuri/extensions/yuri_contract.dart';
import 'package:yuri_runtime/yuri_runtime.dart' show LuaEngine;

const _root = 'https://raw.githubusercontent.com/sanshanhyo/yuri-plugin';
final _id = RegExp(r'^[a-zA-Z][a-zA-Z0-9_.-]{0,63}$');
final _version = RegExp(
  r'^(?:0|[1-9][0-9]{0,8})(?:\.(?:0|[1-9][0-9]{0,8})){2}$',
);
final _hash = RegExp(r'^[0-9a-f]{64}$');
final _commit = RegExp(r'^[0-9a-f]{40}$');
final _controls = RegExp(r'[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]');
const _maxIndex = 1 << 20;
const _maxSource = 65536;
Never _reject() => throw const FormatException('工坊信息无效');

String _text(Object? input, int limit, [RegExp? valid]) {
  if (input is! String ||
      input.trim().isEmpty ||
      input.trim() != input ||
      input.runes.length > limit ||
      _controls.hasMatch(input) ||
      (valid != null && !valid.hasMatch(input))) {
    _reject();
  }
  return input;
}

List<Object?> _rows(Object? source, int maximum) {
  if (source is! List || source.length > maximum) _reject();
  return source;
}

List<String> _names(Object? source, int limit, bool Function(String) allow) {
  final names = _rows(source, limit).map((e) => _text(e, 64)).toList();
  if (names.toSet().length != names.length || !names.every(allow)) _reject();
  return List.unmodifiable(names);
}

final class WorkshopEntry {
  WorkshopEntry.fromJson(Map<String, dynamic> row)
    : id = _text(row['id'], 64, _id),
      name = _text(row['name'], 48),
      author = _text(row['author'], 64),
      description = _text(row['description'], 256),
      category = _text(row['category'], 64, _id),
      version = _text(row['version'], 29, _version),
      minSdk = _text(row['minSdk'], 29, _version),
      sha256 = _text(row['sha256'], 64, _hash),
      commit = _text(row['commit'], 40, _commit),
      path = _text(row['path'], 128),
      changelog = _text(row['changelog'], 2048),
      platforms = _names(
        row['platforms'],
        4,
        const {'android', 'ios', 'windows', 'macos'}.contains,
      ),
      permissions = _names(row['permissions'], 16, _id.hasMatch) {
    if (row.length != 13 ||
        platforms.isEmpty ||
        path != 'plugins/$id/$version/main.lua') {
      _reject();
    }
  }

  final String id, name, author, description, category, version, minSdk;
  final String sha256, commit, path, changelog;
  final List<String> permissions, platforms;
  bool get compatible =>
      platforms.contains(Platform.operatingSystem) &&
      permissions.every(luaPermissionLabels.containsKey) &&
      Version.parse(minSdk) <= Version.parse(yuriSdkVersion);
  bool newerThan(String installed) =>
      _version.hasMatch(installed) &&
      Version.parse(version) > Version.parse(installed);
  Uri get sourceUri => Uri.parse('$_root/$commit/$path');
}

final class _Index {
  const _Index(
    this.revision,
    this.plugins,
    this.categories,
    this.featured,
    this.revoked,
  );

  factory _Index.parse(Uint8List bytes) {
    if (bytes.length > _maxIndex) _reject();
    final root = jsonDecode(utf8.decode(bytes));
    if (root is! Map || root['schemaVersion'] != 1 || root.length != 6) {
      _reject();
    }
    final revision = root['revision'];
    if (revision is! int || revision < 1 || revision > 9007199254740991) {
      _reject();
    }
    final categories = <String, String>{};
    final ids = <String>{};
    for (final c in _rows(root['categories'], 32)) {
      if (c is! Map || c.length != 2) _reject();
      final id = _text(c['id'], 64, _id);
      if (!ids.add(id.toLowerCase())) _reject();
      categories[id] = _text(c['name'], 32);
    }
    if (categories.isEmpty) _reject();
    ids.clear();
    final revoked = _names(root['revoked'], 4096, _hash.hasMatch).toSet();
    final plugins = <WorkshopEntry>[];
    for (final row in _rows(root['plugins'], 1000)) {
      if (row is! Map<String, dynamic>) _reject();
      final e = WorkshopEntry.fromJson(row);
      if (!categories.containsKey(e.category) ||
          !ids.add(e.id.toLowerCase()) ||
          revoked.contains(e.sha256)) {
        _reject();
      }
      plugins.add(e);
    }
    final known = plugins.map((e) => e.id).toSet();
    final featured = _names(root['featured'], 64, known.contains);
    return _Index(
      revision,
      List.unmodifiable(plugins),
      Map.unmodifiable(categories),
      featured,
      Set.unmodifiable(revoked),
    );
  }

  final int revision;
  final List<WorkshopEntry> plugins;
  final Map<String, String> categories;
  final List<String> featured;
  final Set<String> revoked;
}

typedef WorkshopLoader = Future<Uint8List> Function(Uri uri, int maxBytes);

/// No app interceptors, account cookies or script-provided URLs.
class WorkshopCatalog extends ChangeNotifier {
  WorkshopCatalog._(this._load);
  static final instance = WorkshopCatalog._(_fetch);
  static final indexUri = Uri.parse('$_root/main/registry/index.json');
  final WorkshopLoader _load;
  File? _cache;
  LuaEngine? _host;
  _Index? _index;
  Future<void>? _refreshing;
  bool _offline = false;
  String? _error;
  String? _checksum;

  @visibleForTesting
  WorkshopCatalog.forTesting({
    required List<WorkshopEntry> plugins,
    required Map<String, String> categories,
    List<String> featured = const [],
    bool offline = false,
    WorkshopLoader? loader,
  }) : _load = loader ?? ((_, _) async => throw const HttpException('offline')),
       _index = _Index(0, plugins, categories, featured, const {}) {
    _offline = offline;
  }

  List<WorkshopEntry> get plugins => _index?.plugins ?? const [];
  Map<String, String> get categories => _index?.categories ?? const {};
  List<String> get featured => _index?.featured ?? const [];
  bool get loading => _refreshing != null;
  bool get loaded => _index != null;
  bool get offline => _offline;
  String? get error => _error;

  Future<void> attach(String root, LuaEngine host) async {
    _host = host;
    final file = _cache = File('$root/lua/workshop-index.json');
    try {
      if (file.existsSync() && await file.length() <= _maxIndex) {
        final bytes = await file.readAsBytes();
        final index = _Index.parse(bytes);
        await host.revokeWorkshop(index.revoked);
        _index = index;
        _checksum = sha256.convert(bytes).toString();
        _offline = true;
      }
    } on Object {
      // A damaged cache must never prevent the local script manager opening.
    }
  }

  Future<void> checkInstalled() async {
    if (_host?.scripts.any((s) => s.workshopDigest != null) != true) return;
    try {
      final file = _cache!;
      if (file.existsSync()) {
        final age = DateTime.now().difference(file.lastModifiedSync());
        if (_index != null && !age.isNegative && age.inHours < 24) return;
      }
    } on FileSystemException {
      // The public registry remains available without a local cache.
    }
    await refresh();
  }

  Future<void> refresh() {
    if (_refreshing case final pending?) return pending;
    final task = _reload().whenComplete(() {
      _refreshing = null;
      notifyListeners();
    });
    _refreshing = task;
    notifyListeners();
    return task;
  }

  Future<void> _reload() async {
    try {
      final bytes = await _load(indexUri, _maxIndex);
      final index = _Index.parse(bytes);
      final checksum = sha256.convert(bytes).toString();
      final old = _index;
      if (old != null &&
          (index.revision < old.revision ||
              (index.revision == old.revision && _checksum != checksum) ||
              !index.revoked.containsAll(old.revoked))) {
        _reject();
      }
      await _host?.revokeWorkshop(index.revoked);
      _index = index;
      _checksum = checksum;
      _error = null;
      _offline = false;
      final file = _cache;
      if (file != null) {
        final temp = File('${file.path}.tmp');
        try {
          await file.parent.create(recursive: true);
          await temp.writeAsBytes(bytes, flush: true);
          await temp.rename(file.path);
        } on FileSystemException {
          // A read-only disk must not discard the newly verified catalog.
        } finally {
          if (temp.existsSync()) await temp.delete();
        }
      }
    } on Object {
      _offline = true;
      _error = '无法更新创意工坊';
    }
  }

  void _assertCurrent(WorkshopEntry entry) {
    if (!plugins.any(
      (e) =>
          e.id == entry.id &&
          e.sha256 == entry.sha256 &&
          e.commit == entry.commit &&
          e.version == entry.version,
    )) {
      _reject();
    }
  }

  Future<String> source(WorkshopEntry entry) async {
    _assertCurrent(entry);
    final raw = await _load(entry.sourceUri, _maxSource);
    _assertCurrent(entry);
    if (raw.isEmpty ||
        raw.length > _maxSource ||
        sha256.convert(raw).toString() != entry.sha256) {
      _reject();
    }
    final text = utf8.decode(raw);
    if (sha256.convert(utf8.encode(text)).toString() != entry.sha256) _reject();
    return text;
  }

  Future<void> install(
    WorkshopEntry entry,
    String source, {
    String? previousDigest,
  }) async {
    _assertCurrent(entry);
    if (!entry.compatible) throw StateError('不支持当前版本或平台');
    final host = _host ?? (throw StateError('运行器尚未就绪'));
    final previous = host.scripts.where((e) => e.id == entry.id).firstOrNull;
    if (previous != null && !entry.newerThan(previous.version)) {
      throw StateError('已安装同一或更高版本');
    }
    await host.installWorkshop(
      source,
      id: entry.id,
      name: entry.name,
      version: entry.version,
      sha256: entry.sha256,
      permissions: entry.permissions,
      previousDigest: previousDigest,
    );
  }

  static Future<Uint8List> _fetch(Uri uri, int maxBytes) async {
    final client = HttpClient()..userAgent = 'Yuri-Workshop';
    try {
      return await (() async {
        final request = await client.getUrl(uri);
        request.followRedirects = false;
        final response = await request.close();
        if (response.statusCode != 200 || response.contentLength > maxBytes) {
          throw HttpException('工坊请求失败：${response.statusCode}');
        }
        final buffer = BytesBuilder(copy: false);
        await for (final chunk in response) {
          if (buffer.length + chunk.length > maxBytes) _reject();
          buffer.add(chunk);
        }
        return buffer.takeBytes();
      })().timeout(const Duration(seconds: 12));
    } finally {
      client.close(force: true);
    }
  }
}
