import 'package:flutter/foundation.dart' show clampDouble, listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:yuri/common/widgets/player_bar.dart';
import 'package:yuri/pages/studio/studio_layout.dart';

/// The preview and the actual player use the same slots and width breakpoints.
/// Controls that do not apply to the current video are omitted by the caller.
class StudioControlStrip extends StatelessWidget {
  const StudioControlStrip({
    super.key,
    required this.order,
    required this.extent,
    required this.controls,
    this.composer,
    this.divider,
  });

  final List<String>? order;
  final double extent;
  final Map<String, Widget> controls;
  final Widget? composer;
  final Widget? divider;

  static bool isStandard(List<String>? order) =>
      order == null || listEquals(order, StudioArea.player.defaults);

  static const _playback = ['prev', 'play', 'next', 'volume', 'time'];
  static const _options = [
    'danmaku',
    'subtitle',
    'speed',
    'quality',
    'settings',
  ];
  static const _window = ['wide', 'mini', 'pip', 'fullscreen'];

  @override
  Widget build(BuildContext context) {
    final ids = order ?? StudioArea.player.defaults;
    final standard = isStandard(order);
    final split = ids.indexOf('space');
    final left = split < 0 ? ids : ids.take(split);
    final right = split < 0 ? const <String>[] : ids.skip(split + 1);
    final visible = ids.where(controls.containsKey).toList();

    Widget group(Iterable<String> keys) {
      final children = [
        for (final id in keys)
          if (controls[id] case final control?)
            KeyedSubtree(key: ValueKey(id), child: control),
      ];
      if (children.isEmpty) return const SizedBox.shrink();
      final row = Row(mainAxisSize: MainAxisSize.min, children: children);
      if (extent == 34) return row;
      return SizedBox(
        height: extent,
        child: FittedBox(child: SizedBox(height: 34, child: row)),
      );
    }

    if (standard) {
      return DesktopPlaybackControls(
        playback: [group(_playback)],
        options: [group(_options)],
        window: [group(_window)],
        composer: composer,
        divider: divider,
        extent: extent,
      );
    }
    final input = composer ?? (split >= 0 ? divider : null);
    final center = input == null
        ? null
        : LayoutBuilder(
            builder: (context, space) => Align(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: space.maxWidth < 260 && composer != null
                    ? FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SizedBox(width: 260, child: input),
                      )
                    : input,
              ),
            ),
          );

    return LayoutBuilder(
      builder: (context, bounds) {
        final width = bounds.maxWidth;
        final wrap =
            visible.length > 5 && width < (visible.length + 1) * extent;
        final cut = (visible.length / 2).ceil();
        // Only pass a center slot when there is room for it. Without a center,
        // PlayerBar also scales both edge groups together on tiny windows.
        final inline =
            !wrap &&
            width >=
                (visible.length + 2) * extent + (composer == null ? 80 : 260);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!inline && center != null) center,
            if (wrap) ...[
              PlayerBar(
                left: group(visible.take(cut)),
                right: const SizedBox.shrink(),
              ),
              PlayerBar(
                left: const SizedBox.shrink(),
                right: group(visible.skip(cut)),
              ),
            ] else
              PlayerBar(
                left: group(left),
                title: inline ? center : null,
                right: group(right),
              ),
          ],
        );
      },
    );
  }
}

class DesktopPlaybackControls extends StatelessWidget {
  const DesktopPlaybackControls({
    super.key,
    required this.playback,
    required this.options,
    required this.window,
    this.composer,
    this.divider,
    this.extent = 34,
  });

  final List<Widget> playback;
  final List<Widget> options;
  final List<Widget> window;
  final Widget? composer;
  final Widget? divider;
  final double extent;

  @override
  Widget build(BuildContext context) {
    Widget group(List<Widget> children) =>
        Row(mainAxisSize: MainAxisSize.min, children: children);

    final input = composer ?? divider;
    final center = input == null
        ? null
        : LayoutBuilder(
            builder: (context, space) {
              if (space.maxWidth < 260 && composer != null) {
                return FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(width: 260, child: input),
                );
              }
              return Align(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: input,
                ),
              );
            },
          );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 676 * extent / 34) {
          return PlayerBar(
            left: group(playback),
            title: center,
            right: group([...options, ...window]),
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PlayerBar(left: group(playback), right: group(window)),
            if (center != null && constraints.maxWidth < 500 * extent / 34)
              center,
            PlayerBar(
              left: const SizedBox.shrink(),
              title: constraints.maxWidth >= 500 * extent / 34 ? center : null,
              right: group(options),
            ),
          ],
        );
      },
    );
  }
}

/// A single capability pass precedes both layout and control construction.
/// No space is reserved for pending tracks or actions unavailable on this source.
class MobilePlayerCapabilities {
  const MobilePlayerCapabilities({
    required this.series,
    required this.wide,
    this.file = false,
    this.animated = false,
    this.heatmap = false,
    this.chapters = false,
    this.translation = false,
    this.subtitles = false,
    this.quality = true,
  });

  final bool series, wide, file, animated, heatmap, chapters;
  final bool translation, subtitles, quality;

  bool supports(String id) => switch (id) {
    'prev' || 'next' => file || series,
    'episode' => !file && series,
    'fit' => wide,
    'quality' => !file && wide && quality,
    'dmChart' => !file && heatmap,
    'aiTranslate' => !file && translation,
    'subtitle' => subtitles,
    'superResolution' => animated,
    'viewPoints' => chapters,
    _ => !file || !StudioLayout.isScript(id),
  };
}

class MobileStudioControlStrip extends StatelessWidget {
  const MobileStudioControlStrip({
    super.key,
    required this.order,
    required this.extent,
    required this.controls,
    this.divider,
    this.standard = false,
  });

  final List<String> order;
  final double extent;
  final Map<String, Widget> controls;
  final Widget? divider;

  /// The unedited phone player keeps its original single-line control bar.
  final bool standard;

  static bool available(
    String id, {
    required bool series,
    required bool wide,
    bool file = false,
    bool animated = false,
    bool heatmap = false,
    bool chapters = false,
    bool translation = false,
    bool subtitles = false,
    bool quality = true,
  }) => MobilePlayerCapabilities(
    series: series,
    wide: wide,
    file: file,
    animated: animated,
    heatmap: heatmap,
    chapters: chapters,
    translation: translation,
    subtitles: subtitles,
    quality: quality,
  ).supports(id);

  // Match the mobile player's stacked timestamps, textual menus and buttons.
  static double slotWidth(String id) => switch (id) {
    'play' || 'speed' => 42,
    'fit' || 'superResolution' || 'quality' => 55,
    _ => 35,
  };

  static double landscapePanelWidth(double width, double height) {
    final ideal = clampDouble(height / width * 1.08, 0.5, 0.7) * width;
    return width < 560 ? ideal : width - clampDouble(width - ideal, 280, 425);
  }

  static double subtitleClearance(double height) =>
      height > 70 ? height.ceilToDouble() : 70;

  @override
  Widget build(BuildContext context) {
    final ids = order.where((id) => id == 'space' || controls.containsKey(id));
    final split = ids.toList().indexOf('space');
    final keys = ids.where((id) => id != 'space').toList();

    Widget group(Iterable<String> ids) {
      final buttons = [
        for (final id in ids)
          if (controls[id] case final control?)
            KeyedSubtree(key: ValueKey('mobile-control-$id'), child: control),
      ];
      if (buttons.isEmpty) return const SizedBox.shrink();
      final row = Row(mainAxisSize: MainAxisSize.min, children: buttons);
      if (extent == 34) return row;
      return SizedBox(
        height: extent,
        child: FittedBox(child: SizedBox(height: 34, child: row)),
      );
    }

    Widget line(Widget left, Widget right, {Widget? marker}) => PlayerBar(
      left: left,
      right: marker == null
          ? right
          : Row(mainAxisSize: MainAxisSize.min, children: [marker, right]),
    );

    return LayoutBuilder(
      builder: (context, bounds) {
        final span =
            keys.fold<double>(0, (sum, id) => sum + slotWidth(id)) *
            extent /
            34;
        final wrap =
            !standard && keys.length > 5 && span > bounds.maxWidth * 1.12;
        if (!wrap) {
          final cut = split < 0 ? keys.length : split;
          return line(
            group(keys.take(cut)),
            group(keys.skip(cut)),
            marker: divider,
          );
        }
        // An explicit spacer separates the two rows. Without it keep both rows
        // on the same edge, and never create an empty second row.
        final hasGroups = split > 0 && split < keys.length;
        final cut = hasGroups ? split : (keys.length / 2).ceil();
        const empty = SizedBox.shrink();
        final first = group(keys.take(cut));
        final last = group(keys.skip(cut));
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (split == 0)
              line(empty, first, marker: divider)
            else
              line(first, hasGroups ? divider ?? empty : empty),
            if (hasGroups || split == 0)
              line(empty, last)
            else
              line(last, divider ?? empty),
          ],
        );
      },
    );
  }
}
