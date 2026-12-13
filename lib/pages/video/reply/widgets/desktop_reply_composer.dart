import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/video.dart';
import 'package:ex_piliplus/pages/common/reply/reply_controller.dart';
import 'package:ex_piliplus/pages/login/controller.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

class DesktopReplyComposer extends StatefulWidget {
  const DesktopReplyComposer({
    super.key,
    required this.onSend,
    required this.onOpenEditor,
    this.focusNode,
    this.hint,
    this.replyTo,
    this.onCancelReply,
    this.enabled = true,
  });

  final Future<bool> Function(String message) onSend;
  final VoidCallback onOpenEditor;
  final FocusNode? focusNode;
  final String? hint;
  final String? replyTo;
  final VoidCallback? onCancelReply;
  final bool enabled;

  @override
  State<DesktopReplyComposer> createState() => _DesktopReplyComposerState();
}

class _DesktopReplyComposerState extends State<DesktopReplyComposer> {
  final _draft = TextEditingController();
  late final _profileChanges = GStorage.userInfo.watch(key: 'userInfoCache');
  bool _sending = false;
  bool _switchingAccount = false;

  Future<void> _switchAccount() async {
    if (_sending || _switchingAccount) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _switchingAccount = true);
    try {
      await LoginPageController.switchAccountDialog(context);
    } finally {
      if (mounted) setState(() => _switchingAccount = false);
    }
  }

  Future<void> _send() async {
    if (!widget.enabled ||
        _sending ||
        _switchingAccount ||
        _draft.text.trim().isEmpty) {
      return;
    }
    final text = _draft.text;
    setState(() => _sending = true);
    try {
      if (await widget.onSend(text.trim()) && mounted && _draft.text == text) {
        _draft.clear();
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = context.l10n;
    final hint = widget.replyTo ?? widget.hint ?? l10n.replyInputHint;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
        child: Row(
          spacing: 6,
          children: [
            StreamBuilder(
              stream: _profileChanges,
              builder: (context, _) {
                final account = Accounts.main;
                final profile = Pref.userInfoCache;
                final avatar = account.isLogin && profile?.mid == account.mid
                    ? profile?.face
                    : null;
                return IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.all(2),
                  tooltip: l10n.settingsSwitchAccount,
                  onPressed: _sending || _switchingAccount
                      ? null
                      : _switchAccount,
                  icon: avatar?.isNotEmpty == true
                      ? NetworkImgLayer(
                          src: avatar,
                          width: 26,
                          height: 26,
                          type: .avatar,
                        )
                      : const Icon(Icons.account_circle_outlined, size: 26),
                );
              },
            ),
            Expanded(
              child: TextField(
                controller: _draft,
                focusNode: widget.focusNode,
                enabled: widget.enabled,
                readOnly: _sending || _switchingAccount,
                textInputAction: TextInputAction.send,
                maxLength: 1000,
                maxLines: 1,
                onSubmitted: (_) => _send(),
                style: theme.textTheme.bodyMedium,
                textAlignVertical: TextAlignVertical.center,
                decoration: InputDecoration(
                  isDense: true,
                  filled: false,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  hintText: hint,
                  hintMaxLines: 1,
                  counterText: '',
                  suffixIcon: widget.onCancelReply == null
                      ? null
                      : IconButton(
                          tooltip: l10n.commonCancel,
                          onPressed: _sending ? null : widget.onCancelReply,
                          icon: const Icon(Icons.clear, size: 15),
                        ),
                  suffixIconConstraints: const BoxConstraints(minHeight: 32),
                ),
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: l10n.replyPostComment,
              onPressed: widget.enabled && !_sending && !_switchingAccount
                  ? widget.onOpenEditor
                  : null,
              icon: const Icon(Icons.open_in_full, size: 17),
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _draft,
              builder: (context, value, _) => IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: l10n.commonSend,
                onPressed:
                    !widget.enabled ||
                        _sending ||
                        _switchingAccount ||
                        value.text.trim().isEmpty
                    ? null
                    : _send,
                icon: _sending
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 1.5),
                      )
                    : const Icon(Icons.send_outlined, size: 18),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The same publishing endpoint handles the quick composer and the full editor.
Future<bool> postDesktopReply(
  BuildContext context, {
  required ReplyController<Object?> controller,
  required String message,
  int? root,
  int? parent,
  required void Function(ReplyInfo? reply) onPublished,
}) async {
  final l10n = context.l10n;
  final account = Accounts.main;
  if (!account.isLogin) {
    SmartDialog.showToast(l10n.accountPleaseSignIn);
    return false;
  }
  final (inputDisabled, _) = controller.replyHint;
  if (inputDisabled) return false;
  final oid = controller.oid;
  try {
    final result = await VideoHttp.replyAdd(
      oid: oid,
      type: controller.replyType,
      message: message,
      root: root,
      parent: parent,
      account: account,
    );
    if (result case Success(:final response)) {
      if (!controller.isClosed &&
          controller.oid == oid &&
          Accounts.main == account) {
        onPublished(response);
      }
      SmartDialog.showToast(l10n.commonSent);
      return true;
    }
    result.toast();
  } catch (_) {
    SmartDialog.showToast(l10n.commonSaveFailed);
  }
  return false;
}
