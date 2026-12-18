import 'package:ex_piliplus/models/common/app_font_family.dart';
import 'package:ex_piliplus/models/common/app_language.dart';
import 'package:ex_piliplus/models/common/bar_hide_type.dart';
import 'package:ex_piliplus/models/common/dynamic/up_panel_position.dart';
import 'package:ex_piliplus/models/common/home_tab_type.dart';
import 'package:ex_piliplus/models/common/nav_bar_config.dart';
import 'package:ex_piliplus/models/common/theme/theme_color_type.dart';
import 'package:ex_piliplus/models/common/theme/theme_type.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flex_seed_scheme/flex_seed_scheme.dart';
import 'package:get/get_navigation/src/routes/transitions_type.dart';
import 'package:hive_ce/hive.dart';

/// A versioned, selective snapshot of settings involved in rendering startup.
/// Account data, media files, history and unrelated preferences never enter it.
abstract final class StartupConfiguration {
  static const version = 1;

  static const _booleanKeys = {
    SettingBoxKey.dynamicColor,
    SettingBoxKey.isPureBlackTheme,
    SettingBoxKey.horizontalScreen,
    SettingBoxKey.useSideBar,
    SettingBoxKey.optTabletNav,
    SettingBoxKey.hideSideBarLabel,
    SettingBoxKey.enableMYBar,
    SettingBoxKey.floatingNavBar,
    SettingBoxKey.hideTopBar,
    SettingBoxKey.hideBottomBar,
    SettingBoxKey.mainTabBarView,
    SettingBoxKey.dynamicsWaterfallFlow,
  };

  static final _enumLengths = {
    SettingBoxKey.defaultHomePage: NavigationBarType.values.length,
    SettingBoxKey.themeMode: ThemeType.values.length,
    SettingBoxKey.schemeVariant: FlexSchemeVariant.values.length,
    SettingBoxKey.customColor: colorThemeTypes.length,
    SettingBoxKey.pageTransition: Transition.values.length,
    SettingBoxKey.barHideType: BarHideType.values.length,
    SettingBoxKey.upPanelPosition: UpPanelPosition.values.length,
  };

  static final Set<String> keys = Set.unmodifiable({
    ..._booleanKeys,
    ..._enumLengths.keys,
    SettingBoxKey.navBarSort,
    SettingBoxKey.tabBarSort,
    SettingBoxKey.uiScale,
    SettingBoxKey.defaultTextScale,
    SettingBoxKey.smallCardWidth,
    SettingBoxKey.recommendCardWidth,
    SettingBoxKey.customThemeColor,
    SettingBoxKey.appFontFamily,
    SettingBoxKey.appFontWeight,
    SettingBoxKey.appFont,
    SettingBoxKey.appFontWeightV2,
    SettingBoxKey.appLanguage,
  });

  // Conservative values for a recovery without a usable successful snapshot.
  // The rest of the allowlist is removed so ordinary built-in defaults apply.
  static const _safeDefaults = <String, Object?>{
    SettingBoxKey.uiScale: 1.0,
    SettingBoxKey.defaultTextScale: 1.0,
    SettingBoxKey.dynamicColor: false,
    SettingBoxKey.horizontalScreen: false,
    SettingBoxKey.useSideBar: false,
    SettingBoxKey.floatingNavBar: false,
    SettingBoxKey.enableMYBar: true,
  };

  static Map<String, Object?> capture(Box<dynamic> settings) {
    final values = <String, Object?>{};
    for (final key in keys) {
      if (!settings.containsKey(key)) continue;
      final value = settings.get(key);
      if (isValidValue(key, value)) values[key] = _copyValue(value);
    }
    return {'version': version, 'values': values};
  }

  /// Reject unknown schema versions and invalid values before touching Hive.
  /// Returns a detached copy so a caller cannot mutate a pending restoration.
  static Map<String, Object?>? _snapshotValues(Map<String, Object?>? snapshot) {
    if (snapshot?['version'] != version || snapshot?['values'] is! Map) {
      return null;
    }
    final values = snapshot!['values'] as Map;
    if (values.entries.any(
      (entry) =>
          entry.key is! String ||
          !keys.contains(entry.key) ||
          !isValidValue(entry.key as String, entry.value),
    )) {
      return null;
    }
    return {
      for (final entry in values.entries)
        entry.key as String: _copyValue(entry.value),
    };
  }

  /// Replaying this after an interrupted write converges to the same target.
  /// The startup journal must retain restoration intent until this completes.
  static Future<void> restore(
    Box<dynamic> settings,
    Map<String, Object?>? snapshot,
  ) async {
    final values = _snapshotValues(snapshot) ?? _safeDefaults;
    await settings.deleteAll(keys.where((key) => !values.containsKey(key)));
    await settings.putAll(values);
    await settings.flush();
  }

  static Object? _copyValue(Object? value) =>
      value is List ? List<Object?>.from(value) : value;

  static bool isValidValue(String key, Object? value) {
    if (_booleanKeys.contains(key)) return value is bool;
    final length = _enumLengths[key];
    if (length != null) return value is int && value >= 0 && value < length;
    switch (key) {
      case SettingBoxKey.navBarSort:
      case SettingBoxKey.tabBarSort:
        final length = key == SettingBoxKey.navBarSort
            ? NavigationBarType.values.length
            : HomeTabType.values.length;
        return value is List &&
            value.isNotEmpty &&
            value.every((item) => item is int && item >= 0 && item < length) &&
            value.toSet().length == value.length;
      case SettingBoxKey.uiScale:
      case SettingBoxKey.defaultTextScale:
        return value is double && value.isFinite && value >= 0.5 && value <= 2;
      case SettingBoxKey.smallCardWidth:
      case SettingBoxKey.recommendCardWidth:
        return value is double &&
            value.isFinite &&
            value >= 100 &&
            value <= 2000;
      case SettingBoxKey.customThemeColor:
        return value is int && value >= 0 && value <= 0xffffffff;
      case SettingBoxKey.appFontFamily:
        return value is String &&
            AppFontFamily.values.any((e) => e.name == value);
      case SettingBoxKey.appFont:
        return value == null || value is String;
      case SettingBoxKey.appFontWeight:
      case SettingBoxKey.appFontWeightV2:
        return value is int && value >= -1 && value < 9;
      case SettingBoxKey.appLanguage:
        return AppLanguage.values.any((e) => e.storageValue == value);
      default:
        return false;
    }
  }
}
