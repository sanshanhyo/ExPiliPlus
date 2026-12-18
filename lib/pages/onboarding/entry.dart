import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';

/// The marker describes this installation, not the design of the guide.
/// Opening the guide from Settings bypasses this decision.
abstract final class OnboardingEntry {
  static const version = 1;
  static const _key = LocalCacheKey.onboardingVersion;

  static bool get shouldShow => Pref.onboardingVersion < version;

  /// Run immediately after opening storage, before startup services populate
  /// the cache. Only inspect presence of local data, never account contents.
  static Future<void> prepare() async {
    final cache = GStorage.localCache;
    final marker = cache.get(_key);
    if (marker is int && marker >= 0) return;

    // GStorage.init seeds this migration key even on an empty installation.
    // An older guest installation can have preferences but no sign-in.
    final existing =
        cache.keys.any((key) => key != _key) ||
        GStorage.setting.keys.any(
          (key) => key != SettingBoxKey.skipSourceSettingsVersion,
        ) ||
        GStorage.video.isNotEmpty ||
        Accounts.account.isNotEmpty ||
        GStorage.userInfo.isNotEmpty ||
        GStorage.historyWord.isNotEmpty ||
        GStorage.watchProgress.isNotEmpty ||
        (GStorage.reply?.isNotEmpty ?? false);

    // Zero explicitly tracks an unfinished first run. Theme and language
    // changes made during setup must not turn a restart into a legacy upgrade.
    await cache.put(_key, existing ? version : 0);
    // Apply first-run defaults once. Existing installations, imported choices
    // and a user replaying or resuming setup must keep their explicit values.
    if (!existing) {
      await GStorage.setting.put(SettingBoxKey.enableSponsorBlock, true);
    }
  }

  /// Both Skip and Finish enter the app. Replaying the guide must not lower
  /// a marker written by a newer installation.
  static Future<void> complete() async {
    if (shouldShow) await GStorage.localCache.put(_key, version);
  }
}
