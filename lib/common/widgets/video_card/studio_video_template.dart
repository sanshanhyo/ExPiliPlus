import 'package:flutter/foundation.dart' show ValueListenable, listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:yuri/models/model_video.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/services/lua/lua_video_hooks.dart';
import 'package:yuri/utils/platform_utils.dart';

/// One desktop subscription for the entire virtualized feed and its overlays.
/// Only cards that read the template depend on it.
class StudioCardScope extends InheritedNotifier<ValueListenable<StudioLayout>> {
  StudioCardScope({super.key, required super.child})
    : super(notifier: StudioLayout.listenable);
}

/// Maps the same slots to a horizontal/compact card without replacing page
/// actions, selection masks, progress indicators or the thumbnail widget.
class StudioVideoTemplate {
  StudioVideoTemplate._(StudioLayout layout)
    : titleSize = layout.size(StudioArea.card)?.toDouble(),
      order = layout.items(StudioArea.card);

  final double? titleSize;
  final List<String>? order;

  static StudioVideoTemplate of(BuildContext context) {
    if (!PlatformUtils.isDesktop) {
      return StudioVideoTemplate._(const StudioLayout());
    }
    final scope = context.dependOnInheritedWidgetOfExactType<StudioCardScope>();
    return StudioVideoTemplate._(
      scope?.notifier?.value ?? StudioLayout.current,
    );
  }

  bool get reordered =>
      order != null && !listEquals(order, StudioArea.card.defaults);
  bool get reverse => reordered && order!.first != 'cover';
  bool shows(String id) => order?.contains(id) ?? true;

  /// Trailing buttons remain on the outer edge even when the cover moves.
  List<Widget> pair(Widget cover, Widget details, {Widget? gap}) => [
    if (reverse) details else cover,
    ?gap,
    if (reverse) cover else details,
  ];

  Widget metadata(
    BuildContext context, {
    required Widget title,
    BaseSimpleVideoItemModel? publicVideo,
    String? author,
    String? date,
    Widget? stats,
    Widget? extra,
    double right = 0,
  }) {
    final theme = Theme.of(context);
    final rows = <String, Widget>{
      if (publicVideo != null && order != null)
        for (final id in order!)
          if (StudioLayout.isScript(id))
            id: LuaVideoBadge(
              id: StudioLayout.scriptId(id),
              video: publicVideo,
            ),
      'title': DefaultTextStyle(
        style: theme.textTheme.bodyMedium!.copyWith(
          fontSize: titleSize,
          height: 1.35,
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        child: title,
      ),
      if (author != null && author.isNotEmpty) 'author': Text(author),
      if (date != null && date.isNotEmpty) 'date': Text(date),
      if (stats != null)
        'stats': FittedBox(fit: BoxFit.scaleDown, child: stats),
    };
    final keys = order ?? StudioArea.card.defaults;
    final children = [
      for (final key in keys)
        if (rows[key] case final row?)
          KeyedSubtree(key: ValueKey('studio-meta-$key'), child: row),
      ?extra,
    ];
    return Padding(
      padding: EdgeInsets.only(right: right),
      child: LayoutBuilder(
        builder: (context, box) {
          if (children.isEmpty || box.maxWidth <= 0) {
            return const SizedBox.shrink();
          }
          final content = DefaultTextStyle(
            style: theme.textTheme.bodySmall!.copyWith(
              height: 1.2,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: children,
            ),
          );
          if (!box.hasBoundedHeight) return content;
          return FittedBox(
            alignment: Alignment.topLeft,
            fit: BoxFit.scaleDown,
            child: SizedBox(width: box.maxWidth, child: content),
          );
        },
      ),
    );
  }
}
