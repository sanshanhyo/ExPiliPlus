import 'package:yuri/common/widgets/button/desktop_back_button.dart';
import 'package:yuri/pages/setting/desktop/desktop_settings_navigator.dart';
import 'package:yuri/pages/setting/pages/mobile_tools.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/common/widgets/dialog/dialog.dart';
import 'package:yuri/pages/follow/child/child_view.dart';
import 'package:yuri/pages/follow_search/view.dart';
import 'package:yuri/pages/share/view.dart' show UserModel;
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class CommentPlusOneUploaderListPage extends StatefulWidget {
  const CommentPlusOneUploaderListPage({super.key});

  @override
  State<CommentPlusOneUploaderListPage> createState() =>
      _CommentPlusOneUploaderListPageState();
}

class _CommentPlusOneUploaderListPageState
    extends State<CommentPlusOneUploaderListPage> {
  late List<int> _mids;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _mids = Pref.commentPlusOneUpMids.toList()..sort();
  }

  Future<int?> _requestMid() {
    final l10n = context.l10n;
    return showGlassDialog<int>(
      context: context,
      builder: (_) => _AddCommentPlusOneUploaderDialog(
        title: l10n.commentPlusOneAddUploader,
        uidLabel: l10n.commentPlusOneUploaderUid,
        hint: l10n.commentPlusOneEnterUploaderUid,
        invalidUid: l10n.commentPlusOneInvalidUid,
        cancelLabel: l10n.commonCancel,
        confirmLabel: l10n.commonConfirm,
        selectFollowingLabel: l10n.commentPlusOneSelectFollowingUploader,
        selectFollowing: _requestFollowingMid,
      ),
    );
  }

  Future<int?> _requestFollowingMid() async {
    if (!mounted) return null;
    final account = Accounts.main;
    if (!account.isLogin) {
      SmartDialog.showToast(context.l10n.settingsSignInRequired);
      return null;
    }
    FocusScope.of(context).unfocus();
    final mid = await openLocalSettingsDetail<int>(
      context,
      context.l10n.commentPlusOneSelectFollowingUploader,
      () => _SelectFollowingUploaderPage(mid: account.mid),
    );
    if (!Accounts.main.isLogin || Accounts.main.mid != account.mid) return null;
    return mid;
  }

  Future<void> _add() async {
    final mid = await _requestMid();
    if (mid == null || !mounted) return;
    final l10n = context.l10n;
    final mids = Pref.commentPlusOneUpMids;
    if (mids.contains(mid)) {
      SmartDialog.showToast(l10n.commentPlusOneUploaderAlreadySelected);
      return;
    }
    final updated = {...mids, mid};
    await Pref.setCommentPlusOneUpMids(updated);
    if (mounted) setState(_reload);
  }

  Future<void> _remove(int mid) async {
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context: context,
      title: Text(l10n.commentPlusOneRemoveUploaderConfirm(mid.toString())),
    );
    if (!confirmed) return;
    final updated = {..._mids}..remove(mid);
    await Pref.setCommentPlusOneUpMids(updated);
    if (mounted) setState(_reload);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: toolAppBar(
        leading: DesktopBackButton.leading(context),
        title: Text(l10n.commentPlusOneUploaderListTitle),
        actions: [
          IconButton(
            onPressed: _add,
            tooltip: l10n.commentPlusOneAddUploader,
            icon: const Icon(Icons.person_add_alt_1),
          ),
        ],
      ),
      body: _mids.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  l10n.commentPlusOneUploaderListEmpty,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: theme.colorScheme.outline),
                ),
              ),
            )
          : ListView.separated(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewPaddingOf(context).bottom + 32,
              ),
              itemCount: _mids.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final mid = _mids[index];
                if (PlatformUtils.isMobile) {
                  return uploaderRow(
                    context,
                    mid,
                    open: () => Get.toNamed('/member?mid=$mid'),
                    remove: () => _remove(mid),
                  );
                }
                return ListTile(
                  onTap: () => Get.toNamed('/member?mid=$mid'),
                  leading: const CircleAvatar(
                    child: Icon(Icons.person_outline),
                  ),
                  title: Text(mid.toString()),
                  subtitle: Text(l10n.commentPlusOneUploaderUid),
                  trailing: TextButton(
                    onPressed: () => _remove(mid),
                    child: Text(l10n.commonRemove),
                  ),
                );
              },
            ),
    );
  }
}

class _SelectFollowingUploaderPage extends StatelessWidget {
  const _SelectFollowingUploaderPage({required this.mid});

  final int mid;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: toolAppBar(
        leading: DesktopBackButton.leading(context),
        title: Text(l10n.commentPlusOneSelectFollowingUploader),
        actions: [
          IconButton(
            tooltip: l10n.commonSearch,
            icon: const Icon(Icons.search),
            onPressed: () async {
              final user = await openLocalSettingsDetail<UserModel>(
                context,
                l10n.commonSearch,
                () => FollowSearchPage(mid: mid, isFromSelect: true),
              );
              if (user != null && context.mounted) {
                Navigator.of(context).pop(user.mid);
              }
            },
          ),
        ],
      ),
      body: FollowChildPage(
        mid: mid,
        onSelect: (user) => Navigator.of(context).pop(user.mid),
      ),
    );
  }
}

class _AddCommentPlusOneUploaderDialog extends StatefulWidget {
  const _AddCommentPlusOneUploaderDialog({
    required this.title,
    required this.uidLabel,
    required this.hint,
    required this.invalidUid,
    required this.cancelLabel,
    required this.confirmLabel,
    required this.selectFollowingLabel,
    required this.selectFollowing,
  });

  final String title;
  final String uidLabel;
  final String hint;
  final String invalidUid;
  final String cancelLabel;
  final String confirmLabel;
  final String selectFollowingLabel;
  final Future<int?> Function() selectFollowing;

  @override
  State<_AddCommentPlusOneUploaderDialog> createState() =>
      _AddCommentPlusOneUploaderDialogState();
}

class _AddCommentPlusOneUploaderDialogState
    extends State<_AddCommentPlusOneUploaderDialog> {
  late final TextEditingController _controller;
  bool _invalid = false;
  bool _selecting = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _selectFollowing() async {
    setState(() => _selecting = true);
    final mid = await widget.selectFollowing();
    if (!mounted) return;
    if (mid != null) {
      Navigator.of(context).pop(mid);
    } else {
      setState(() => _selecting = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: widget.uidLabel,
            hintText: widget.hint,
            errorText: _invalid ? widget.invalidUid : null,
          ),
          onChanged: (_) {
            if (_invalid) setState(() => _invalid = false);
          },
        ),
        const SizedBox(height: 12),
        TextButton.icon(
          onPressed: _selecting ? null : _selectFollowing,
          icon: const Icon(Icons.people_outline),
          label: Text(widget.selectFollowingLabel),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(widget.cancelLabel),
      ),
      FilledButton(
        onPressed: () {
          final mid = int.tryParse(_controller.text);
          if (mid == null || mid <= 0) {
            setState(() => _invalid = true);
            return;
          }
          Navigator.of(context).pop(mid);
        },
        child: Text(widget.confirmLabel),
      ),
    ],
  );
}
