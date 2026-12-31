import 'package:flutter/foundation.dart' show listEquals;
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
