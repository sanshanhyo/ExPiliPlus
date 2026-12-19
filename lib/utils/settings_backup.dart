import 'package:ex_piliplus/http/sponsor_block_servers.dart';
import 'package:ex_piliplus/models/common/app_language.dart';
import 'package:ex_piliplus/models/common/comment_plus_one_mode.dart';
import 'package:ex_piliplus/models/user/danmaku_rule.dart';
import 'package:ex_piliplus/utils/storage_key.dart';

abstract final class SettingsBackup {
  static const int defaultThemeColorIndex = 0;
  static const String exPiliPlusSection = 'ExPiliplus';

  static const _exPiliPlusSettingKeys = {
    SettingBoxKey.appLanguage,
    SettingBoxKey.enablePermanentDynamicBlock,
    SettingBoxKey.enableBiliSmartSkip,
    SettingBoxKey.blockExtraServers,
    SettingBoxKey.blockServers,
    SettingBoxKey.blockServerWritable,
    SettingBoxKey.blockServerExcluded,
    SettingBoxKey.blockServerRemoteEnabled,
    SettingBoxKey.customThemeColor,
    SettingBoxKey.showRandomVideoButton,
    SettingBoxKey.showHomeSearchButton,
    SettingBoxKey.autoLikeOpenedVideo,
    SettingBoxKey.showFsGifBtn,
    SettingBoxKey.commentPlusOneMode,
    SettingBoxKey.replyUsernameFilter,
    SettingBoxKey.replyUsernameFilterList,
    SettingBoxKey.replyUidLengthLimit,
  };

  /// Keeps the custom theme color field in every new backup.
  ///
  /// `null` means that the user is using dynamic color or a PiliPlus preset.
  static Map<String, dynamic> prepareForExport(Map<dynamic, dynamic> source) {
    final result = _stringKeyed(source)
      ..putIfAbsent(
        SettingBoxKey.appLanguage,
        () => AppLanguage.simplifiedChinese.storageValue,
      )
      ..putIfAbsent(SettingBoxKey.customThemeColor, () => null)
      ..putIfAbsent(SettingBoxKey.enablePermanentDynamicBlock, () => false)
      ..putIfAbsent(SettingBoxKey.enableBiliSmartSkip, () => false)
      ..putIfAbsent(SettingBoxKey.blockExtraServers, () => <String>[])
      ..putIfAbsent(SettingBoxKey.showRandomVideoButton, () => false)
      ..putIfAbsent(SettingBoxKey.showHomeSearchButton, () => false)
      ..putIfAbsent(SettingBoxKey.autoLikeOpenedVideo, () => false)
      ..putIfAbsent(SettingBoxKey.showFsGifBtn, () => true)
      ..putIfAbsent(SettingBoxKey.replyUsernameFilterList, () => '')
      ..putIfAbsent(SettingBoxKey.replyUidLengthLimit, () => 0)
      ..putIfAbsent(
        SettingBoxKey.commentPlusOneMode,
        () => CommentPlusOneMode.disabled.index,
      );
    _prepareBlockServers(result);
    // Older versions need this flag to apply restored username terms.
    final usernameTerms = result[SettingBoxKey.replyUsernameFilterList];
    result[SettingBoxKey.replyUsernameFilter] =
        usernameTerms is String &&
        usernameTerms.split('|').any((term) => term.trim().isNotEmpty);
    return result;
  }

  static Map<String, dynamic> prepareExPiliPlusForExport(
    Map<dynamic, dynamic> settingSource,
    Map<dynamic, dynamic> localCacheSource,
  ) {
    final setting = prepareForExport(settingSource);
    final localCache = _stringKeyed(localCacheSource);
    return {
      for (final key in _exPiliPlusSettingKeys) key: setting[key],
      LocalCacheKey.dynamicBannedMids: _intList(
        localCache[LocalCacheKey.dynamicBannedMids],
      ),
      LocalCacheKey.dynamicBannedUpList: _dynamicBannedUpList(
        localCache[LocalCacheKey.dynamicBannedUpList],
      ),
      LocalCacheKey.commentPlusOneUpMids: _intList(
        localCache[LocalCacheKey.commentPlusOneUpMids],
      ),
      if (localCache[LocalCacheKey.danmakuFilterRules]
          case final RuleFilter rule)
        LocalCacheKey.danmakuFilterRules: {
          'text': rule.dmFilterString,
          'regex': rule.dmRegExp.map((item) => item.pattern).toList(),
          'uid': rule.dmUid.toList()..sort(),
        },
    };
  }

  /// Makes backups created before custom theme colors deterministic.
  ///
  /// A missing or invalid custom color falls back to the original green preset,
  /// rather than inheriting the color currently stored on the device.
  static Map<String, dynamic> prepareForImport(
    Map<dynamic, dynamic> source, {
    Map<dynamic, dynamic>? exPiliPlus,
  }) {
    final result = _stringKeyed(source);
    if (exPiliPlus != null) {
      final exPiliPlusSetting = _stringKeyed(exPiliPlus);
      for (final key in _exPiliPlusSettingKeys) {
        if (exPiliPlusSetting.containsKey(key)) {
          result[key] = exPiliPlusSetting[key];
        }
      }
    }
    _prepareBlockServers(result);
    result[SettingBoxKey.enableBiliSmartSkip] =
        result[SettingBoxKey.enableBiliSmartSkip] == true;
    if (result.containsKey(SettingBoxKey.commentPlusOneMode)) {
      result[SettingBoxKey.commentPlusOneMode] = CommentPlusOneMode.fromStorage(
        result[SettingBoxKey.commentPlusOneMode],
      ).index;
    }
    result[SettingBoxKey.appLanguage] = AppLanguage.fromStorage(
      result[SettingBoxKey.appLanguage],
    ).storageValue;

    final hasCustomThemeColor = result.containsKey(
      SettingBoxKey.customThemeColor,
    );
    final customThemeColor = result[SettingBoxKey.customThemeColor];
    final isValidCustomThemeColor =
        customThemeColor == null ||
        (customThemeColor is int &&
            customThemeColor >= 0 &&
            customThemeColor <= 0xFFFFFFFF);

    if (!hasCustomThemeColor || !isValidCustomThemeColor) {
      result
        ..remove(SettingBoxKey.customThemeColor)
        ..[SettingBoxKey.customColor] = defaultThemeColorIndex
        ..[SettingBoxKey.dynamicColor] = false;
    } else if (customThemeColor == null) {
      // The nullable marker only distinguishes new JSON backups from old ones.
      result.remove(SettingBoxKey.customThemeColor);
    }
    return result;
  }

  static void _prepareBlockServers(Map<String, dynamic> source) {
    final stored = source[SettingBoxKey.blockServers];
    final local = _blockServers(source);
    final writable = source[SettingBoxKey.blockServerWritable];
    final excluded = SponsorBlockServers.excluded(
      source[SettingBoxKey.blockServerExcluded],
      stored,
    );
    final remoteEnabled = SponsorBlockServers.remoteEnabled(
      source[SettingBoxKey.blockServerRemoteEnabled],
      local,
    );
    source[SettingBoxKey.blockServers] = local;
    source[SettingBoxKey.blockServerWritable] = writable is List
        ? SponsorBlockServers.normalizeList(writable)
        : local;
    source[SettingBoxKey.blockServerExcluded] = excluded;
    source[SettingBoxKey.blockServerRemoteEnabled] = remoteEnabled;
  }

  static List<String> _blockServers(Map<String, dynamic> source) {
    final legacy = source[SettingBoxKey.blockServer];
    final additional = source[SettingBoxKey.blockExtraServers];
    return SponsorBlockServers.resolveConfigured(
      source[SettingBoxKey.blockServers],
      legacyServer: legacy is String ? legacy : null,
      legacyAdditional: additional is List
          ? additional.whereType<String>()
          : const [],
    );
  }

  static Map<String, dynamic> prepareExPiliPlusLocalCacheForImport(
    Map<dynamic, dynamic> source,
  ) {
    final exPiliPlus = _stringKeyed(source);
    return {
      if (exPiliPlus.containsKey(LocalCacheKey.danmakuFilterRules))
        LocalCacheKey.danmakuFilterRules: _ruleFilter(
          exPiliPlus[LocalCacheKey.danmakuFilterRules],
        ),
      LocalCacheKey.dynamicBannedMids: _intList(
        exPiliPlus[LocalCacheKey.dynamicBannedMids],
      ).toSet(),
      LocalCacheKey.dynamicBannedUpList: _dynamicBannedUpList(
        exPiliPlus[LocalCacheKey.dynamicBannedUpList],
      ),
      LocalCacheKey.commentPlusOneUpMids: _intList(
        exPiliPlus[LocalCacheKey.commentPlusOneUpMids],
      ).toSet(),
    };
  }

  static RuleFilter _ruleFilter(Object? source) {
    if (source is! Map) {
      throw const FormatException('Invalid danmaku filter rules');
    }
    final text = List<String>.from(source['text'] as List);
    final regex = List<String>.from(source['regex'] as List);
    final uid = List<String>.from(source['uid'] as List);
    return RuleFilter(
      text,
      regex.map((pattern) => RegExp(pattern, caseSensitive: false)).toList(),
      uid.toSet(),
    );
  }

  static List<int> _intList(Object? source) {
    if (source is! Iterable) return const [];
    final result = source.whereType<int>().toSet().toList()..sort();
    return result;
  }

  static List<Map<String, Object?>> _dynamicBannedUpList(Object? source) {
    if (source is! Iterable) return const [];
    final result = <Map<String, Object?>>[];
    for (final item in source) {
      if (item is! Map || item['mid'] is! int) continue;
      result.add({
        'mid': item['mid'] as int,
        'name': item['name'] is String ? item['name'] as String : '',
        'face': item['face'] is String ? item['face'] as String : null,
      });
    }
    return result;
  }

  static Map<String, dynamic> _stringKeyed(Map<dynamic, dynamic> source) {
    return source.map(
      (key, value) => MapEntry(key.toString(), value),
    );
  }
}
