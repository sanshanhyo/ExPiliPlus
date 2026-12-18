import 'package:ex_piliplus/utils/settings_import_schema.dart';
import 'package:ex_piliplus/utils/settings_backup.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:hive_ce/hive.dart';
import 'package:synchronized/synchronized.dart';

/// A decoded draft is still inert. No box is touched until the user has
/// confirmed it and every supplied section has passed validation.
final class SettingsImportPlan {
  const SettingsImportPlan._(this.settings, this.video, this.localCache);

  static const versionKey = 'settingsFormatVersion';
  static const version = 1;

  final Map<String, dynamic>? settings;
  final Map<String, dynamic>? video;
  final Map<String, dynamic> localCache;

  static Map<String, dynamic>? _section(Map source, String name) {
    if (!source.containsKey(name)) return null;
    final value = source[name];
    if (value is! Map ||
        value.keys.any((k) => k is! String || k.isEmpty || k.length > 255)) {
      throw FormatException('Invalid settings section: $name');
    }
    return Map<String, dynamic>.from(value);
  }

  factory SettingsImportPlan.parse(
    Map<String, dynamic> data, {
    required String settingsKey,
    required String videoKey,
    bool archive = false,
  }) {
    // Files predating this field are valid legacy exports.
    if (data.containsKey(versionKey) &&
        (data[versionKey] is! int || data[versionKey] != version)) {
      throw const FormatException('Unsupported settings format');
    }
    final raw = _section(data, settingsKey);
    final video = _section(data, videoKey);
    final extra = _section(data, SettingsBackup.exPiliPlusSection);
    if ((raw == null && video == null) ||
        (archive && (raw == null || video == null)) ||
        ((raw == null || raw.isEmpty) && (video == null || video.isEmpty))) {
      throw const FormatException('No settings data');
    }
    if (raw == null && extra != null) {
      throw const FormatException('Missing base settings');
    }
    if (raw != null) SettingsImportSchema.validateSettings(raw);
    if (extra != null) {
      SettingsImportSchema.validateSettings(extra, extension: true);
    }
    if (video != null) SettingsImportSchema.validateVideo(video);
    // Older standalone exports may contain only one section. Missing
    // sections retain the existing data, unlike an explicitly empty box.
    final prepared = raw == null
        ? null
        : SettingsBackup.prepareForImport(
            raw,
            exPiliPlus: extra,
          );
    final cache = extra == null
        ? <String, dynamic>{}
        : SettingsBackup.prepareExPiliPlusLocalCacheForImport(extra);
    if (extra != null) {
      // A partial extension must not implicitly clear local user lists.
      if (!extra.containsKey(LocalCacheKey.dynamicBannedMids) &&
          !extra.containsKey(LocalCacheKey.dynamicBannedUpList)) {
        cache
          ..remove(LocalCacheKey.dynamicBannedMids)
          ..remove(LocalCacheKey.dynamicBannedUpList);
      }
      if (!extra.containsKey(LocalCacheKey.commentPlusOneUpMids)) {
        cache.remove(LocalCacheKey.commentPlusOneUpMids);
      }
    }
    return SettingsImportPlan._(prepared, video, cache);
  }
}

/// Hive transactions only cover one box. Serialize restores and compensate
/// completed writes in reverse order if a later box fails. The local cache
/// contains unrelated session state, so snapshot only the keys being replaced.
final class SettingsImporter {
  SettingsImporter(this.settings, this.video, this.localCache);
  final Box<dynamic> settings;
  final Box<dynamic> video;
  final Box<dynamic> localCache;
  final Lock _lock = Lock();

  Future<void> apply(SettingsImportPlan plan) => _lock.synchronized(() async {
    final undo = <Future<void> Function()>[];
    Future<void> write(
      Box<dynamic> box,
      Map<String, dynamic> values, {
      bool patch = false,
    }) async {
      final before = patch
          ? <dynamic, dynamic>{
              for (final key in values.keys)
                if (box.containsKey(key)) key: box.get(key),
            }
          : box.toMap();
      final added = values.keys
          .where((key) => !before.containsKey(key))
          .toList();
      final removed = before.keys
          .where((key) => !values.containsKey(key))
          .toList();
      undo.add(() async {
        if (before.isNotEmpty) await box.putAll(before);
        if (added.isNotEmpty) await box.deleteAll(added);
      });
      if (values.isNotEmpty) await box.putAll(values);
      if (removed.isNotEmpty) await box.deleteAll(removed);
    }

    try {
      if (plan.settings case final fields?) await write(settings, fields);
      if (plan.video case final fields?) await write(video, fields);
      if (plan.localCache.isNotEmpty) {
        await write(localCache, plan.localCache, patch: true);
      }
    } catch (error, stack) {
      Object? rollbackError;
      for (final revert in undo.reversed) {
        try {
          await revert();
        } catch (failure) {
          rollbackError ??= failure;
        }
      }
      if (rollbackError != null) {
        throw StateError('Settings restore and rollback both failed');
      }
      Error.throwWithStackTrace(error, stack);
    }
  });
}
