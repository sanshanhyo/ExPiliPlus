import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/assets.dart';
import 'package:ex_piliplus/common/widgets/selection_text.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

class HttpError extends StatelessWidget {
  const HttpError({
    super.key,
    this.isSliver = true,
    this.errMsg,
    this.onReload,
    this.btnText,
    this.safeArea = true,
  });

  final bool isSliver;
  final String? errMsg;
  final VoidCallback? onReload;
  final String? btnText;
  final bool safeArea;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (PlatformUtils.isDesktop) {
      final body = Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              28,
              16,
              28 + (safeArea ? MediaQuery.viewPaddingOf(context).bottom : 0),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                Icon(
                  errMsg == null ? Icons.inbox_outlined : Icons.error_outline,
                  size: 36,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                SelectionText(
                  errMsg ?? context.l10n.commonNoData,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleSmall,
                ),
                if (onReload != null)
                  _RetryButton(
                    onReload!,
                    btnText ?? context.l10n.commonTapToRetry,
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
    final child = Column(
      mainAxisSize: .min,
      mainAxisAlignment: .center,
      crossAxisAlignment: .center,
      children: [
        const SizedBox(height: 40),
        SvgPicture.asset(Assets.error, height: 200),
        const SizedBox(height: 30),
        Padding(
          padding: const .symmetric(horizontal: 16, vertical: 5),
          child: SelectionText(
            errMsg ?? context.l10n.commonNoData,
            textAlign: .center,
            style: theme.textTheme.titleSmall,
          ),
        ),
        if (onReload != null)
          FilledButton.tonal(
            onPressed: onReload,
            style: FilledButton.styleFrom(
              tapTargetSize: .padded,
              backgroundColor: theme.colorScheme.primary.withAlpha(20),
              shadowColor: Colors.transparent,
            ),
            child: Text(
              btnText ?? context.l10n.commonTapToRetry,
              style: TextStyle(color: theme.colorScheme.primary),
            ),
          ),
        if (safeArea)
          SizedBox(height: 40 + MediaQuery.viewPaddingOf(context).bottom),
      ],
    );

    return isSliver
        ? SliverToBoxAdapter(child: child)
        : SizedBox(width: double.infinity, child: child);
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
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.refresh, size: 18),
    label: Text(widget.label),
  );
}
