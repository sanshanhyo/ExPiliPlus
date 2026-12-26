import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/models/common/enum_with_label.dart';
import 'package:ex_piliplus/models/common/home_tab_type.dart';
import 'package:ex_piliplus/models/common/nav_bar_config.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';

export 'package:ex_piliplus/common/widgets/tool_app_bar.dart' show toolAppBar;

class ToolGroup extends StatelessWidget {
  const ToolGroup({
    super.key,
    required this.children,
    this.padding = EdgeInsets.zero,
  });
  final List<Widget> children;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) {
    final c = ColorScheme.of(context);
    return Material(
      color: c.surfaceContainer,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          width: .6,
          color: c.outlineVariant.withValues(alpha: .42),
        ),
      ),
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  thickness: .5,
                  indent: 16,
                  endIndent: 16,
                  color: c.outlineVariant.withValues(alpha: .46),
                ),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

Widget uploaderRow(
  BuildContext context,
  int mid, {
  required VoidCallback open,
  required VoidCallback remove,
}) {
  final colors = ColorScheme.of(context);
  return ListTile(
    onTap: open,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
    leading: CircleAvatar(
      radius: 23,
      backgroundColor: colors.primaryContainer,
      foregroundColor: colors.onPrimaryContainer,
      child: const Icon(Icons.person_outline_rounded),
    ),
    title: Text('$mid', style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: Text(context.l10n.commentPlusOneUploaderUid),
    trailing: TextButton(
      style: TextButton.styleFrom(
        backgroundColor: colors.error.withValues(alpha: .08),
        foregroundColor: colors.error,
      ),
      onPressed: remove,
      child: Text(context.l10n.commonRemove),
    ),
  );
}

/// Sample controls intentionally keep their state local, independent of app settings.
class ThemeControlPreview extends StatefulWidget {
  const ThemeControlPreview({super.key});
  @override
  State<ThemeControlPreview> createState() => _ThemeControlPreviewState();
}

class _ThemeControlPreviewState extends State<ThemeControlPreview> {
  bool enabled = true;
  double progress = .62;
  @override
  Widget build(BuildContext context) {
    final c = ColorScheme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            c.primaryContainer,
            c.secondaryContainer,
            c.tertiaryContainer,
          ],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: GlassSurface(
          level: GlassLevel.light,
          radius: 21,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: Column(
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      context.l10n.commonPreview,
                      style: Theme.of(context).textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        for (final color in [
                          c.primary,
                          c.secondary,
                          c.tertiary,
                        ])
                          Flexible(
                            child: Container(
                              margin: const EdgeInsets.only(left: 5),
                              height: 16,
                              width: 16,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FilledButton.icon(
                        onPressed: () => setState(() => enabled = !enabled),
                        icon: Icon(
                          enabled
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          size: 20,
                        ),
                        label: Text(
                          enabled
                              ? context.l10n.commonPause
                              : context.l10n.commonPlay,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GlassSwitchShell(
                    child: Switch(
                      value: enabled,
                      onChanged: (v) => setState(() => enabled = v),
                    ),
                  ),
                ],
              ),
              Slider(
                value: progress,
                onChanged: (v) => setState(() => progress = v),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class TypeScalePreview extends StatelessWidget {
  const TypeScalePreview({super.key, required this.scale});
  final double scale;
  @override
  Widget build(BuildContext context) {
    final c = ColorScheme.of(context);
    final l = context.l10n;
    return MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: ToolGroup(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        children: [
          LibraryItem(
            layout: LibraryLayout.list,
            cover: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [c.primaryContainer, c.tertiaryContainer],
                      ),
                    ),
                  ),
                  FittedBox(
                    child: Icon(
                      Icons.landscape_rounded,
                      color: c.onPrimaryContainer.withValues(alpha: .64),
                    ),
                  ),
                  const Align(
                    alignment: Alignment.bottomRight,
                    child: Padding(
                      padding: EdgeInsets.all(4),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.all(Radius.circular(5)),
                        ),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          child: Text(
                            '08:26',
                            style: TextStyle(color: Colors.white, fontSize: 10),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            title: Text(l.previewMountainTitle),
            subtitle: Text(l.previewMountainAuthor),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: c.secondaryContainer,
                  foregroundColor: c.onSecondaryContainer,
                  child: const Icon(Icons.person_rounded, size: 21),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.previewMountainAuthor,
                        style: TextStyle(
                          color: c.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l.previewMountainComment,
                        style: const TextStyle(fontSize: 15, height: 1.55),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String barLabel(BuildContext context, EnumWithLabel type) => switch (type) {
  final HomeTabType t => t.localizedLabel(context.l10n),
  final NavigationBarType t => t.localizedLabel(context.l10n),
  _ => type.label,
};

class BarLayoutPreview extends StatefulWidget {
  const BarLayoutPreview({super.key, required this.items});
  final List<EnumWithLabel> items;
  @override
  State<BarLayoutPreview> createState() => _BarLayoutPreviewState();
}

class _BarLayoutPreviewState extends State<BarLayoutPreview> {
  EnumWithLabel? selected;
  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (items.isEmpty) return const SizedBox.shrink();
    final c = ColorScheme.of(context);
    final active = items.contains(selected) ? selected! : items.first;
    final tabs = items.first is HomeTabType;
    final duration = VisualEffects.of(context).duration(220);
    final nav = Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          height: 48,
          width: 86.0 * items.length,
          child: Stack(
            children: [
              AnimatedPositionedDirectional(
                duration: duration,
                curve: Curves.easeOutCubic,
                start: 10 + 86.0 * items.indexOf(active),
                top: 4,
                width: 66,
                height: 40,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: c.onSurface.withValues(alpha: .09),
                    shape: const StadiumBorder(),
                  ),
                ),
              ),
              Row(
                children: [
                  for (final t in items.whereType<NavigationBarType>())
                    Expanded(
                      child: IconButton(
                        tooltip: barLabel(context, t),
                        color: active == t ? c.onSurface : c.onSurfaceVariant,
                        onPressed: () => setState(() => selected = t),
                        icon: switch (t) {
                          NavigationBarType.home => Icon(
                            active == t
                                ? Icons.home_rounded
                                : Icons.home_outlined,
                          ),
                          NavigationBarType.dynamics => Icon(
                            active == t
                                ? Icons.dynamic_feed_rounded
                                : Icons.dynamic_feed_outlined,
                          ),
                          _ => active == t ? t.selectIcon : t.icon,
                        },
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    return GlassSurface(
      radius: 24,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      child: tabs
          ? SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final t in items)
                    InkWell(
                      onTap: () => setState(() => selected = t),
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 9,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              barLabel(context, t),
                              style: TextStyle(
                                fontSize: 15,
                                color: t == active
                                    ? c.onSurface
                                    : c.onSurfaceVariant,
                                fontWeight: t == active
                                    ? FontWeight.bold
                                    : FontWeight.w400,
                              ),
                            ),
                            const SizedBox(height: 6),
                            AnimatedContainer(
                              duration: duration,
                              height: 3,
                              width: t == active ? 20 : 0,
                              decoration: BoxDecoration(
                                color: c.primary,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            )
          : nav,
    );
  }
}
