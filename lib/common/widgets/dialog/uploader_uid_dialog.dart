import 'package:ex_piliplus/pages/follow/child/child_view.dart';
import 'package:ex_piliplus/pages/follow_search/view.dart';
import 'package:ex_piliplus/pages/share/view.dart' show UserModel;
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Requests an uploader UID without reading or changing any uploader list.
Future<int?> showUploaderUidDialog({
  required BuildContext context,
  required String title,
  required String uidLabel,
  required String hint,
  required String invalidUid,
}) {
  final l10n = context.l10n;
  return showDialog<int>(
    context: context,
    builder: (_) => _UploaderUidDialog(
      title: title,
      uidLabel: uidLabel,
      hint: hint,
      invalidUid: invalidUid,
      cancelLabel: l10n.commonCancel,
      confirmLabel: l10n.commonConfirm,
      selectFollowingLabel: l10n.commentPlusOneSelectFollowingUploader,
      selectFollowing: () => _requestFollowingMid(context),
    ),
  );
}

Future<int?> _requestFollowingMid(BuildContext context) async {
  if (!context.mounted) return null;
  final account = Accounts.main;
  if (!account.isLogin) {
    SmartDialog.showToast(context.l10n.settingsSignInRequired);
    return null;
  }
  FocusScope.of(context).unfocus();
  final mid = await Navigator.of(context).push<int>(
    GetPageRoute(
      page: () => _SelectFollowingUploaderPage(mid: account.mid),
    ),
  );
  if (!Accounts.main.isLogin || Accounts.main.mid != account.mid) return null;
  return mid;
}

class _SelectFollowingUploaderPage extends StatelessWidget {
  const _SelectFollowingUploaderPage({required this.mid});

  final int mid;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.commentPlusOneSelectFollowingUploader),
        actions: [
          IconButton(
            tooltip: l10n.commonSearch,
            icon: const Icon(Icons.search),
            onPressed: () async {
              final user = await Navigator.of(context).push<UserModel>(
                GetPageRoute(
                  page: () => FollowSearchPage(mid: mid, isFromSelect: true),
                ),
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

class _UploaderUidDialog extends StatefulWidget {
  const _UploaderUidDialog({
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
  State<_UploaderUidDialog> createState() => _UploaderUidDialogState();
}

class _UploaderUidDialogState extends State<_UploaderUidDialog> {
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
    title: Text(widget.title),
    scrollable: true,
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
