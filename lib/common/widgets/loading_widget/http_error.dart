import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:ex_piliplus/common/widgets/selection_text.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ex_piliplus/common/widgets/glass_motion.dart';

import 'package:ex_piliplus/common/widgets/loading_widget/glass_state.dart';
export 'package:ex_piliplus/common/widgets/loading_widget/glass_state.dart';

class HttpError extends StatelessWidget {
  const HttpError({
    super.key,
    this.isSliver = true,
    this.errMsg,
    this.scene,
    this.onReload,
    this.btnText,
    this.safeArea = true,
  });

  final bool isSliver;
  final String? errMsg;
  final GlassScene? scene;
  final VoidCallback? onReload;
  final String? btnText;
  final bool safeArea;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final message = errMsg?.trim() ?? '';
    final l10n = context.l10n;
    final empty = message.isEmpty || message == l10n.commonNoData;
    final kind = empty
        ? scene ?? GlassScene.end
        : GlassScene.forMessage(message);
    final locale = Localizations.localeOf(context);
    final zh = locale.languageCode == 'zh' && locale.scriptCode != 'Hant';
    final technical =
        RegExp(
          r'https?://|exception|stacktrace|socket|<html|<head|authorization|cookie|sessdata|token|password|signature|csrf|access.key|secret|[?&]\w+=|[\w-]{32,}|\s#0\b|\{["\x27]',
          caseSensitive: false,
        ).hasMatch(message) ||
        message.length > 160;
    final title = empty
        ? (zh && scene != null
              ? kind.title
              : kind == GlassScene.comment
              ? l10n.replyNoCommentsYet
              : l10n.commonNoData)
        : technical
        ? (zh ? kind.title : l10n.commonServerError)
        : message;
    final hint = zh && (empty || technical) && kind != GlassScene.end
        ? kind.hint
        : '';
    // Never pass request bodies, URLs, or raw exceptions to the details view.
    final code = RegExp(
      r'\b(?:http|status(?:code)?)[\s:=/]+([45]\d\d)\b',
      caseSensitive: false,
    ).firstMatch(message)?.group(1);
    final detail = [
      if (code != null) 'HTTP $code',
      if (RegExp('timeout|timed out', caseSensitive: false).hasMatch(message))
        'Timeout',
      if (message.contains('SocketException')) 'SocketException',
      if (message.contains('HandshakeException')) 'TLS handshake',
      if (message.contains('FormatException')) 'FormatException',
      if (message.contains('DioException')) 'DioException',
    ].join(' · ');
    final body = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            24,
            16,
            24 + (safeArea ? MediaQuery.viewPaddingOf(context).bottom : 0),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              GlassStateArt(
                kind,
                size: kind == GlassScene.comment || !isSliver ? 96 : 136,
              ),
              SelectionText(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              if (hint.isNotEmpty)
                Text(
                  hint,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              if (onReload != null)
                _RetryButton(onReload!, btnText ?? l10n.commonTapToRetry),
              if (detail.isNotEmpty)
                TextButton(
                  onPressed: () => showGlassSheet<void>(
                    context: context,
                    showDragHandle: true,
                    builder: (_) => SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 16,
                          children: [
                            Text(
                              l10n.commonDetails,
                              style: theme.textTheme.titleMedium,
                            ),
                            SelectionText(detail, textAlign: TextAlign.center),
                            FilledButton.tonalIcon(
                              onPressed: () => Utils.copyText(detail),
                              icon: const Icon(Icons.copy_rounded, size: 18),
                              label: Text(l10n.commonCopy),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  child: Text(l10n.commonViewDetails),
                ),
            ],
          ),
        ),
      ),
    );
    return isSliver
        ? SliverToBoxAdapter(child: body)
        : SingleChildScrollView(primary: false, child: body);
  }
}

class _RetryButton extends StatefulWidget {
  const _RetryButton(this.retry, this.label);
  final VoidCallback retry;
  final String label;

  @override
  State<_RetryButton> createState() => _RetryButtonState();
}

class _RetryButtonState extends State<_RetryButton> {
  bool _pending = false;

  Future<void> _reload() async {
    if (_pending) return;
    final action = widget.retry;
    if (action is! Future<void> Function()) {
      action();
      return;
    }
    setState(() => _pending = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) => FilledButton.tonalIcon(
    onPressed: _pending ? null : _reload,
    icon: _pending
        ? const SizedBox.square(
            dimension: 16,
            child: GlassMotion.ring(size: 16),
          )
        : const Icon(Icons.refresh, size: 18),
    label: Text(widget.label),
  );
}
