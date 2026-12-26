import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:material_ui/material_ui.dart';

enum LibraryLayout {
  list(Icons.view_agenda_outlined, '横向列表', 'List'),
  grid(Icons.grid_view_rounded, '双列网格', 'Grid'),
  compact(Icons.view_list_rounded, '紧凑列表', 'Compact');

  const LibraryLayout(this.icon, this.label, this.english);
  final IconData icon;
  final String label, english;

  static LibraryLayout resolve(
    Object? layouts,
    String page,
    LibraryLayout fallback,
  ) {
    final mode = layouts is Map ? layouts[page] : null;
    return values.firstWhere(
      (layout) => layout.name == mode,
      orElse: () => fallback,
    );
  }
}

/// Preferences belong to a library destination, never to a video or folder ID.
mixin LibraryLayoutMixin<T extends StatefulWidget> on State<T> {
  String get libraryKey;
  LibraryLayout get defaultLibraryLayout => LibraryLayout.list;
  static const _key = SettingBoxKey.mobileLibraryLayouts;

  LibraryLayout get libraryLayout => LibraryLayout.resolve(
    GStorage.setting.get(_key),
    libraryKey,
    defaultLibraryLayout,
  );

  void setLibraryLayout(LibraryLayout layout) {
    if (!mounted || layout == libraryLayout) return;
    final current = GStorage.setting.get(_key);
    // Hive makes writes visible synchronously, including to other open pages.
    GStorage.setting.put(_key, <String, String>{
      if (current is Map)
        for (final entry in current.entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String,
      libraryKey: layout.name,
    });
    setState(() {});
  }

  Widget? _librarySearch;

  void showLibrarySearch(Widget content) {
    if (mounted) setState(() => _librarySearch = content);
  }

  Widget wrapLibrarySearch(Widget child) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeFocus(
          excluding: _librarySearch != null,
          child: IgnorePointer(ignoring: _librarySearch != null, child: child),
        ),
        if (_librarySearch case final search?)
          LibrarySearchScope(
            close: () {
              if (mounted) setState(() => _librarySearch = null);
            },
            child: search,
          ),
      ],
    );
  }

  Widget libraryLayoutButton() {
    final selected = libraryLayout;
    final en = Localizations.localeOf(context).languageCode == 'en';
    return glassPopupButton<LibraryLayout>(
      icon: Icon(selected.icon),
      tooltip: en ? 'Layout' : '切换布局',
      onSelected: setLibraryLayout,
      itemBuilder: (context) => [
        for (final layout in LibraryLayout.values)
          PopupMenuItem(
            value: layout,
            child: Row(
              children: [
                Icon(layout.icon, size: 20),
                const SizedBox(width: 12),
                Expanded(child: Text(en ? layout.english : layout.label)),
                if (layout == selected)
                  Icon(
                    Icons.check_rounded,
                    color: Theme.of(context).colorScheme.primary,
                    size: 19,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Reuses a media search controller without navigating away from its shelf.
class LibrarySearchScope extends InheritedWidget {
  const LibrarySearchScope({
    super.key,
    required super.child,
    required this.close,
  });
  final VoidCallback close;

  static LibrarySearchScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LibrarySearchScope>();

  @override
  bool updateShouldNotify(LibrarySearchScope oldWidget) => false;
}

class LibraryAppBar extends StatelessWidget implements PreferredSizeWidget {
  const LibraryAppBar({
    super.key,
    required this.title,
    this.actions,
    this.leading,
    this.bottom,
    this.automaticallyImplyLeading = true,
  });
  final Widget title;
  final Widget? leading;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final bool automaticallyImplyLeading;

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final effects = VisualEffects.of(context);
    final blur = effects.blur && !MediaQuery.highContrastOf(context);
    final pane = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.alphaBlend(
              scheme.primary.withValues(alpha: .052),
              scheme.surface,
            ).withValues(alpha: blur ? effects.opacity(.96) : 1),
            scheme.surface.withValues(alpha: blur ? effects.opacity(.76) : 1),
          ],
        ),
        border: Border(
          bottom: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: .32),
            width: .5,
          ),
        ),
      ),
    );
    return AppBar(
      centerTitle: true,
      automaticallyImplyLeading: false,
      titleTextStyle: theme.textTheme.titleMedium?.copyWith(
        fontSize: 17,
        fontWeight: FontWeight.w600,
      ),
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      flexibleSpace: blur
          ? ClipRect(
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                child: pane,
              ),
            )
          : pane,
      leading:
          leading ??
          (automaticallyImplyLeading
              ? Center(
                  child: IconButton(
                    tooltip: MaterialLocalizations.of(context)
                        .backButtonTooltip,
                    onPressed: () => Navigator.maybePop(context),
                    style: IconButton.styleFrom(
                      backgroundColor: scheme.onSurface.withValues(alpha: .06),
                    ),
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 18,
                    ),
                  ),
                )
              : null),
      titleSpacing: 2,
      title: title,
      actions: actions,
      bottom: bottom,
    );
  }
}

class LibraryBottomBar extends StatelessWidget {
  const LibraryBottomBar({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    minimum: const EdgeInsets.fromLTRB(12, 6, 12, 10),
    child: GlassSurface(
      radius: 24,
      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 8),
      child: child,
    ),
  );
}

/// Fixed rows are unsuitable for the two list sizes at large accessibility scales.
class LibrarySliver extends StatelessWidget {
  const LibrarySliver({
    super.key,
    required this.layout,
    required this.itemCount,
    required this.itemBuilder,
    this.gridExtent,
    this.gridCaptionExtent,
    this.coverAspectRatio = 16 / 9,
    this.padding = const EdgeInsets.symmetric(horizontal: 14),
  });
  final LibraryLayout layout;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double? gridExtent;
  final double? gridCaptionExtent;
  final double coverAspectRatio;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) {
    if (layout != LibraryLayout.grid) {
      return SliverPadding(
        padding: padding,
        sliver: SliverList.builder(
          itemBuilder: itemBuilder,
          itemCount: itemCount,
        ),
      );
    }
    final text = MediaQuery.textScalerOf(context);
    return SliverPadding(
      padding: padding,
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          final width = (constraints.crossAxisExtent - 12) / 2;
          final caption =
              gridCaptionExtent ??
              math.max(
                92.0,
                text.scale(15) * 2.8 + text.scale(12) * 3 + 18,
              );
          return SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 8,
              mainAxisExtent: gridExtent ?? width / coverAspectRatio + caption,
            ),
            itemCount: itemCount,
            itemBuilder: itemBuilder,
          );
        },
      ),
    );
  }
}

class LibraryItem extends StatelessWidget {
  const LibraryItem({
    super.key,
    required this.layout,
    required this.cover,
    this.coverAspectRatio = 16 / 9,
    required this.title,
    this.subtitle,
    this.detail,
    this.trailing,
    this.onTap,
    this.onLongPress,
  });
  final LibraryLayout layout;
  final Widget cover, title;
  final double coverAspectRatio;
  final Widget? subtitle, detail, trailing;
  final VoidCallback? onTap, onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compact = layout == LibraryLayout.compact;
    final grid = layout == LibraryLayout.grid;
    final caption = DefaultTextStyle(
      style: theme.textTheme.bodySmall!.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        height: 1.35,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DefaultTextStyle(
            style: theme.textTheme.bodyMedium!.copyWith(
              fontWeight: FontWeight.w600,
              fontSize: compact || grid ? 14 : 15,
              height: 1.35,
            ),
            maxLines: compact ? 1 : 2,
            overflow: TextOverflow.ellipsis,
            child: title,
          ),
          if (subtitle != null) ...[
            SizedBox(height: compact ? 2 : 4),
            subtitle!,
          ],
          if (detail != null) ...[const SizedBox(height: 2), detail!],
        ],
      ),
    );
    final info = Row(
      crossAxisAlignment: grid
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        Expanded(child: caption),
        ?trailing,
      ],
    );
    final image = AspectRatio(aspectRatio: coverAspectRatio, child: cover);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        onLongPress: onLongPress,
        child: grid
            ? Column(
                children: [
                  image,
                  const SizedBox(height: 7),
                  Expanded(
                    child: Align(alignment: Alignment.topLeft, child: info),
                  ),
                ],
              )
            : Padding(
                padding: EdgeInsets.symmetric(vertical: compact ? 6 : 9),
                child: LayoutBuilder(
                  builder: (context, box) => Row(
                    children: [
                      SizedBox(
                        width: math.min(
                          box.maxWidth * (compact ? .26 : .38),
                          coverAspectRatio == 1
                              ? (compact ? 52 : 76)
                              : (compact ? 115 : 184),
                        ),
                        child: image,
                      ),
                      SizedBox(width: compact ? 9 : 12),
                      Expanded(child: info),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
