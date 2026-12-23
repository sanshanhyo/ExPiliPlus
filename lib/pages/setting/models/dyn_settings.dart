import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/common/widgets/custom_icon.dart';
import 'package:ex_piliplus/models/common/dynamic/dynamics_type.dart';
import 'package:ex_piliplus/models/dynamics/result.dart'
    show DynamicsDataModel, ItemModulesModel;
import 'package:ex_piliplus/pages/main/controller.dart';
import 'package:ex_piliplus/pages/setting/models/model.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' hide RefreshIndicator;

List<SettingsModel> dynSettings(BuildContext context) => [
  if (Pref.usesPhoneDrawer && Pref.upPanelPosition == .top)
    SwitchModel(
      title: switch (Localizations.localeOf(context).languageCode) {
        'zh' =>
          Localizations.localeOf(context).scriptCode == 'Hant'
              ? '關注欄大頭像與暱稱'
              : '关注栏大头像与昵称',
        _ => 'Large avatars and names in following bar',
      },
      leading: const Icon(Icons.account_circle_outlined),
      setKey: SettingBoxKey.largeFeedAvatars,
      defaultVal: false,
    ),
  SplitModel(
    normalModel: NormalModel.split(
      title: context.l10n.settingsCheckUnreadFeed,
      subtitle: context.l10n.settingsCheckUnreadFeedDescription,
      leading: Icon(Icons.notifications_none),
    ),
    switchModel: SwitchModel.split(
      defaultVal: true,
      setKey: SettingBoxKey.checkDynamic,
      onChanged: (value) => Get.find<MainController>().checkDynamic = value,
      onTap: _showDynDialog,
    ),
  ),
  SwitchModel(
    title: context.l10n.settingsFeedWarnings,
    leading: const Icon(Icons.warning_amber_rounded),
    setKey: SettingBoxKey.showDynDispute,
    defaultVal: false,
    onChanged: (val) => ItemModulesModel.showDynDispute = val,
  ),
  getBanWordModel(
    context: context,
    title: context.l10n.settingsFeedKeywordFilter,
    key: SettingBoxKey.banWordForDyn,
    onChanged: (value) {
      DynamicsDataModel.banWordForDyn = value;
      DynamicsDataModel.enableFilter = value.pattern.isNotEmpty;
    },
  ),
  SwitchModel(
    title: context.l10n.settingsFeedPostAntifraud,
    subtitle: context.l10n.settingsFeedPostAntifraudDescription,
    leading: Icon(CustomIcons.shield_published),
    setKey: SettingBoxKey.enableCreateDynAntifraud,
    defaultVal: false,
  ),
  SwitchModel(
    title: context.l10n.settingsBlockShoppingPosts,
    leading: const Icon(CustomIcons.shopping_bag_not_interested),
    setKey: SettingBoxKey.antiGoodsDyn,
    defaultVal: false,
    onChanged: (value) => DynamicsDataModel.antiGoodsDyn = value,
  ),
  SwitchModel(
    title: context.l10n.settingsSecondaryPageActionBar,
    leading: Icon(Icons.more_horiz),
    setKey: SettingBoxKey.showDynActionBar,
    defaultVal: true,
  ),
  if (!PlatformUtils.isDesktop &&
      !(Pref.usesPhoneDrawer && Pref.upPanelPosition == .top))
    PopupModel(
      desktopId: 'defaultDynamicType',
      title: context.l10n.settingsFeedDisplay,
      leading: const Icon(Icons.dynamic_feed_rounded),
      value: () => Pref.defaultDynamicType,
      items: DynamicsTabType.values.take(4),
      onSelected: (value, setState) => GStorage.setting
          .put(SettingBoxKey.defaultDynamicType, value.index)
          .whenComplete(setState),
    ),
  SwitchModel(
    title: context.l10n.settingsFeedInteractions,
    subtitle: context.l10n.settingsFeedInteractionsDescription,
    leading: const Icon(Icons.quickreply_outlined),
    setKey: SettingBoxKey.showDynInteraction,
    defaultVal: true,
    onChanged: (val) => ItemModulesModel.showDynInteraction = val,
  ),
];

void _showDynDialog(BuildContext context) {
  String dynamicPeriod = Pref.dynamicPeriod.toString();
  showGlassDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.l10n.settingsCheckInterval),
      content: TextFormField(
        autofocus: true,
        initialValue: dynamicPeriod,
        keyboardType: TextInputType.number,
        onChanged: (value) => dynamicPeriod = value,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: glassInput(context, InputDecoration(suffixText: 'min')),
      ),
      actions: [
        TextButton(
          onPressed: Get.back,
          child: Text(
            context.l10n.commonCancel,
            style: TextStyle(color: ColorScheme.of(context).outline),
          ),
        ),
        TextButton(
          onPressed: () {
            try {
              final val = int.parse(dynamicPeriod);
              Get.back();
              GStorage.setting.put(SettingBoxKey.dynamicPeriod, val);
              Get.find<MainController>().dynamicPeriod = val * 60 * 1000;
            } catch (e) {
              SmartDialog.showToast(e.toString());
            }
          },
          child: Text(context.l10n.commonConfirm),
        ),
      ],
    ),
  );
}
