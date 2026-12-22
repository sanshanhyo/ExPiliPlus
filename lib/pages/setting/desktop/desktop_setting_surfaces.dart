import 'package:material_ui/material_ui.dart';

class DesktopSettingCard extends StatelessWidget {
  const DesktopSettingCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    return Material(
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .62)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < children.length; index++) ...[
            if (index > 0)
              Divider(
                height: 1,
                indent: 16,
                endIndent: 16,
                color: colors.outlineVariant.withValues(alpha: .55),
              ),
            children[index],
          ],
        ],
      ),
    );
  }
}

class DesktopSettingSectionHeading extends StatelessWidget {
  const DesktopSettingSectionHeading({
    super.key,
    required this.title,
    this.description,
    this.action,
    this.icon,
  });

  final String title;
  final String? description;
  final Widget? action;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      spacing: 8,
      children: [
        if (icon case final icon?)
          Icon(icon, color: theme.colorScheme.primary, size: 17),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (description case final description?)
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        ?action,
      ],
    );
  }
}

class DesktopSettingChoice<T extends Object> extends StatelessWidget {
  const DesktopSettingChoice({
    super.key,
    required this.items,
    required this.value,
    required this.onSelected,
  });

  final List<(T, String)> items;
  final T value;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelMedium;
    return LayoutBuilder(
      builder: (context, constraints) {
        final segmented =
            items.length >= 2 &&
            items.length <= 4 &&
            items.any((item) => item.$1 == value) &&
            _segmentedWidth(context, style) <= constraints.maxWidth;
        if (segmented) {
          return Align(
            alignment: AlignmentDirectional.centerStart,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(30),
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: .065),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: AnimatedAlign(
                        alignment: AlignmentDirectional(
                          -1 +
                              2 *
                                  items.indexWhere((item) => item.$1 == value) /
                                  (items.length - 1),
                          0,
                        ),
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 205),
                        curve: Curves.easeOutCubic,
                        child: FractionallySizedBox(
                          widthFactor: 1 / items.length,
                          heightFactor: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(28),
                              color: Theme.of(context).colorScheme.primary
                                  .withValues(alpha: .18),
                              border: Border.all(
                                color: Theme.of(context).colorScheme.primary
                                    .withValues(alpha: .36),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SegmentedButton<T>(
                    segments: [
                      for (final (item, label) in items)
                        ButtonSegment(value: item, label: Text(label)),
                    ],
                    selected: {value},
                    showSelectedIcon: false,
                    onSelectionChanged: (selection) =>
                        onSelected(selection.single),
                    style: ButtonStyle(
                      side: const WidgetStatePropertyAll(BorderSide.none),
                      backgroundColor: const WidgetStatePropertyAll(
                        Colors.transparent,
                      ),
                      foregroundColor: WidgetStateProperty.resolveWith(
                        (states) => states.contains(WidgetState.selected)
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: WidgetStatePropertyAll(style),
                      padding: const WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return Wrap(
          spacing: 6,
          runSpacing: 5,
          children: [
            for (final (item, label) in items)
              ChoiceChip(
                showCheckmark: false,
                selected: value == item,
                label: Text(label),
                onSelected: (selected) {
                  if (selected) onSelected(item);
                },
                labelStyle: style,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
          ],
        );
      },
    );
  }

  double _segmentedWidth(BuildContext context, TextStyle? style) {
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    );
    var widest = 0.0;
    for (final (_, label) in items) {
      painter
        ..text = TextSpan(text: label, style: style)
        ..layout();
      widest = (painter.width + 26).clamp(widest, double.infinity);
    }
    painter.dispose();
    return widest.clamp(48.0, double.infinity) * items.length;
  }
}
