import 'dart:typed_data';

import 'package:pub_semver/pub_semver.dart';
import 'package:yuri/common/constants.dart';
import 'package:yuri/utils/update_policy.dart';

final class ReleaseAsset {
  const ReleaseAsset({
    required this.name,
    required this.url,
    required this.size,
    this.sha256,
  });

  final String name;
  final String url;
  final int size;
  final String? sha256;
  String get ext => name.endsWith('.tar.gz') ? 'tar.gz' : name.split('.').last;
}

final class YuriRelease {
  const YuriRelease({
    required this.version,
    this.codename = '',
    this.channel = 'stable',
    this.changelog = '',
    this.build,
    this.iconUrl,
    this.iconBytes,
    this.themeColor,
    this.themeColorDark,
    this.publishedAt,
    this.assets = const [],
    this.canDownload = false,
    this.isPreview = false,
  });

  final String version;
  final String codename;
  final String channel;
  final String changelog;
  final int? build;
  final String? iconUrl;
  final Uint8List? iconBytes;
  final int? themeColor;
  final int? themeColorDark;
  final DateTime? publishedAt;
  final List<ReleaseAsset> assets;
  final bool canDownload;
  final bool isPreview;
  int? get size => assets.firstOrNull?.size;
}

typedef JsonRelease = Map<String, dynamic>;

/// One model for the old GitHub release body and the optional v2 descriptor.
/// The GitHub release owns the asset list. A descriptor cannot redirect a
/// download or change its version, size, platform, or published digest.
final class ReleaseCatalog {
  const ReleaseCatalog({
    required this.platform,
    required this.installed,
    required this.build,
    this.architectures = const [],
    this.language = 'zh-CN',
  });

  final String platform;
  final String installed;
  final int build;
  final List<String> architectures;
  final String language;

  static const descriptorName = 'update.json';
  static const maxAssetBytes = 1024 * 1024 * 1024;
  static final _digest = RegExp(r'^[a-fA-F0-9]{64}$');
  static final _name = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._+-]{0,199}$');
  static final _tag = RegExp(r'^v?\d+\.\d+\.\d+$');

  static String seriesName(String version) =>
      version.startsWith('2.0.') ? 'Gamemode ONE' : '';

  static List<JsonRelease> stable(Object? raw) {
    if (raw is! List) throw const FormatException('Invalid release feed');
    final unique = <Version, JsonRelease>{};
    for (final item in raw.whereType<JsonRelease>()) {
      final tag = item['tag_name'];
      if (tag is! String ||
          !_tag.hasMatch(tag) ||
          item['draft'] == true ||
          item['prerelease'] == true) {
        continue;
      }
      final version = UpdatePolicy.tryParse(tag);
      if (version != null) unique[version] = item;
    }
    final versions = unique.keys.toList()..sort((a, b) => b.compareTo(a));
    return [for (final version in versions) unique[version]!];
  }

  static String versionOf(JsonRelease item) =>
      UpdatePolicy.normalizeTag(item['tag_name'] as String);

  static ReleaseAsset asset(JsonRelease row, JsonRelease data) {
    final name = data['name'];
    final size = data['size'];
    final url = data['browser_download_url'] ?? data['url'];
    final hash = data['sha256'] ?? data['digest'];
    final digest = hash is String && hash.startsWith('sha256:')
        ? hash.substring(7)
        : hash;
    final tag = row['tag_name'];
    if (tag is! String ||
        !_tag.hasMatch(tag) ||
        name is! String ||
        !_name.hasMatch(name) ||
        size is! int ||
        size < 1 ||
        size > maxAssetBytes ||
        url != '${Constants.sourceCodeUrl}/releases/download/$tag/$name' ||
        (digest != null && (digest is! String || !_digest.hasMatch(digest)))) {
      throw const FormatException('Invalid release asset');
    }
    return ReleaseAsset(
      name: name,
      size: size,
      url: url as String,
      sha256: (digest as String?)?.toLowerCase(),
    );
  }

  static ReleaseAsset? find(JsonRelease row, String name) {
    final list = row['assets'];
    if (list is! List) return null;
    final matches = list.whereType<JsonRelease>().where(
      (e) => e['name'] == name,
    );
    if (matches.isEmpty) return null;
    return asset(row, matches.single);
  }

  static ReleaseAsset verified(JsonRelease row, Object? value) {
    if (value is! JsonRelease || value['name'] is! String) {
      throw const FormatException('Missing release asset');
    }
    final file = asset(row, value);
    final actual = find(row, file.name);
    if (actual == null ||
        actual.size != file.size ||
        actual.url != file.url ||
        file.sha256 == null ||
        (actual.sha256 != null && actual.sha256 != file.sha256)) {
      throw const FormatException('Mismatched release asset');
    }
    return file;
  }

  static int? _color(Object? color) {
    if (color is! String || !RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(color)) {
      return null;
    }
    return 0xff000000 | int.parse(color.substring(1), radix: 16);
  }

  ReleaseAsset? notes(JsonRelease row, JsonRelease manifest) {
    final logs = manifest['changelog'];
    if (logs is! JsonRelease || logs.isEmpty) return null;
    return verified(row, logs[language] ?? logs['zh-CN'] ?? logs['en-US']);
  }

  // Strict, anchored patterns also reject signatures, symbols, Dev builds
  // and assets whose version doesn't match the surrounding GitHub release.
  int? _priority(String name, String version, String? arch) {
    final prefix = RegExp(
      '^(?:Yuri|ExPiliplus)_${platform}_${RegExp.escape(version)}',
      caseSensitive: false,
    );
    if (!prefix.hasMatch(name)) return null;
    final suffix = name.replaceFirst(prefix, '').toLowerCase();
    switch (platform) {
      case 'android':
        for (final (i, abi) in [...architectures, 'universal'].indexed) {
          if (suffix == '_$abi.apk' && (arch == null || arch == abi)) return i;
        }
      case 'ios':
        if (suffix == '.ipa' && (arch == null || arch == 'arm64')) return 0;
      case 'macos':
        if (suffix == '.dmg' && (arch == null || arch == 'universal')) return 0;
      case 'windows':
        if (arch != null && arch != 'x64') return null;
        if (suffix == '_x64_setup.exe') return 0;
        if (suffix == '_x64_portable.zip') return 1;
      case 'linux':
        if (arch != null && arch != 'x64') return null;
        const suffixes = [
          '_amd64.deb',
          '_amd64.rpm',
          '_amd64.tar.gz',
          '_amd64.appimage',
        ];
        if (suffixes.contains(suffix)) return suffixes.indexOf(suffix);
    }
    return null;
  }

  YuriRelease parse(
    JsonRelease row, {
    JsonRelease? manifest,
    String? changelog,
    Uint8List? icon,
  }) {
    final version = versionOf(row);
    final isNewer = Version.parse(version) > Version.parse(installed);
    final files = <int, ReleaseAsset>{};
    final body = row['body'];
    var codename = seriesName(version);
    int? targetBuild;
    if (manifest != null) {
      final number = manifest['build'];
      final title = manifest['codename'];
      if (manifest['schema'] != 1 ||
          manifest['channel'] != 'stable' ||
          manifest['version'] != version ||
          number is! int ||
          number < 1 ||
          number > 2100000000 ||
          title is! String ||
          title.trim().isEmpty ||
          title.length > 80 ||
          manifest['assets'] is! List) {
        throw const FormatException('Invalid release metadata');
      }
      targetBuild = number;
      codename = title.trim();
      for (final data in manifest['assets'] as List) {
        if (data is! JsonRelease || data['platform'] != platform) continue;
        final file = verified(row, data);
        final arch = data['arch'];
        if (arch is! String) {
          throw const FormatException('Missing architecture');
        }
        final rank = _priority(file.name, version, arch);
        if (rank == null) continue;
        if (files.containsKey(rank)) {
          throw const FormatException('Duplicate asset');
        }
        files[rank] = file;
      }
    } else if (row['assets'] is List) {
      for (final data in (row['assets'] as List).whereType<JsonRelease>()) {
        final name = data['name'];
        if (name is! String) continue;
        final rank = _priority(name, version, null);
        if (rank == null) continue;
        files[rank] = asset(row, data);
      }
    }
    final order = files.keys.toList()..sort();
    final selected = [for (final key in order) files[key]!];
    final theme = manifest?['theme'];
    return YuriRelease(
      version: version,
      build: targetBuild,
      codename: codename,
      themeColor: theme is JsonRelease ? _color(theme['light']) : null,
      themeColorDark: theme is JsonRelease ? _color(theme['dark']) : null,
      iconBytes: icon,
      iconUrl: icon == null
          ? null
          : (manifest?['icon'] as JsonRelease?)?['url'] as String?,
      changelog: changelog ?? (body is String ? body : ''),
      publishedAt: DateTime.tryParse(row['published_at']?.toString() ?? ''),
      assets: List.unmodifiable(
        platform == 'android' ? selected.take(1) : selected,
      ),
      canDownload:
          isNewer &&
          (targetBuild == null || targetBuild > build) &&
          selected.isNotEmpty,
    );
  }
}
