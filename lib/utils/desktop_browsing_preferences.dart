import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter/foundation.dart';

/// Settings for shared desktop feed behavior. The same values are read by
/// settings, the feeds and the inline follow-rail control.
abstract final class DesktopBrowsingPreferences {
  static final revision = ValueNotifier<int>(0);

  static bool _enabled(String key) =>
      GStorage.setting.get(key, defaultValue: true) == true;

  static bool get hoverPreview =>
      _enabled(SettingBoxKey.desktopHoverVideoPreview);
  static bool get coverProgress =>
      _enabled(SettingBoxKey.desktopCoverWatchProgress);
  static bool get dynamicsReading =>
      _enabled(SettingBoxKey.desktopDynamicsReadingMemory);
  static bool get dynamicsUpdates =>
      _enabled(SettingBoxKey.desktopDynamicsUpdateNotice);
  static bool get followRail =>
      _enabled(SettingBoxKey.showDesktopDynamicsFollowRail);
  static bool get followRailCollapsed =>
      GStorage.setting.get(SettingBoxKey.desktopDynamicsRailCollapsed) == true;

  static void onChanged(bool _) => revision.value++;
}
