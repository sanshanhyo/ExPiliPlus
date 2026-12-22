import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/custom_icon.dart';
import 'package:ex_piliplus/common/widgets/stateful_builder.dart';
import 'package:ex_piliplus/models/common/account_type.dart';
import 'package:ex_piliplus/pages/blacklist/view.dart';
import 'package:ex_piliplus/pages/setting/desktop/desktop_settings_navigator.dart';
import 'package:ex_piliplus/pages/setting/models/model.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/api_type.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart' hide StatefulBuilder;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

import 'package:get/get.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/login_utils.dart';
import 'package:flutter/services.dart';

List<SettingsModel> privacySettings(BuildContext context) => [
  NormalModel(
    desktopId: 'blockedUsers',
    onTap: (context, setState) {
      if (!Accounts.main.isLogin) {
        SmartDialog.showToast(context.l10n.settingsSignInRequired);
        return;
      }
      openNamedSettingsDetail<void>(
        context,
        route: '/blackListPage',
        title: context.l10n.settingsBlockedUsersManagement,
        builder: (_) => const BlackListPage(),
      );
    },
    title: context.l10n.settingsBlockedUsersManagement,
    subtitle: context.l10n.settingsBlockedUsersDescription,
    leading: const Icon(Icons.block),
  ),
  NormalModel(
    desktopId: 'accountBuvid',
    title: context.l10n.settingsBuvid,
    leading: Icon(CustomIcons.identifier_circle),
    onTap: _showBuvidDialog,
  ),
  NormalModel(
    desktopId: 'accountModes',
    onTap: (context, setState) {
      showGlassDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(context.l10n.settingsAccountModeDetails),
          content: SingleChildScrollView(child: _getAccountDetail(context)),
          actions: [
            TextButton(
              onPressed: Get.back,
              child: Text(context.l10n.commonConfirm),
            ),
          ],
        ),
      );
    },
    leading: const Icon(Icons.flag_outlined),
    title: context.l10n.settingsLearnAccountModes,
    subtitle: context.l10n.settingsAccountModesApiDescription,
  ),
];

Widget _getAccountDetail(BuildContext context) {
  final children = <Widget>[];
  final theme = TextTheme.of(context);
  for (final i in AccountType.values) {
    final url = ApiType.apiTypeSet[i];
    if (url == null) continue;

    children
      ..add(
        Center(
          child: Text(
            i.localizedTitle(context.l10n),
            style: theme.titleMedium,
          ),
        ),
      )
      ..add(Text(url.join('\n')));
  }
  return SelectionArea(
    child: Column(
      mainAxisSize: .min,
      crossAxisAlignment: .start,
      spacing: 8,
      children: children,
    ),
  );
}

void _showBuvidDialog(BuildContext context, VoidCallback setState) {
  final filter = [
    FilteringTextInputFormatter.allow(
      RegExp(r"[a-z\d\-_]+", caseSensitive: false),
    ),
  ];
  final controllers = [
    (
      AnonymousAccount(),
      TextEditingController(text: AnonymousAccount().buvid),
    ),
    ...Accounts.account.values.map(
      (i) => (i, TextEditingController(text: i.buvid)),
    ),
  ];
  showGlassDialog<bool>(
    context: context,
    builder: (context) {
      final theme = Theme.of(context);
      return StatefulBuilder(
        onDispose: () {
          for (var (_, ctr) in controllers) {
            ctr.dispose();
          }
          controllers.clear();
        },
        builder: (context, _) => AlertDialog(
          title: const Text('buvid'),
          content: SingleChildScrollView(
            child: Column(
              spacing: 8,
              mainAxisSize: .min,
              children: controllers
                  .map(
                    (i) => TextField(
                      controller: i.$2,
                      decoration: InputDecoration(
                        isDense: true,
                        labelText: 'mid: ${i.$1.mid}',
                        labelStyle: theme.textTheme.titleMedium,
                        suffixIcon: IconButton(
                          onPressed: () =>
                              i.$2.text = LoginUtils.generateBuvid(),
                          iconSize: 24,
                          tooltip: context.l10n.sponsorBlockRandom,
                          icon: const Icon(Icons.casino_outlined),
                        ),
                      ),
                      inputFormatters: filter,
                    ),
                  )
                  .toList(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: Get.back,
              child: Text(
                context.l10n.commonCancel,
                style: TextStyle(color: theme.colorScheme.outline),
              ),
            ),
            TextButton(
              onPressed: () {
                Get.back();
                for (var (account, ctr) in controllers) {
                  if (ctr.text case final text when text.isNotEmpty) {
                    account.buvid = text;
                  }
                }
              },
              child: Text(context.l10n.commonConfirm),
            ),
          ],
        ),
      );
    },
  );
}
