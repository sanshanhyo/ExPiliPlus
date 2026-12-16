import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:ex_piliplus/build_config.dart';
import 'package:ex_piliplus/services/app_font_manager.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/settings_backup.dart';
import 'package:ex_piliplus/common/constants.dart';
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:ex_piliplus/pages/my_reply/view.dart';
import 'package:ex_piliplus/pages/search/controller.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/device_utils.dart';
import 'package:ex_piliplus/utils/font_utils.dart';
import 'package:ex_piliplus/utils/global_data.dart';
import 'package:ex_piliplus/utils/parse_int.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:archive/archive.dart';
import 'package:get/get.dart';

class ImportResult {
  const ImportResult({required this.appliedFiles, this.message});

  final Set<String> appliedFiles;
  final String? message;

  bool get settingsApplied =>
      appliedFiles.contains(ConfigArchive.settingFileName);
  bool get accountsApplied =>
      appliedFiles.contains(ConfigArchive.accountFileName);
  bool get fontsApplied => appliedFiles.any(
    (name) => name == ConfigArchive.fontFileName || name.startsWith('fonts/'),
  );
  bool get hasAppliedData => appliedFiles.isNotEmpty;
  bool get applied => hasAppliedData;
}

abstract final class ConfigArchive {
  static const String metaFileName = 'meta.json';
  static const String settingFileName = 'setting.json';
  static const String accountFileName = 'account.json';
  static const String blacklistFileName = 'blacklist.json';
  static const String replyFileName = 'reply.json';
  static const String searchFileName = 'search.json';
  static const String fontFileName = FontUtils.kFontName;

  static const String _type = 'data_archive';

  /// 归档格式版本
  static const int _majorVersion = 0x0001;
  static const int _minorVersion = 0x0001;

  /// 搜索历史的存储 key
  static const String _searchCacheKey = 'cacheList';

  /// 解压后总大小上限
  static const int _maxTotalBytes = 64 * 1024 * 1024;

  static void export(OutputStream stream) {
    final fontFiles = AppFontManager.settingsArchiveFiles();
    final reply = _exportReply();
    final jsonFiles = [
      ArchiveFile.string(settingFileName, GStorage.exportAllSettings()),
      ArchiveFile.string(accountFileName, _exportAccount()),
      ArchiveFile.string(blacklistFileName, _exportBlacklist()),
      if (reply != null) ArchiveFile.string(replyFileName, reply),
      ArchiveFile.string(searchFileName, _exportSearch()),
      ArchiveFile.string(metaFileName, _buildMeta(fontFiles.keys)),
    ];
    final hasLegacyFont = FontUtils.fontFile.existsSync();
    final totalBytes =
        jsonFiles.fold<int>(0, (sum, file) => sum + file.size) +
        fontFiles.values.fold<int>(0, (sum, file) => sum + file.lengthSync()) +
        (hasLegacyFont ? FontUtils.fontFile.lengthSync() : 0);
    if (totalBytes > _maxTotalBytes) {
      throw const FormatException('Archive exceeds the size limit');
    }
    final zip = ZipEncoder()..startEncode(stream);
    for (final file in jsonFiles) {
      zip.add(file);
    }
    if (hasLegacyFont) {
      zip.add(
        ArchiveFile.stream(
          fontFileName,
          InputFileStream(FontUtils.fontFile.path),
        ),
      );
    }
    for (final entry in fontFiles.entries) {
      zip.add(ArchiveFile.stream(entry.key, InputFileStream(entry.value.path)));
    }
    zip.endEncode();
    return;
  }

  /// Snapshot live settings before doing file hashing and compression off the UI.
  static Future<Uint8List> exportBytes() {
    final fontFiles = AppFontManager.settingsArchiveFiles(
      verifyChecksum: false,
    );
    final reply = _exportReply();
    final jsonFiles = <String, String>{
      settingFileName: GStorage.exportAllSettings(),
      accountFileName: _exportAccount(),
      blacklistFileName: _exportBlacklist(),
      replyFileName: ?reply,
      searchFileName: _exportSearch(),
      metaFileName: _buildMeta(fontFiles.keys),
    };
    final paths = {
      for (final entry in fontFiles.entries) entry.key: entry.value.path,
      if (FontUtils.fontFile.existsSync())
        fontFileName: FontUtils.fontFile.path,
    };
    return Isolate.run(() => _encodeExportSnapshot(jsonFiles, paths));
  }

  static Uint8List _encodeExportSnapshot(
    Map<String, String> jsonFiles,
    Map<String, String> paths,
  ) {
    var totalBytes = jsonFiles.values.fold<int>(
      0,
      (sum, value) => sum + utf8.encode(value).length,
    );
    for (final path in paths.values) {
      totalBytes += File(path).lengthSync();
    }
    if (totalBytes > _maxTotalBytes) {
      throw const FormatException('Archive exceeds the size limit');
    }
    final files = {
      for (final entry in paths.entries)
        entry.key: File(entry.value).readAsBytesSync(),
    };
    AppFontManager.validateSettingsArchiveFiles(files);
    final archive = Archive();
    for (final entry in jsonFiles.entries) {
      archive.addFile(ArchiveFile.string(entry.key, entry.value));
    }
    for (final entry in files.entries) {
      archive.addFile(ArchiveFile.bytes(entry.key, entry.value));
    }
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  static Future<ImportResult?> import(
    Uint8List bytes, {
    required Future<bool> Function(String warning) onWarning,
  }) async {
    if (bytes.length > _maxTotalBytes) {
      throw const FormatException('Archive exceeds the size limit');
    }
    // Check the central directory before ZipDecoder can decompress links or
    // individual files. Unknown optional members remain forward compatible.
    final directory = ZipDirectory();
    var totalBytes = 0;
    final names = <String>{};
    for (final header in directory.headers(
      InputMemoryStream(bytes),
      verify: true,
      files: false,
    )) {
      final name = header.filename;
      if (!names.add(name) ||
          name.startsWith('/') ||
          name.contains('\\') ||
          name.split('/').contains('..') ||
          header.uncompressedSize < 0 ||
          ((header.externalFileAttributes >> 16) & 0xf000) == 0xa000) {
        throw const FormatException('Invalid archive entry');
      }
      totalBytes += header.uncompressedSize;
      if (totalBytes > _maxTotalBytes) {
        throw const FormatException('Archive exceeds the size limit');
      }
    }
    final archive = ZipDecoder().decodeBytes(bytes, verify: true);
    try {
      final metaFile = archive.find(metaFileName);
      if (metaFile == null || metaFile.size > 64 * 1024) {
        throw const FormatException('Invalid archive metadata');
      }
      final meta = jsonDecode(utf8.decode(metaFile.content));
      if (meta is! Map || meta['type'] != _type) {
        throw const FormatException('Invalid data archive');
      }
      final format = _parseFormat(meta['formatVersion']);
      if (format == null || format.major > _majorVersion) {
        throw const FormatException('Unsupported archive format');
      }

      final data = <String, dynamic>{};
      for (final name in [
        settingFileName,
        accountFileName,
        blacklistFileName,
        replyFileName,
        searchFileName,
      ]) {
        if (archive.find(name) case final file?) {
          try {
            data[name] = jsonDecode(utf8.decode(file.content));
          } catch (_) {
            throw FormatException('Invalid archive section: $name');
          }
        }
      }
      _validateData(data);
      final fonts = <String, Uint8List>{
        for (final name in AppFontManager.settingsArchiveFileNames)
          if (archive.find(name) case final file?) name: file.content,
      };
      AppFontManager.validateSettingsArchiveFiles(fonts);
      final legacyFont = archive.find(fontFileName)?.content;
      final warning = _warningOf(meta);
      if (warning != null && !await onWarning(warning)) return null;

      final applied = <String>{};
      final failures = <String>[];
      Future<void> apply(String name, FutureOr<void> Function() action) async {
        try {
          await action();
          applied.add(name);
        } catch (_) {
          // Do not include exception payloads, which can contain account data.
          failures.add(name);
        }
      }

      // Fonts must be on disk before imported font preferences are reloaded.
      if (fonts.isNotEmpty) {
        await apply(
          'fonts/',
          () => AppFontManager.restoreSettingsArchiveFiles(fonts),
        );
      }
      if (data.containsKey(settingFileName)) {
        await apply(
          settingFileName,
          () => _importSettings(data[settingFileName]),
        );
      }
      final accounts = data[accountFileName] as Map<String, dynamic>?;
      if (accounts != null && accounts.isNotEmpty) {
        await apply(
          accountFileName,
          () => Accounts.importJsonAccount(accounts),
        );
      }
      if (data.containsKey(blacklistFileName)) {
        await apply(
          blacklistFileName,
          () => _importBlacklist(data[blacklistFileName]),
        );
      }
      if (data.containsKey(replyFileName)) {
        await apply(replyFileName, () => _importReply(data[replyFileName]));
      }
      if (data.containsKey(searchFileName)) {
        await apply(searchFileName, () => _importSearch(data[searchFileName]));
      }
      if (legacyFont != null) {
        await apply(fontFileName, () async {
          final family = GStorage.setting.get(SettingBoxKey.appFont);
          if (family is! String || !family.contains('/')) {
            throw const FormatException('Missing legacy font family');
          }
          await ui.loadFontFromList(legacyFont, fontFamily: family);
          await FontUtils.fontFile.writeAsBytes(legacyFont);
          FontUtils.appFont = (fontFamily: family, isCustom: true);
        });
      }
      return ImportResult(
        appliedFiles: Set.unmodifiable(applied),
        message: failures.isEmpty ? null : failures.join(', '),
      );
    } finally {
      for (final file in archive) {
        file.closeSync();
      }
    }
  }

  static void _validateData(Map<String, dynamic> data) {
    try {
      if (data.values.any((value) => value == null)) {
        throw const FormatException();
      }
      if (data[settingFileName] case final setting?) {
        if (setting is! Map<String, dynamic> ||
            setting[GStorage.setting.name] is! Map ||
            setting[GStorage.video.name] is! Map) {
          throw const FormatException();
        }
        final extra = setting[SettingsBackup.exPiliPlusSection];
        SettingsBackup.prepareForImport(
          setting[GStorage.setting.name] as Map,
          exPiliPlus: extra is Map ? extra : null,
        );
        if (extra != null) {
          if (extra is! Map) throw const FormatException();
          SettingsBackup.prepareExPiliPlusLocalCacheForImport(extra);
        }
      }
      if (data[accountFileName] case final accounts?) {
        if (accounts is! Map<String, dynamic>) throw const FormatException();
        for (final value in accounts.values) {
          if (value is! Map) throw const FormatException();
          // Parse all accounts before any persistence; keep upstream merge and
          // role activation semantics in Accounts.importJsonAccount.
          final account = LoginAccount.fromJson(value);
          if (account.mid <= 0 || account.csrf.isEmpty) {
            throw const FormatException();
          }
        }
      }
      if (data[blacklistFileName] case final value?) {
        List<int>.from(value as List);
      }
      if (data[searchFileName] case final value?) {
        List<String>.from(value as List);
      }
      if (data[replyFileName] case final value?) {
        MyReply.json2ReplyProto(value as List);
      }
    } catch (_) {
      throw const FormatException('Invalid archive data');
    }
  }

  /// 生成合并警告
  static String? _warningOf(Map meta) {
    final warnings = StringBuffer();

    final format = _parseFormat(meta['formatVersion']);
    if (format != null &&
        format.major == _majorVersion &&
        format.minor > _minorVersion) {
      warnings.writeln('此数据包使用更新的归档格式（${format.toVersionString()}），部分数据可能无法识别');
    }

    final sourceApp = meta['appName'];
    if (sourceApp != Constants.appName) {
      warnings.writeln('此数据包来自「$sourceApp」，与当前应用不同，可能不完全兼容');
    }

    final packageCode = safeToInt(meta['versionCode']);
    if (packageCode != null && packageCode > BuildConfig.versionCode) {
      final versionName = meta['versionName'];
      warnings.writeln(
        '此数据包来自更新版本（v$versionName，构建号 $packageCode），'
        '当前应用较旧（v${BuildConfig.versionName}，构建号 ${BuildConfig.versionCode}），'
        '部分数据可能无法正确还原',
      );
    }
    return warnings.isEmpty ? null : warnings.toString();
  }

  /// 解析 [主, 次] 格式版本
  static VersionCode? _parseFormat(Object? value) {
    if (value is int) {
      return VersionCode(value);
    }
    return null;
  }

  static String _exportAccount() => jsonEncode(Accounts.account.toMap());

  static String _exportBlacklist() => jsonEncode(Pref.blackMids.toList());

  static String? _exportReply() {
    final box = GStorage.reply;
    if (box == null) return null;
    return jsonEncode(
      box.values.map((e) => ReplyInfo.fromBuffer(e).toProto3Json()).toList(),
    );
  }

  static String _exportSearch() {
    final list = GStorage.historyWord.get(_searchCacheKey);
    return jsonEncode(list ?? const <String>[]);
  }

  static String _buildMeta(Iterable<String> fontFiles) => jsonEncode({
    'type': _type,
    'formatVersion': const VersionCode.fromMajorMinor(
      _majorVersion,
      _minorVersion,
    ),
    'appName': Constants.appName,
    'versionCode': BuildConfig.versionCode,
    'versionName': BuildConfig.versionName,
    'commitHash': BuildConfig.commitHash,
    'buildTime': BuildConfig.buildTime,
    'platform': DeviceUtils.platformName,
    'exportTime': DateTime.now().toIso8601String(),
    'files': [
      settingFileName,
      accountFileName,
      blacklistFileName,
      if (GStorage.reply != null) replyFileName,
      searchFileName,
      if (FontUtils.fontFile.existsSync()) fontFileName,
      ...fontFiles,
    ],
  });

  static Future<void> _importSettings(Map<String, dynamic> data) async {
    // 先校验结构，避免 clear 后 putAll 失败导致旧设置丢失
    if (data[GStorage.setting.name] is! Map ||
        data[GStorage.video.name] is! Map) {
      throw ArgumentError('设置数据格式不正确');
    }
    await GStorage.importAllJsonSettings(data);
  }

  static Future<void> _importBlacklist(List<dynamic> list) async {
    // 就地覆盖，保持已有引用
    final set = GlobalData().blackMids
      ..clear()
      ..addAll(Set<int>.from(list));
    await GStorage.localCache.put(LocalCacheKey.blackMids, set);
  }

  static Future<void> _importReply(List<dynamic> list) async {
    final existing = GStorage.reply;
    final box = existing ?? await GStorage.openReplyBox();
    if (Pref.saveReply) GStorage.reply = box;
    try {
      await box.putAll(MyReply.json2ReplyProto(list));
    } finally {
      if (existing == null && GStorage.reply != box) await box.close();
    }
  }

  static Future<void> _importSearch(List<dynamic> list) async {
    final history = List<String>.from(list);
    await GStorage.historyWord.put(_searchCacheKey, history);
    // 同步刷新内存单例，避免被旧列表覆盖
    if (Get.isRegistered<BaseSearchController>()) {
      Get.find<BaseSearchController>().historyList.assignAll(history);
    }
  }
}

extension type VersionCode(int _version) {
  int get major => _version >>> 16;
  int get minor => _version & 0xFFFF;

  const VersionCode.fromMajorMinor(int major, int minor)
    : _version = (major << 16) | minor;

  String toVersionString() => '$major.$minor';
}
