import 'package:ex_piliplus/pages/setting/desktop/desktop_settings_navigator.dart';
import 'package:ex_piliplus/pages/setting/models/model.dart';
import 'package:ex_piliplus/pages/sponsor_block/view.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:material_ui/material_ui.dart';

SwitchModel biliSmartSkipSetting(BuildContext context) => SwitchModel(
  title: context.l10n.settingsBiliSmartSkip,
  subtitle: context.l10n.settingsBiliSmartSkipDescription,
  leading: const Icon(Icons.auto_fix_high_outlined),
  setKey: SettingBoxKey.enableBiliSmartSkip,
  defaultVal: false,
);

NormalModel biliSmartSkipDetailSetting(BuildContext context) {
  final l10n = context.l10n;
  return NormalModel(
    desktopId: 'biliSmartSkipDetails',
    title: l10n.settingsBiliSmartSkipConfigure,
    leading: const Icon(Icons.tune),
    getTrailing: (_) => const Icon(Icons.chevron_right),
    onTap: (context, _) => openNamedSettingsDetail<void>(
      context,
      route: '/smartSkip',
      title: l10n.settingsBiliSmartSkip,
      builder: (_) => const SmartSkipPage(),
    ),
  );
}
