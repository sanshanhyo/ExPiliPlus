import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/grpc/reply.dart';
import 'package:ex_piliplus/pages/setting/models/model.dart';
import 'package:ex_piliplus/pages/setting/pages/comment_followed_uploader_list.dart';
import 'package:ex_piliplus/services/followed_uploader_comment_settings.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:material_ui/material_ui.dart';

List<SettingsModel> commentAuthorFilterSettings(BuildContext context) => [
  NormalModel(
    title: context.l10n.settingsReplyUsernameFilterList,
    getSubtitle: () {
      final words = Pref.replyUsernameFilterList;
      return words.isEmpty ? context.l10n.settingsTapToAdd : words;
    },
    leading: const Icon(Icons.filter_alt_outlined),
    onTap: _showUsernameFilterDialog,
  ),
  NormalModel(
    title: context.l10n.settingsReplyUidLengthLimit,
    getSubtitle: () {
      final limit = Pref.replyUidLengthLimit;
      return limit > 0
          ? context.l10n.settingsReplyUidLengthLimitEnabled(limit)
          : context.l10n.commonDisabled;
    },
    leading: const Icon(Icons.pin_outlined),
    onTap: _showUidLengthLimitDialog,
  ),
  NormalModel(
    title: context.l10n.settingsReplyFollowedUploaderFilter,
    getSubtitle: () {
      final count = FollowedUploaderCommentSettings.targets.length;
      return count == 0
          ? context.l10n.commonDisabled
          : context.l10n.commentPlusOneUploaderCount(count);
    },
    leading: const Icon(Icons.person_off_outlined),
    onTap: (context, setState) async {
      final platform = Theme.of(context).platform;
      await Navigator.of(context).push<void>(
        platform == TargetPlatform.iOS || platform == TargetPlatform.macOS
            ? _CommentFollowedUploaderRoute()
            : PageRouteBuilder<void>(
                transitionDuration: Duration.zero,
                reverseTransitionDuration: Duration.zero,
                pageBuilder: (_, _, _) =>
                    const CommentFollowedUploaderListPage(),
              ),
      );
      if (context.mounted) setState();
    },
  ),
];

Future<void> _showUsernameFilterDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  var editValue = Pref.replyUsernameFilterList;
  final value = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      constraints: Style.dialogFixedConstraints,
      title: Text(context.l10n.settingsReplyUsernameFilterList),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.settingsReplyUsernameFilterHelp),
          TextFormField(
            autofocus: true,
            initialValue: editValue,
            textInputAction: TextInputAction.newline,
            minLines: 1,
            maxLines: 4,
            onChanged: (value) => editValue = value,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.commonCancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(editValue),
          child: Text(context.l10n.commonConfirm),
        ),
      ],
    ),
  );
  if (value == null) return;
  await GStorage.setting.put(SettingBoxKey.replyUsernameFilterList, value);
  ReplyGrpc.replyUsernameFilterList = value;
  if (context.mounted) setState();
}

Future<void> _showUidLengthLimitDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final formKey = GlobalKey<FormState>();
  var editValue = Pref.replyUidLengthLimit.toString();
  final value = await showDialog<int>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.l10n.settingsReplyUidLengthLimit),
      content: Form(
        key: formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.settingsReplyUidLengthLimitHelp),
            TextFormField(
              autofocus: true,
              initialValue: editValue,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (value) => editValue = value,
              validator: (value) {
                final limit = int.tryParse(value ?? '');
                return limit == null || limit < 0
                    ? context.l10n.settingsReplyUidLengthLimitInvalid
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
              Navigator.of(context).pop(int.parse(editValue));
            }
          },
          child: Text(context.l10n.commonConfirm),
        ),
      ],
    ),
  );
  if (value == null) return;
  await GStorage.setting.put(SettingBoxKey.replyUidLengthLimit, value);
  ReplyGrpc.replyUidLengthLimit = value;
  if (context.mounted) setState();
}

class _CommentFollowedUploaderRoute extends CupertinoPageRoute<void> {
  _CommentFollowedUploaderRoute()
    : super(builder: (_) => const CommentFollowedUploaderListPage());

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 300);
}
