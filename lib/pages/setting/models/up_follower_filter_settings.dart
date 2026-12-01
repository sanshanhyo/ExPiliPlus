import 'package:ex_piliplus/pages/rcmd/controller.dart';
import 'package:ex_piliplus/pages/setting/models/model.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

SettingsModel upFollowerFilterSetting(BuildContext context) => NormalModel(
  title: context.l10n.settingsMinUpFollowers,
  getSubtitle: () {
    final minimum = Pref.minUpFollowerCountForRecommend;
    return minimum == 0
        ? context.l10n.commonDisabled
        : context.l10n.settingsMinUpFollowersEnabled(minimum);
  },
  leading: const Icon(Icons.people_outline),
  onTap: _showFollowerThreshold,
);

Future<void> _showFollowerThreshold(
  BuildContext context,
  VoidCallback setState,
) async {
  final formKey = GlobalKey<FormState>();
  var input = Pref.minUpFollowerCountForRecommend.toString();
  final minimum = await showDialog<int>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(context.l10n.settingsMinUpFollowers),
      content: Form(
        key: formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.settingsMinUpFollowersHelp),
            TextFormField(
              autofocus: true,
              initialValue: input,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (value) => input = value,
              validator: (value) {
                final parsed = int.tryParse(value ?? '');
                return parsed == null || parsed < 0
                    ? context.l10n.settingsMinUpFollowersInvalid
                    : null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(0),
          child: Text(context.l10n.commonDisabled),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.commonCancel),
        ),
        TextButton(
          onPressed: () {
            if (formKey.currentState!.validate()) {
              Navigator.of(context).pop(int.parse(input));
            }
          },
          child: Text(context.l10n.commonConfirm),
        ),
      ],
    ),
  );
  if (minimum == null || minimum == Pref.minUpFollowerCountForRecommend) return;
  await GStorage.setting.put(
    SettingBoxKey.minUpFollowerCountForRecommend,
    minimum,
  );
  if (context.mounted) setState();
  if (Get.isRegistered<RcmdController>()) {
    await Get.find<RcmdController>().applyFollowerThreshold(
      Pref.minUpFollowerCountForRecommend,
    );
  }
}
