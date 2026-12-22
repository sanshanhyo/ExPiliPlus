import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/models/common/enum_with_label.dart';
import 'package:ex_piliplus/pages/setting/models/model.dart';
import 'package:ex_piliplus/pages/setting/models/setting_preference_reset.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:material_ui/material_ui.dart';

PopupModel<T> _choice<T extends EnumWithLabel>(
  bool zh,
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
  labelBuilder: (value) => zh
      ? value.label
      : switch (value.label) {
          '标准 · 1×' => 'Normal · 1×',
          '低' => 'Low',
          '标准' => 'Standard',
          '高' => 'High',
          _ => value.label,
        },
  value: () => visualChoice(choices, GStorage.setting.get(key), fallback),
  onSelected: (value, refresh) =>
      GStorage.setting.put(key, value.index).whenComplete(refresh),
);

List<SettingsModel> visualEffectSettings(BuildContext context) {
  final zh = Localizations.localeOf(context).languageCode == 'zh';
  return [
    SwitchModel(
      title: zh ? '毛玻璃效果' : 'Glass effects',
      subtitle: zh
          ? '为导航栏、侧栏和浮层添加背景模糊'
          : 'Blur the background behind navigation, sidebars and overlays',
      leading: const Icon(Icons.blur_on),
      setKey: SettingBoxKey.mobileGlass,
      defaultVal: true,
    ),
    _choice(
      zh,
      SettingBoxKey.mobileTransparency,
      zh ? '玻璃透明度' : 'Glass transparency',
      Icons.opacity,
      GlassTransparency.values,
      GlassTransparency.standard,
    ),
    SwitchModel(
      title: zh ? '低开销模式' : 'Low power effects',
      subtitle: zh ? '暂停背景模糊和骨架屏流光，保留透明度偏好' : 'Disable blur and placeholder shimmer without changing your preferences',
      leading: const Icon(Icons.battery_saver_outlined),
      setKey: SettingBoxKey.mobileLowCost,
    ),
    SwitchModel(
      title: zh ? '减少动态效果' : 'Reduce motion',
      subtitle: zh ? '简化过渡和加载动画，同时遵循系统设置' : 'Simplify transitions and loading animations, respecting system settings',
      leading: const Icon(Icons.motion_photos_off_outlined),
      setKey: SettingBoxKey.mobileReduceMotion,
    ),
    _choice(
      zh,
      SettingBoxKey.mobileMotionSpeed,
      zh ? '动画速度' : 'Animation speed',
      Icons.speed,
      VisualSpeed.values,
      VisualSpeed.normal,
    ),
  ];
}
