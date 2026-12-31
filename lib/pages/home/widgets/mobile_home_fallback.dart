import 'package:material_ui/material_ui.dart';
import 'package:yuri/pages/home/widgets/desktop_home_modules.dart';
import 'package:yuri/pages/studio/studio_group_view.dart';
import 'package:yuri/pages/studio/studio_layout.dart';

/// When recommendations are hidden, the first visible channel owns the
/// optional rows. Keep them inside its scroll view, ahead of its paged list.
class MobileHomeFallback extends InheritedWidget {
  const MobileHomeFallback({
    super.key,
    required super.child,
    required this.layout,
    this.search,
  });

  final StudioLayout layout;
  final Widget? search;

  static Widget? sliverOf(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<MobileHomeFallback>();
    if (scope == null) return null;
    final nodes = scope.layout
        .tree(.home)
        .children
        .where(
          (item) => item != 'feed' && item != 'header',
        );
    if (nodes.isEmpty) return null;
    final modules = homeModuleWidgets(scope.layout, search: scope.search);
    final gap = scope.layout.gap(.home)?.toDouble() ?? 0;
    return SliverToBoxAdapter(
      child: Padding(
        padding: EdgeInsets.only(bottom: gap),
        child: StudioGroupView(
          group: StudioGroup(horizontal: false, children: nodes),
          minColumnWidth: 156,
          gap: gap,
          itemBuilder: (id) =>
              modules[StudioLayout.kind(id)] ?? const SizedBox.shrink(),
        ),
      ),
    );
  }

  @override
  bool updateShouldNotify(MobileHomeFallback oldWidget) =>
      layout != oldWidget.layout ||
      (search == null) != (oldWidget.search == null);
}
