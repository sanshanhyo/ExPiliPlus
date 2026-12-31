import 'package:material_ui/material_ui.dart';
import 'package:yuri/pages/studio/studio_layout.dart';

/// Shared by the canvas and the desktop home. Keep child identity when a
/// group collapses to one column on smaller windows.
class StudioGroupView extends StatelessWidget {
  const StudioGroupView({
    super.key,
    required this.group,
    required this.itemBuilder,
    this.gap = 0,
    this.minColumnWidth = 198,
  });

  final StudioGroup group;
  final Widget Function(String id) itemBuilder;
  final double gap;
  final double minColumnWidth;

  Widget _child(Object child) => child is StudioGroup
      ? StudioGroupView(
          group: child,
          itemBuilder: itemBuilder,
          gap: gap,
          minColumnWidth: minColumnWidth,
        )
      : KeyedSubtree(key: ValueKey(child), child: itemBuilder(child as String));

  @override
  Widget build(BuildContext context) {
    if (!group.horizontal) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap,
        children: group.children.map(_child).toList(),
      );
    }
    if (group.children.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = ((width + gap) / (minColumnWidth + gap)).floor().clamp(
          1,
          group.children.length,
        );
        final childWidth = (width - (columns - 1) * gap) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final child in group.children)
              SizedBox(
                key: child is String ? ValueKey(child) : null,
                width: childWidth,
                child: _child(child),
              ),
          ],
        );
      },
    );
  }
}
