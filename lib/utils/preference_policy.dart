import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:hive_ce/hive.dart';

/// Shared by both clients, including restores made before the UI is mounted.
/// Keep type validation, fallback, and compatibility exports in one place.
class StoredPreference<T> {
  const StoredPreference(
    this.key,
    this.defaultValue, {
    this.isValid,
    this.exportDefault = false,
  });

  final String key;
  final T defaultValue;
  final bool Function(T value)? isValid;
  final bool exportDefault;

  bool accepts(Object? value) => value is T && (isValid?.call(value) ?? true);

  T read(Box<dynamic> box) {
    final value = box.get(key);
    return accepts(value) ? value as T : defaultValue;
  }

  void validate(Map<dynamic, dynamic> settings) {
    if (settings.containsKey(key) && !accepts(settings[key])) {
      throw FormatException('Invalid preference: $key');
    }
  }
}

abstract final class PreferencePolicy {
  static bool _level(int value) => value >= 0 && value <= 6;
  static bool _nonNegative(int value) => value >= 0;
  static bool _pattern(String pattern) {
    try {
      RegExp(pattern, caseSensitive: false);
      return true;
    } on FormatException {
      return false;
    }
  }

  static const replyMinLevel = StoredPreference<int>(
    SettingBoxKey.replyMinLevel,
    0,
    isValid: _level,
    exportDefault: true,
  );
  static const replyUidLengthLimit = StoredPreference<int>(
    SettingBoxKey.replyUidLengthLimit,
    0,
    isValid: _nonNegative,
    exportDefault: true,
  );
  static const replyUsernameFilterList = StoredPreference<String>(
    SettingBoxKey.replyUsernameFilterList,
    '',
    exportDefault: true,
  );
  static const banWordForReply = StoredPreference<String>(
    SettingBoxKey.banWordForReply,
    '',
    isValid: _pattern,
  );
  static const blockReplyAtCount = StoredPreference<int?>(
    SettingBoxKey.blockReplyAtCount,
    null,
  );
  static const blockAtOnlyReply = StoredPreference<bool>(
    SettingBoxKey.blockAtOnlyReply,
    false,
  );
  static const antiGoodsReply = StoredPreference<bool>(
    SettingBoxKey.antiGoodsReply,
    false,
  );
  static const banWordForRecommend = StoredPreference<String>(
    SettingBoxKey.banWordForRecommend,
    '',
    isValid: _pattern,
  );
  static const banWordForDyn = StoredPreference<String>(
    SettingBoxKey.banWordForDyn,
    '',
    isValid: _pattern,
  );
  static const banWordForZone = StoredPreference<String>(
    SettingBoxKey.banWordForZone,
    '',
    isValid: _pattern,
  );
  static const webdavUri = StoredPreference<String>(
    SettingBoxKey.webdavUri,
    '',
  );
  static const webdavUsername = StoredPreference<String>(
    SettingBoxKey.webdavUsername,
    '',
  );
  static const webdavPassword = StoredPreference<String>(
    SettingBoxKey.webdavPassword,
    '',
  );
  static const webdavDirectory = StoredPreference<String>(
    SettingBoxKey.webdavDirectory,
    '/',
  );
  static const minDurationForRcmd = StoredPreference<int>(
    SettingBoxKey.minDurationForRcmd,
    0,
  );
  static const minPlayForRcmd = StoredPreference<int>(
    SettingBoxKey.minPlayForRcmd,
    0,
  );
  static const minLikeRatioForRecommend = StoredPreference<int>(
    SettingBoxKey.minLikeRatioForRecommend,
    0,
  );
  static const exemptFilterForFollowed = StoredPreference<bool>(
    SettingBoxKey.exemptFilterForFollowed,
    true,
  );
  static const applyFilterToRelatedVideos = StoredPreference<bool>(
    SettingBoxKey.applyFilterToRelatedVideos,
    true,
  );

  static const all = <StoredPreference<Object?>>[
    replyMinLevel,
    replyUidLengthLimit,
    replyUsernameFilterList,
    banWordForReply,
    blockReplyAtCount,
    blockAtOnlyReply,
    antiGoodsReply,
    banWordForRecommend,
    banWordForDyn,
    banWordForZone,
    webdavUri,
    webdavUsername,
    webdavPassword,
    webdavDirectory,
    minDurationForRcmd,
    minPlayForRcmd,
    minLikeRatioForRecommend,
    exemptFilterForFollowed,
    applyFilterToRelatedVideos,
  ];
}
