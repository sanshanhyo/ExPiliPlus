import 'package:yuri/common/widgets/visual_effects.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/models/common/enum_with_label.dart';
import 'package:yuri/pages/setting/models/model.dart';
import 'package:yuri/pages/setting/models/setting_preference_reset.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:material_ui/material_ui.dart';

PopupModel<T> _choice<T extends EnumWithLabel>(
  AppLocalizations l10n,
  String key,
  String title,
  IconData icon,
  List<T> choices,
  T fallback,
) => PopupModel<T>(
  desktopId: key,
  desktopReset: SettingPreferenceReset.preferences(keys: [key]),
  title: title,
  leading: Icon(icon),
  items: choices,
  labelBuilder: (value) => switch (value) {
    VisualSpeed.normal => l10n.settingsNormalSpeed,
    GlassTransparency.low => l10n.settingsTransparencyLow,
    GlassTransparency.standard => l10n.commonStandard,
    GlassTransparency.high => l10n.settingsTransparencyHigh,
    _ => value.label,
  },
  value: () => visualChoice(choices, GStorage.setting.get(key), fallback),
  onSelected: (value, refresh) =>
      GStorage.setting.put(key, value.index).whenComplete(refresh),
);

List<SettingsModel> visualEffectSettings(BuildContext context) {
  final l10n = context.l10n;
  return [
    SwitchModel(
      title: l10n.settingsGlassEffects,
      subtitle: l10n.settingsGlassEffectsSubtitle,
      leading: const Icon(Icons.blur_on),
      setKey: SettingBoxKey.mobileGlass,
      defaultVal: true,
    ),
    _choice(
      l10n,
      SettingBoxKey.mobileTransparency,
      l10n.settingsGlassTransparency,
      Icons.opacity,
      GlassTransparency.values,
      GlassTransparency.standard,
    ),
    SwitchModel(
      title: l10n.settingsLowPowerEffects,
      subtitle: l10n.settingsLowPowerEffectsSubtitle,
      leading: const Icon(Icons.battery_saver_outlined),
      setKey: SettingBoxKey.mobileLowCost,
    ),
    SwitchModel(
      title: l10n.settingsReduceMotion,
      subtitle: l10n.settingsReduceMotionSubtitle,
      leading: const Icon(Icons.motion_photos_off_outlined),
      setKey: SettingBoxKey.mobileReduceMotion,
    ),
    _choice(
      l10n,
      SettingBoxKey.mobileMotionSpeed,
      l10n.settingsAnimationSpeed,
      Icons.speed,
      VisualSpeed.values,
      VisualSpeed.normal,
    ),
  ];
}
