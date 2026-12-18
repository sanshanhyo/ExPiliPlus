import 'package:ex_piliplus/common/widgets/selection_text.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';

class DesktopVideoDescription extends StatefulWidget {
  const DesktopVideoDescription({
    super.key,
    required this.text,
    this.richText,
  });

  final String text;
  final InlineSpan Function()? richText;

  @override
  State<DesktopVideoDescription> createState() =>
      _DesktopVideoDescriptionState();
}

class _DesktopVideoDescriptionState extends State<DesktopVideoDescription> {
  bool _expanded = false;

  @override
  void didUpdateWidget(covariant DesktopVideoDescription oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.text != oldWidget.text) _expanded = false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final style = theme.textTheme.bodyMedium!.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      height: 1.42,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final text = TextSpan(text: widget.text, style: style);
        final painter = TextPainter(
          text: text,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.localeOf(context),
          maxLines: 3,
        )..layout(maxWidth: constraints.maxWidth);
        final canExpand = painter.didExceedMaxLines;
        painter.dispose();
        return Column(
          crossAxisAlignment: .start,
          children: [
            if (_expanded || !canExpand)
              SelectionText.rich(widget.richText?.call() ?? text, style: style)
            else
              Text(
                widget.text,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            if (canExpand)
              TextButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  _expanded ? l10n.commonCollapse : l10n.commonExpand,
                ),
              ),
          ],
        );
      },
    );
  }
}
