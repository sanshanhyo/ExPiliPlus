import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';

/// A scrollable sheet that starts below the player and can grow to the safe area.
Future<void> showMobileIntroSheet(
  BuildContext context, {
  required double playerHeight,
  required String title,
  required List<Widget> children,
  VoidCallback? onCopy,
}) {
  return showGlassSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: .12),
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxHeight;
        final initial = (1 - playerHeight / available).clamp(.44, .9);
        final scheme = ColorScheme.of(context);
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: initial,
          minChildSize: .3,
          maxChildSize: 1,
          snap: true,
          snapSizes: [initial],
          builder: (context, scroll) => ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            child: GlassSurface(
              radius: 0,
              level: GlassLevel.heavy,
              child: Material(
                type: MaterialType.transparency,
                child: CustomScrollView(
                  controller: scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverAppBar(
                      primary: false,
                      pinned: true,
                      backgroundColor: Colors.transparent,
                      surfaceTintColor: Colors.transparent,
                      elevation: 0,
                      scrolledUnderElevation: 0,
                      flexibleSpace: ColoredBox(
                        color: scheme.surface.withValues(alpha: .93),
                      ),
                      toolbarHeight: 64,
                      centerTitle: true,
                      leading: IconButton(
                        tooltip: context.l10n.commonClose,
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded),
                      ),
                      title: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      actions: [
                        if (onCopy != null)
                          IconButton(
                            tooltip: context.l10n.commonCopy,
                            onPressed: onCopy,
                            icon: const Icon(Icons.copy_rounded, size: 20),
                          ),
                      ],
                    ),
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        20,
                        12,
                        20,
                        MediaQuery.paddingOf(context).bottom + 24,
                      ),
                      sliver: SliverList.list(children: children),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
