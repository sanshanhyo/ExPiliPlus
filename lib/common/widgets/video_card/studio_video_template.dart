import 'package:flutter/foundation.dart' show ValueListenable, listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:yuri/models/model_video.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/services/lua/lua_video_hooks.dart';

/// One subscription for the entire virtualized feed and its overlays.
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

  factory StudioVideoTemplate.preview(StudioLayout layout) =>
      StudioVideoTemplate._(layout);

  static bool showInlineDate(double width, TextScaler scaler) =>
      width >= scaler.scale(12) * 12;

  final double? titleSize;
  final List<String>? order;

  static StudioVideoTemplate of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<StudioCardScope>();
    return StudioVideoTemplate._(
      scope?.notifier?.value ?? StudioLayout.current,
    );
  }

  bool get reordered =>
      order != null && !listEquals(order, StudioArea.card.platformDefaults);
  bool get mobileSplit =>
      StudioLayout.mobile &&
      reordered &&
      order!.first != 'cover' &&
      order!.last != 'cover';
  bool get reverse => reordered && order!.first != 'cover';
  bool shows(String id) => order?.contains(id) ?? true;

  /// The cover splits the caption into two regions in both grid and list
  /// layouts. Keep page-specific trailing actions outside those regions.
  List<Widget> arrange({
    required Widget cover,
    required Map<String, Widget> fields,
    required Widget Function(List<Widget> rows) section,
    Widget? gap,
    Widget? extra,
  }) {
    final ids = order ?? StudioArea.card.platformDefaults;
    final split = ids.indexOf('cover');
    List<Widget> rows(Iterable<String> keys) => [
      for (final id in keys) ?fields[id],
    ];
    final before = rows(ids.take(split));
    final after = rows(ids.skip(split + 1));
    if (extra != null) {
      (after.isNotEmpty || before.isEmpty ? after : before).add(extra);
    }
    return [
      if (before.isNotEmpty) ...[section(before), ?gap],
      cover,
      if (after.isNotEmpty) ...[?gap, section(after)],
    ];
  }

  List<Widget> pair(Widget cover, Widget details, {Widget? gap}) {
    if (mobileSplit && details is Expanded) {
      final content = details.child;
      if (content is StudioCardCaptions) return content.around(cover, gap: gap);
      // Favorites and watch-later rows overlay their remove button on the
      // caption. Pin it to the outer edge, never clone it on both sides.
      if (content is Stack &&
          content.children.firstOrNull is StudioCardCaptions &&
          content.children.skip(1).every((child) => child is Positioned)) {
        final text = content.children.first as StudioCardCaptions;
        return [
          Expanded(
            child: Stack(
              clipBehavior: content.clipBehavior,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: text.around(cover, gap: gap),
                ),
                ...content.children.skip(1),
              ],
            ),
          ),
        ];
      }
    }
    return [
      if (reverse) details else cover,
      ?gap,
      if (reverse) cover else details,
    ];
  }

  Widget vertical({
    required Widget cover,
    required Map<String, Widget> fields,
    BaseSimpleVideoItemModel? publicVideo,
    EdgeInsets padding = const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
  }) {
    final ids = order ?? StudioArea.card.platformDefaults;
    final rows = <String, Widget>{
      ...fields,
      if (publicVideo != null)
        for (final id in ids)
          if (StudioLayout.isScript(id))
            id: LuaVideoBadge(
              id: StudioLayout.scriptId(id),
              video: publicVideo,
            ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: arrange(
        cover: cover,
        fields: {
          for (final entry in rows.entries)
            entry.key: KeyedSubtree(
              key: ValueKey('studio-grid-${entry.key}'),
              child: entry.value,
            ),
        },
        section: (children) => Expanded(
          flex: children.length,
          child: Padding(padding: padding, child: _fit(children)),
        ),
      ),
    );
  }

  Widget _fit(List<Widget> children) => LayoutBuilder(
    builder: (context, box) {
      if (children.isEmpty || box.maxWidth <= 0 || box.maxHeight <= 0) {
        return const SizedBox.shrink();
      }
      final content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 3,
        children: children,
      );
      if (!box.hasBoundedHeight) return content;
      return FittedBox(
        alignment: Alignment.topLeft,
        fit: BoxFit.scaleDown,
        child: SizedBox(width: box.maxWidth, child: content),
      );
    },
  );

  StudioCardCaptions metadata(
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
    return StudioCardCaptions._(
      template: this,
      extra: extra,
      fields: {
        for (final entry in rows.entries)
          entry.key: KeyedSubtree(
            key: ValueKey('studio-meta-${entry.key}'),
            child: entry.value,
          ),
      },
      buildGroup: (children) => Padding(
        padding: EdgeInsets.only(right: right),
        child: DefaultTextStyle(
          style: theme.textTheme.bodySmall!.copyWith(
            height: 1.2,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          child: _fit(children),
        ),
      ),
    );
  }
}

class StudioCardCaptions extends StatelessWidget {
  const StudioCardCaptions._({
    required this.template,
    required this.fields,
    required this.extra,
    required this.buildGroup,
  });

  final StudioVideoTemplate template;
  final Map<String, Widget> fields;
  final Widget? extra;
  final Widget Function(List<Widget>) buildGroup;

  List<Widget> around(Widget cover, {Widget? gap}) => template.arrange(
    cover: cover,
    gap: gap,
    fields: fields,
    extra: extra,
    section: (rows) => Expanded(flex: rows.length, child: buildGroup(rows)),
  );

  @override
  Widget build(BuildContext context) => buildGroup([
    for (final id in template.order ?? StudioArea.card.platformDefaults)
      ?fields[id],
    ?extra,
  ]);
}
