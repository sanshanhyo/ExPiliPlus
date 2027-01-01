import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pub_semver/pub_semver.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:yuri/build_config.dart';
import 'package:yuri/utils/release_catalog.dart';
import 'package:yuri/utils/release_transport.dart';
import 'package:yuri/utils/update_policy.dart';

export 'package:yuri/utils/release_catalog.dart';

/// One check shared by startup, About and manual refresh.
abstract final class ReleaseService {
  static final latest = ValueNotifier<YuriRelease?>(null);
  static bool _dev = const bool.fromEnvironment('YURI_DEV');
  static bool get isDev => _dev;
  static String _installed =
      UpdatePolicy.tryParse(BuildConfig.versionName)
          ?.toString()
          .split('+')
          .first ??
      '2.0.0';
  static int _build = BuildConfig.versionCode > 1
      ? BuildConfig.versionCode
      : 20000;
  static bool get _stable =>
      BuildConfig.releaseBuild &&
      !isDev &&
      !UpdatePolicy.isDevelopment(BuildConfig.versionName);
  static List<String> _abis = const [];
  static Future<void>? _identity;
  static Future<void> identify() => _identity ??= _loadIdentity();

  static bool devIdentity(String id) =>
      const ['.dev', '.localdev', '.debug'].any(id.toLowerCase().endsWith);

  static Future<void> _loadIdentity() async {
    try {
      final info = await PackageInfo.fromPlatform();
      _dev = _dev || devIdentity(info.packageName);
      if (!BuildConfig.releaseBuild &&
          UpdatePolicy.tryParse(info.version) != null) {
        _installed = info.version.split('+').first;
        _build = int.tryParse(info.buildNumber) ?? _build;
      }
      if (Platform.isAndroid && _stable) {
        _abis = (await DeviceInfoPlugin().androidInfo).supportedAbis;
      }
    } on Exception {
      // Self-compiled desktop builds can lack native package metadata.
    }
  }

  static YuriRelease get current => YuriRelease(
    version: _installed,
    build: _build,
    codename: ReleaseCatalog.seriesName(_installed),
    channel: isDev ? 'dev' : (_stable ? 'stable' : 'custom'),
    isPreview: isDev,
  );

  static ReleaseCatalog get _catalog {
    final locale =
        Get.locale ?? WidgetsBinding.instance.platformDispatcher.locale;
    return ReleaseCatalog(
      installed: _installed,
      build: _build,
      platform: Platform.operatingSystem,
      architectures: _abis,
      language: locale.languageCode == 'en'
          ? 'en-US'
          : const ['TW', 'HK', 'MO'].contains(locale.countryCode) ||
                locale.scriptCode == 'Hant'
          ? 'zh-TW'
          : 'zh-CN',
    );
  }

  static List<JsonRelease> _rows = const [];
  static DateTime? _checked;
  static Future<YuriRelease?>? _pending;
  static final _detailCache = <String, Future<YuriRelease>>{};

  static Future<YuriRelease?> check({bool force = false}) async {
    await identify();
    if (!_stable) return null;
    if (_pending != null) return _pending;
    if (!force &&
        _checked != null &&
        DateTime.now().difference(_checked!) < const Duration(hours: 6)) {
      return latest.value;
    }
    return _pending = _refresh().whenComplete(() => _pending = null);
  }

  static Future<YuriRelease?> _refresh() async {
    final rows = await ReleaseTransport.fetch();
    _rows = rows;
    _detailCache.clear();
    final newest = rows.first;
    final update =
        Version.parse(ReleaseCatalog.versionOf(newest)) >
            Version.parse(_installed)
        ? await _detail(newest)
        : null;
    latest.value = update?.canDownload == true ? update : null;
    _checked = DateTime.now();
    return latest.value;
  }

  static Future<List<YuriRelease>> history() async {
    await identify();
    if (isDev) {
      // The last ExPiliPlus release is a read-only archive link in offline
      // previews. Never use its installer or assume an update is available.
      return [
        current,
        YuriRelease(
          version: '1.0.3',
          codename: 'ExPiliPlus',
          publishedAt: DateTime.utc(2026, 12, 6, 8, 25, 16),
          changelog: '[GitHub Releases](https://github.com/sanshanhyo/ExPiliPlus/releases/tag/v1.0.3)',
        ),
      ];
    }
    if (!_stable) return [current];
    await check();
    final list = [for (final row in _rows) _summary(row)];
    if (!list.any((item) => item.version == _installed)) {
      list.insert(0, current);
    }
    return list;
  }

  static YuriRelease _summary(JsonRelease row) => YuriRelease(
    version: ReleaseCatalog.versionOf(row),
    codename: ReleaseCatalog.seriesName(ReleaseCatalog.versionOf(row)),
    publishedAt: DateTime.tryParse(row['published_at']?.toString() ?? ''),
    changelog: row['body'] as String? ?? '',
  );

  static Future<YuriRelease> details(YuriRelease release) async {
    await identify();
    if (!_stable) return release;
    if (_rows.isEmpty) {
      try {
        await check();
      } on Exception {
        return release;
      }
    }
    final row = _rows
        .where((e) => ReleaseCatalog.versionOf(e) == release.version)
        .firstOrNull;
    if (row == null) return release;
    try {
      return await _detail(row);
    } on Exception {
      // An invalid descriptor cannot silently downgrade to an unverified file.
      return _summary(row);
    }
  }

  static Future<YuriRelease> _detail(JsonRelease row) async {
    final catalog = _catalog;
    final key = '${row['tag_name']}:${catalog.language}';
    if (_detailCache.length > 8) _detailCache.remove(_detailCache.keys.first);
    try {
      return await (_detailCache[key] ??= _load(catalog, row));
    } catch (_) {
      _detailCache.remove(key);
      rethrow;
    }
  }

  static Future<YuriRelease> _load(
    ReleaseCatalog catalog,
    JsonRelease row,
  ) async {
    final descriptor = ReleaseCatalog.find(row, ReleaseCatalog.descriptorName);
    if (descriptor == null) return catalog.parse(row);
    final data = await ReleaseTransport.bytes(descriptor, 128 << 10);
    final document = jsonDecode(utf8.decode(data));
    if (document is! JsonRelease) throw const FormatException('Bad descriptor');
    catalog.parse(row, manifest: document);
    Uint8List? icon;
    String? changelog;
    if (document['icon'] != null) {
      try {
        final image = ReleaseCatalog.verified(row, document['icon']);
        icon = await ReleaseTransport.bytes(image, 2 << 20);
      } on Exception {
        // Use the local artwork until the remote image is available.
      }
    }
    try {
      final log = catalog.notes(row, document);
      if (log != null) {
        changelog = utf8.decode(await ReleaseTransport.bytes(log, 256 << 10));
      }
    } on Exception {
      // Retain release.body for offline or absent translations.
    }
    return catalog.parse(
      row,
      manifest: document,
      changelog: changelog,
      icon: icon,
    );
  }

  static bool _saving = false;

  static Future<bool> download(YuriRelease release, ReleaseAsset file) async {
    await identify();
    if (!_stable ||
        _saving ||
        !release.canDownload ||
        !release.assets.contains(file) ||
        Version.parse(release.version) <= Version.parse(_installed)) {
      return false;
    }
    final row = _rows
        .where((e) => ReleaseCatalog.versionOf(e) == release.version)
        .firstOrNull;
    if (row == null) return false;
    final remote = ReleaseCatalog.find(row, file.name);
    if (remote == null || remote.url != file.url || remote.size != file.size) {
      throw const FormatException('Installer not in release');
    }
    if (file.sha256 == null || Platform.isIOS) {
      return launchUrl(
        Uri.parse(file.url),
        mode: LaunchMode.externalApplication,
      );
    }
    _saving = true;
    Directory? tempDir;
    try {
      final root = await getTemporaryDirectory();
      tempDir = await root.createTemp('yuri-update-');
      final temp = File('${tempDir.path}/${file.name}');
      await ReleaseTransport.save(file, temp);
      if (Platform.isAndroid) {
        return await const MethodChannel('yuri/release').invokeMethod<bool>(
              'save',
              {'name': file.name, 'path': temp.path},
            ) ??
            false;
      }
      final uri = await FilePicker.saveFile(
        fileName: file.name,
        bytes: Uint8List(0),
      );
      if (uri == null) return false;
      await temp.copy(uri.toFilePath());
      return true;
    } finally {
      _saving = false;
      if (tempDir != null) {
        try {
          await tempDir.delete(recursive: true);
        } on FileSystemException {
          // The OS can defer removal of temporary files.
        }
      }
    }
  }
}
