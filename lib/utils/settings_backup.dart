import 'package:yuri/http/sponsor_block_servers.dart';
import 'package:yuri/models/common/app_language.dart';
import 'package:yuri/models/common/comment_plus_one_mode.dart';
import 'package:yuri/models/user/danmaku_rule.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/preference_policy.dart';

abstract final class SettingsBackup {
  static const int defaultThemeColorIndex = 0;
  static const String exPiliPlusSection = 'ExPiliplus';
  static const _skipSourceSettingsVersion = 1;
  static const _legacyReplyUsernameFilterKey = 'replyUsernameFilter';

  static const _exPiliPlusSettingKeys = {
    SettingBoxKey.appLanguage,
    SettingBoxKey.enablePermanentDynamicBlock,
    SettingBoxKey.skipSourceSettingsVersion,
    SettingBoxKey.enableSponsorBlock,
    SettingBoxKey.enableBiliSmartSkip,
    SettingBoxKey.smartSkipSettings,
    SettingBoxKey.smartSkipLimit,
    SettingBoxKey.smartSkipColor,
    SettingBoxKey.smartSkipToast,
    SettingBoxKey.blockExtraServers,
    SettingBoxKey.blockServers,
    SettingBoxKey.blockAutoServers,
    SettingBoxKey.customThemeColor,
    SettingBoxKey.showRandomVideoButton,
    SettingBoxKey.showHomeSearchButton,
    SettingBoxKey.autoLikeOpenedVideo,
    SettingBoxKey.showFsGifBtn,
    SettingBoxKey.commentPlusOneMode,
    SettingBoxKey.replyUsernameFilter,
    SettingBoxKey.replyUsernameFilterList,
    SettingBoxKey.replyUidLengthLimit,
    SettingBoxKey.replyMinLevel,
    SettingBoxKey.replyFollowedUploaderMids,
    SettingBoxKey.replyFollowedUploaderDebug,
    SettingBoxKey.minUpFollowerCountForRecommend,
  };

  /// Keeps the custom theme color field in every new backup.
  ///
  /// `null` means that the user is using dynamic color or a PiliPlus preset.
  static Map<String, dynamic> prepareForExport(Map<dynamic, dynamic> source) {
    final result = _stringKeyed(source)
      ..remove(_legacyReplyUsernameFilterKey)
      ..addAll(skipSourceUpgrade(source))
      ..putIfAbsent(
        SettingBoxKey.appLanguage,
        () => AppLanguage.simplifiedChinese.storageValue,
      )
      ..putIfAbsent(SettingBoxKey.customThemeColor, () => null)
      ..putIfAbsent(SettingBoxKey.enablePermanentDynamicBlock, () => false)
      ..putIfAbsent(SettingBoxKey.enableSponsorBlock, () => false)
      ..putIfAbsent(SettingBoxKey.enableBiliSmartSkip, () => false)
      ..putIfAbsent(SettingBoxKey.blockExtraServers, () => <String>[])
      ..putIfAbsent(SettingBoxKey.showRandomVideoButton, () => false)
      ..putIfAbsent(SettingBoxKey.showHomeSearchButton, () => false)
      ..putIfAbsent(SettingBoxKey.autoLikeOpenedVideo, () => false)
      ..putIfAbsent(SettingBoxKey.showFsGifBtn, () => true)
      ..putIfAbsent(SettingBoxKey.replyFollowedUploaderMids, () => <int>[])
      ..putIfAbsent(SettingBoxKey.replyFollowedUploaderDebug, () => false)
      ..putIfAbsent(
        SettingBoxKey.commentPlusOneMode,
        () => CommentPlusOneMode.disabled.index,
      );
    for (final field in PreferencePolicy.all) {
      if (field.exportDefault) {
        result.putIfAbsent(field.key, () => field.defaultValue);
      }
    }
    result.putIfAbsent(
      SettingBoxKey.blockAutoServers,
      () => result[SettingBoxKey.blockServers] == null,
    );
    result[SettingBoxKey.blockServers] = _blockServers(result);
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
    final bannedUps = _dynamicBannedUpList(
      localCache[LocalCacheKey.dynamicBannedUpList],
    );
    return {
      for (final key in _exPiliPlusSettingKeys)
        if (setting.containsKey(key)) key: setting[key],
      LocalCacheKey.dynamicBannedMids: _dynamicBannedMids(
        localCache[LocalCacheKey.dynamicBannedMids],
        bannedUps,
      ),
      LocalCacheKey.dynamicBannedUpList: bannedUps,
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
    final result = _stringKeyed(source)..remove(_legacyReplyUsernameFilterKey);
    if (exPiliPlus != null) {
      final exPiliPlusSetting = _stringKeyed(exPiliPlus);
      for (final key in _exPiliPlusSettingKeys) {
        if (exPiliPlusSetting.containsKey(key)) {
          result[key] = exPiliPlusSetting[key];
        }
      }
    }
    result.addAll(skipSourceUpgrade(result));
    result.putIfAbsent(
      SettingBoxKey.blockAutoServers,
      () => result[SettingBoxKey.blockServers] == null,
    );
    result[SettingBoxKey.blockServers] = _blockServers(result);
    result[SettingBoxKey.enableSponsorBlock] =
        result[SettingBoxKey.enableSponsorBlock] == true;
    result[SettingBoxKey.enableBiliSmartSkip] =
        result[SettingBoxKey.enableBiliSmartSkip] == true;
    result[SettingBoxKey.replyFollowedUploaderDebug] =
        result[SettingBoxKey.replyFollowedUploaderDebug] == true;
    result[SettingBoxKey.replyFollowedUploaderMids] = _intList(
      result[SettingBoxKey.replyFollowedUploaderMids],
    ).where((mid) => mid > 0).toList();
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

  /// The local-only previews reused the remote opt-in key. Unversioned values
  /// without a distinct local flag or community settings cannot identify which
  /// option was enabled. Preserve local detection without enabling requests in
  /// that case.
  static Map<String, dynamic> skipSourceUpgrade(
    Map<dynamic, dynamic> source, {
    bool hasLegacyDesktopSettings = false,
    bool installedRelease = false,
  }) {
    final version = source[SettingBoxKey.skipSourceSettingsVersion];
    if (version is int && version >= _skipSourceSettingsVersion) {
      return const {};
    }

    final result = <String, dynamic>{
      SettingBoxKey.skipSourceSettingsVersion: _skipSourceSettingsVersion,
    };
    final preview =
        hasLegacyDesktopSettings ||
        const [
          SettingBoxKey.smartSkipSettings,
          SettingBoxKey.desktopPlaybackSidebarWidth,
          SettingBoxKey.showDesktopDanmakuBar,
          SettingBoxKey.desktopHoverVideoPreview,
        ].any(source.containsKey);
    final hasCommunitySettings = const [
      SettingBoxKey.blockServer,
      SettingBoxKey.blockServers,
      SettingBoxKey.blockExtraServers,
      SettingBoxKey.blockUserID,
      SettingBoxKey.blockSettings,
      SettingBoxKey.blockTrack,
    ].any((key) => source[key] != null);
    final localOptIn = source[SettingBoxKey.enableBiliSmartSkip];
    final legacyOptIn = source[SettingBoxKey.enableSponsorBlock];
    final sharedMeansLocal =
        localOptIn is! bool &&
        (preview ||
            !installedRelease && legacyOptIn == true && !hasCommunitySettings);
    if (sharedMeansLocal && legacyOptIn is bool) {
      result[SettingBoxKey.enableSponsorBlock] = false;
      result[SettingBoxKey.enableBiliSmartSkip] = legacyOptIn;
    }
    if (!sharedMeansLocal && localOptIn != true) return result;

    for (final (shared, local) in const [
      (SettingBoxKey.blockLimit, SettingBoxKey.smartSkipLimit),
      (SettingBoxKey.blockColor, SettingBoxKey.smartSkipColor),
      (SettingBoxKey.blockToast, SettingBoxKey.smartSkipToast),
    ]) {
      if (!source.containsKey(local) && source[shared] != null) {
        result[local] = source[shared];
      }
    }
    if (!preview &&
        localOptIn == true &&
        !source.containsKey(SettingBoxKey.smartSkipSettings) &&
        source[SettingBoxKey.blockSettings] is List) {
      result[SettingBoxKey.smartSkipSettings] =
          source[SettingBoxKey.blockSettings];
    }
    return result;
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
    final bannedUps = _dynamicBannedUpList(
      exPiliPlus[LocalCacheKey.dynamicBannedUpList],
    );
    return {
      if (exPiliPlus.containsKey(LocalCacheKey.danmakuFilterRules))
        LocalCacheKey.danmakuFilterRules: _ruleFilter(
          exPiliPlus[LocalCacheKey.danmakuFilterRules],
        ),
      LocalCacheKey.dynamicBannedMids: _dynamicBannedMids(
        exPiliPlus[LocalCacheKey.dynamicBannedMids],
        bannedUps,
      ).toSet(),
      LocalCacheKey.dynamicBannedUpList: bannedUps,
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

  static List<int> _dynamicBannedMids(
    Object? source,
    List<Map<String, Object?>> records,
  ) => _intList(
    source is Iterable ? source : records.map((item) => item['mid']),
  );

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
