import 'package:yuri/common/widgets/button/desktop_back_button.dart';
import 'package:get/get.dart';
import 'package:yuri/pages/setting/pages/mobile_tools.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/services/followed_uploader_comment_settings.dart';
import 'package:yuri/pages/setting/models/model.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:material_ui/material_ui.dart';

class CommentFollowedUploaderListPage extends StatefulWidget {
  const CommentFollowedUploaderListPage({super.key});

  @override
  State<CommentFollowedUploaderListPage> createState() =>
      _CommentFollowedUploaderListPageState();
}

class _CommentFollowedUploaderListPageState
    extends State<CommentFollowedUploaderListPage> {
  Future<void> _add() async {
    final form = GlobalKey<FormState>();
    var input = '';
    final mid = await showGlassDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(context.l10n.commentPlusOneAddUploader),
        content: Form(
          key: form,
          child: TextFormField(
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: context.l10n.commentPlusOneUploaderUid,
            ),
            onChanged: (value) => input = value,
            validator: (value) {
              final mid = int.tryParse(value ?? '');
              return mid == null || mid <= 0
                  ? context.l10n.commentPlusOneInvalidUid
                  : null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.l10n.commonCancel),
          ),
          TextButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.of(context).pop(int.parse(input));
              }
            },
            child: Text(context.l10n.commonConfirm),
          ),
        ],
      ),
    );
    if (mid == null || !mounted) return;
    await FollowedUploaderCommentSettings.setTargets({
      ...FollowedUploaderCommentSettings.targets,
      mid,
    });
    if (mounted) setState(() {});
  }

  Future<void> _remove(int mid) async {
    final confirmed = await showGlassDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.commentPlusOneRemoveUploaderConfirm('$mid')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.l10n.commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.l10n.commonConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await FollowedUploaderCommentSettings.setTargets(
      FollowedUploaderCommentSettings.targets.difference({mid}),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final mids = FollowedUploaderCommentSettings.targets.toList()..sort();
    return Scaffold(
      appBar: toolAppBar(
        leading: DesktopBackButton.leading(context),
        title: Text(context.l10n.settingsReplyFollowedUploaderFilter),
        actions: [
          IconButton(
            tooltip: context.l10n.commentPlusOneAddUploader,
            onPressed: _add,
            icon: const Icon(Icons.person_add_alt_1),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.only(
          bottom: MediaQuery.paddingOf(context).bottom + 16,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(context.l10n.settingsReplyFollowedUploaderFilterHelp),
          ),
          SwitchModel(
            title: context.l10n.settingsReplyFollowedUploaderDebug,
            subtitle: context.l10n.settingsReplyFollowedUploaderDebugHelp,
            setKey: SettingBoxKey.replyFollowedUploaderDebug,
            leading: const Icon(Icons.bug_report_outlined),
          ).widget,
          if (mids.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                context.l10n.commentPlusOneUploaderListEmpty,
                textAlign: TextAlign.center,
              ),
            ),
          if (PlatformUtils.isMobile && mids.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: ToolGroup(
                children: [
                  for (final mid in mids)
                    uploaderRow(
                      context,
                      mid,
                      open: () => Get.toNamed('/member?mid=$mid'),
                      remove: () => _remove(mid),
                    ),
                ],
              ),
            )
          else
            for (final mid in mids)
              ListTile(
                title: Text('$mid'),
                subtitle: Text(context.l10n.commentPlusOneUploaderUid),
                trailing: TextButton(
                  onPressed: () => _remove(mid),
                  child: Text(context.l10n.commonRemove),
                ),
              ),
        ],
      ),
    );
  }
}
