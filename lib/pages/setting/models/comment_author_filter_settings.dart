import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/common/style.dart';
import 'package:yuri/grpc/reply.dart';
import 'package:yuri/pages/setting/desktop/desktop_settings_navigator.dart';
import 'package:yuri/pages/setting/models/model.dart';
import 'package:yuri/pages/setting/pages/comment_followed_uploader_list.dart';
import 'package:yuri/services/followed_uploader_comment_settings.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:material_ui/material_ui.dart';

List<SettingsModel> commentAuthorFilterSettings(BuildContext context) => [
  NormalModel(
    desktopId: 'replyMinLevel',
    title: context.l10n.settingsReplyMinLevel,
    getSubtitle: () {
      final level = Pref.replyMinLevel;
      return level > 0
          ? context.l10n.settingsReplyMinLevelEnabled(level)
          : context.l10n.commonDisabled;
    },
    leading: const Icon(Icons.filter_alt_outlined),
    onTap: _showMinLevelDialog,
  ),
  NormalModel(
    desktopId: 'replyUsernameFilterList',
    title: context.l10n.settingsReplyUsernameFilterList,
    getSubtitle: () {
      final words = Pref.replyUsernameFilterList;
      return words.isEmpty ? context.l10n.settingsTapToAdd : words;
    },
    leading: const Icon(Icons.filter_alt_outlined),
    onTap: _showUsernameFilterDialog,
  ),
  NormalModel(
    desktopId: 'replyUidLengthLimit',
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
    desktopId: 'replyFollowedUploaderFilter',
    title: context.l10n.settingsReplyFollowedUploaderFilter,
    getSubtitle: () {
      final count = FollowedUploaderCommentSettings.targets.length;
      return count == 0
          ? context.l10n.commonDisabled
          : context.l10n.commentPlusOneUploaderCount(count);
    },
    leading: const Icon(Icons.person_off_outlined),
    onTap: (context, setState) async {
      final settings = DesktopSettingsNavigator.maybeOf(context);
      final platform = Theme.of(context).platform;
      if (settings != null) {
        await settings.push<void>(
          context.l10n.settingsReplyFollowedUploaderFilter,
          (_) => const CommentFollowedUploaderListPage(),
          hasOwnTitle: true,
        );
      } else {
        await Navigator.of(context).push<void>(
          PlatformUtils.isMobile
              ? MobilePageRoute<void>(page: () => const CommentFollowedUploaderListPage())
              : platform == TargetPlatform.iOS || platform == TargetPlatform.macOS
              ? _CommentFollowedUploaderRoute()
              : PageRouteBuilder<void>(
                  transitionDuration: Duration.zero,
                  reverseTransitionDuration: Duration.zero,
                  pageBuilder: (_, _, _) =>
                      const CommentFollowedUploaderListPage(),
                ),
        );
      }
      if (context.mounted) setState();
    },
  ),
];

Future<void> _showMinLevelDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final selectedLevel = Pref.replyMinLevel;
  final value = await showGlassDialog<int>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.l10n.settingsReplyMinLevel),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              selectedLevel > 0
                  ? context.l10n.settingsReplyMinLevelEnabled(selectedLevel)
                  : context.l10n.commonDisabled,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var level = 0; level <= 6; level++)
                  Tooltip(
                    message: level == 0
                        ? context.l10n.commonDisabled
                        : context.l10n.settingsReplyMinLevelEnabled(level),
                    child: ChoiceChip(
                      label: Text(
                        level == 0 ? context.l10n.commonDisabled : 'LV$level',
                      ),
                      selected: level == selectedLevel,
                      onSelected: (_) => Navigator.of(context).pop(level),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.commonCancel),
        ),
      ],
    ),
  );
  if (value == null) return;
  await GStorage.setting.put(SettingBoxKey.replyMinLevel, value);
  ReplyGrpc.replyMinLevel = value;
  if (context.mounted) setState();
}

Future<void> _showUsernameFilterDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  var editValue = Pref.replyUsernameFilterList;
  final value = await showGlassDialog<String>(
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
  final value = await showGlassDialog<int>(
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
