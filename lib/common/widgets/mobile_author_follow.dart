import 'package:ex_piliplus/http/user.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/request_utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

class MobileAuthorFollow extends StatefulWidget {
  const MobileAuthorFollow({super.key, required this.uid});
  final int uid;
  @override
  State<MobileAuthorFollow> createState() => _MobileAuthorFollowState();
}

class _MobileAuthorFollowState extends State<MobileAuthorFollow> {
  bool _busy = false;
  int? _relation;

  @override
  void initState() {
    super.initState();
    if (Accounts.main.isLogin) _update(readOnly: true);
  }

  Future<void> _update({bool readOnly = false}) async {
    final account = Accounts.main;
    if (!account.isLogin) {
      SmartDialog.showToast(context.l10n.accountPleaseSignIn);
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await UserHttp.userRelation(widget.uid);
      if (!mounted || Accounts.main.mid != account.mid) return;
      final value = result.dataOrNull;
      if (value == null) {
        if (!readOnly) result.toast();
        return;
      }
      final next = value.attribute ?? 0;
      final wasFollowing = (_relation ?? 0) > 0;
      setState(() => _relation = next);
      if (readOnly || next == 128 || wasFollowing != (next > 0)) return;
      await RequestUtils.actionRelationMod(
        context: context,
        mid: widget.uid,
        isFollow: next > 0,
        followStatus: value,
        afterMod: (attribute) {
          if (!mounted || Accounts.main.mid != account.mid) return;
          setState(() => _relation = attribute == -10 ? 2 : attribute);
        },
      );
    } on Exception {
      if (!readOnly && mounted) {
        SmartDialog.showToast(context.l10n.networkConnectionError);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_relation == 128) return const SizedBox.shrink();
    final following = (_relation ?? 0) > 0;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 93),
      child: FilledButton.tonal(
        onPressed: _busy ? null : _update,
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          minimumSize: const Size(58, 34),
          backgroundColor: ColorScheme.of(context).primary
              .withValues(alpha: following ? .09 : .21),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            following
                ? context.l10n.followActionFollowing
                : context.l10n.followActionFollow,
          ),
        ),
      ),
    );
  }
}
