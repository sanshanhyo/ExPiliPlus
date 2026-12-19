import 'package:ex_piliplus/common/widgets/dialog/uploader_uid_dialog.dart';
import 'package:ex_piliplus/services/followed_uploader_comment_settings.dart';
import 'package:ex_piliplus/pages/setting/models/model.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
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
    final l10n = context.l10n;
    final mid = await showUploaderUidDialog(
      context: context,
      title: l10n.commentPlusOneAddUploader,
      uidLabel: l10n.commentPlusOneUploaderUid,
      hint: l10n.commentPlusOneEnterUploaderUid,
      invalidUid: l10n.commentPlusOneInvalidUid,
    );
    if (mid == null || !mounted) return;
    final targets = FollowedUploaderCommentSettings.targets;
    if (targets.contains(mid)) {
      SmartDialog.showToast(l10n.commentPlusOneUploaderAlreadySelected);
      return;
    }
    await FollowedUploaderCommentSettings.setTargets({...targets, mid});
    if (mounted) setState(() {});
  }

  Future<void> _remove(int mid) async {
    final confirmed = await showDialog<bool>(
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
      appBar: AppBar(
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
          SwitchModel(
            title: context.l10n.settingsReplyFollowedUploaderDebug,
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
