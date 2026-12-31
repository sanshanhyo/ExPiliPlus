import 'package:yuri/pages/main/widgets/mobile_studio_navigation.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/common/widgets/visual_effects.dart';

import 'dart:ui' show ImageFilter;

import 'package:yuri/models/common/nav_bar_config.dart';
import 'package:yuri/pages/main/controller.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class MobileGlassNavigation extends StatelessWidget {
  const MobileGlassNavigation({
    super.key,
    required this.controller,
    this.layout,
  });
  final StudioLayout? layout;

  final MainController controller;

  static final _blur = ImageFilter.blur(sigmaX: 10, sigmaY: 10);
  static const _spacing = 86.0;
  static const _capsuleWidth = 66.0;
  static const _fade = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Colors.transparent, Color(0x40FFFFFF), Colors.white, Colors.white],
    stops: [0, .14, .39, 1],
  );

  Widget _icon(NavigationBarType type, bool selected) {
    if (type == .home) {
      return Icon(selected ? Icons.home_rounded : Icons.home_outlined);
    }
    return Obx(() {
      final count = controller.dynCount.value;
      return Badge(
        isLabelVisible: count > 0 && controller.dynamicBadgeMode != .hidden,
        label: controller.dynamicBadgeMode == .number ? Text('$count') : null,
        child: Icon(
          selected ? Icons.dynamic_feed_rounded : Icons.dynamic_feed_outlined,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final ink = dark ? Colors.white : Colors.black;
    final effects = VisualEffects.of(context);
    final items = controller.navigationBars;
    final surface = theme.scaffoldBackgroundColor;
    // Reuse badge observers and tap targets while the capsule interpolates.
    final icons = [
      for (final type in items) (_icon(type, false), _icon(type, true)),
    ];
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: ClipRect(
              // Feather the filtered backdrop itself, not only its tint.
              child: !effects.blur
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: _fade.begin,
                          end: _fade.end,
                          colors: [
                            for (final color in _fade.colors)
                              surface.withValues(alpha: color.a),
                          ],
                          stops: _fade.stops,
                        ),
                      ),
                    )
                  : ShaderMask(
                      shaderCallback: _fade.createShader,
                      blendMode: BlendMode.dstIn,
                      child: BackdropFilter(
                        blendMode: BlendMode.src,
                        filter: _blur,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                surface.withValues(alpha: effects.opacity(.18)),
                                surface.withValues(
                                  alpha: effects.opacity(dark ? .82 : .87),
                                ),
                                surface.withValues(alpha: effects.opacity(.96)),
                              ],
                              stops: const [0, .46, 1],
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(
            top: 30,
            bottom: (MediaQuery.viewPaddingOf(context).bottom - 7)
                .clamp(8.0, 34.0)
                .toDouble(),
          ),
          child: layout != null
              ? MobileStudioNavigation(
                  controller: controller,
                  layout: layout!,
                  glass: true,
                )
              : RepaintBoundary(
                  child: SizedBox(
                    height: 48,
                    width: _spacing * items.length,
                    child: ListenableBuilder(
                      listenable: controller.phonePages,
                      builder: (context, _) {
                        final progress = controller.phonePages.progress;
                        final index = progress.round();
                        return Stack(
                          alignment: Alignment.center,
                          children: [
                            PositionedDirectional(
                              start: (_spacing - _capsuleWidth) / 2,
                              top: 4,
                              width: _capsuleWidth,
                              height: 40,
                              child: Transform.translate(
                                offset: Offset(
                                  _spacing *
                                      progress *
                                      (Directionality.of(context) ==
                                              TextDirection.rtl
                                          ? -1
                                          : 1),
                                  0,
                                ),
                                child: DecoratedBox(
                                  decoration: ShapeDecoration(
                                    color: ink.withValues(
                                      alpha: dark ? .093 : .065,
                                    ),
                                    shape: const StadiumBorder(),
                                  ),
                                ),
                              ),
                            ),
                            Row(
                              children: [
                                for (var i = 0; i < items.length; i++)
                                  Expanded(
                                    child: Semantics(
                                      selected: i == index,
                                      button: true,
                                      label: items[i].localizedLabel(
                                        context.l10n,
                                      ),
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () => controller.setIndex(i),
                                        child: Center(
                                          child: IconTheme(
                                            data: IconThemeData(
                                              size: 25,
                                              color: ink.withValues(
                                                alpha:
                                                    .96 -
                                                    .43 * (progress - i).abs(),
                                              ),
                                            ),
                                            child: i == index
                                                ? icons[i].$2
                                                : icons[i].$1,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}
