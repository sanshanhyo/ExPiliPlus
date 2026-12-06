import 'package:ex_piliplus/pages/setting/models/model.dart';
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
