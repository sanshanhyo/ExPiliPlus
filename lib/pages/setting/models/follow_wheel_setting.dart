import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/enum_with_label.dart';
import 'package:ex_piliplus/pages/setting/models/model.dart';
import 'package:ex_piliplus/pages/setting/models/setting_preference_reset.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

enum FollowWheelMode with EnumWithLabel {
  groups,
  creators;

  @override
  String get label => name;
}

PopupModel<FollowWheelMode> followWheelSetting(AppLocalizations l10n) =>
    PopupModel<FollowWheelMode>(
      desktopId: SettingBoxKey.followWheelAuthors,
      desktopReset: SettingPreferenceReset.preferences(
        keys: const [SettingBoxKey.followWheelAuthors],
        isModified: () => Pref.followWheelAuthors,
      ),
      title: l10n.followWheelTitle,
      leading: const Icon(Icons.rotate_right_rounded),
      value: () => Pref.followWheelAuthors ? .creators : .groups,
      items: FollowWheelMode.values,
      labelBuilder: (mode) =>
          mode == .creators ? l10n.followWheelCreators : l10n.followWheelGroups,
      onSelected: (mode, refresh) => GStorage.setting
          .put(SettingBoxKey.followWheelAuthors, mode == .creators)
          .whenComplete(refresh),
    );
