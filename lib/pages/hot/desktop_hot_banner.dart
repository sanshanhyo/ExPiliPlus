import 'dart:math' as math;

import 'package:ex_piliplus/common/widgets/desktop_hero_background.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/models/model_hot_video_item.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class DesktopHotBanner extends StatefulWidget {
  const DesktopHotBanner({
    super.key,
    required this.items,
    required this.onPlay,
  });
  static double heightFor(double width) => (width * .292).clamp(268.0, 432.0);

  final List<HotVideoItemModel> items;
  final ValueChanged<HotVideoItemModel> onPlay;

  @override
  State<DesktopHotBanner> createState() => _DesktopHotBannerState();
}

class _DesktopHotBannerState extends State<DesktopHotBanner> {
  int _index = 0;
  int get _count => math.min(widget.items.length, 5);

  @override
  void didUpdateWidget(DesktopHotBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_index >= _count ||
        oldWidget.items.firstOrNull?.aid != widget.items.firstOrNull?.aid) {
      _index = 0;
    }
  }

  void _step(int direction) =>
      setState(() => _index = (_index + direction) % _count);

  @override
  Widget build(BuildContext context) {
    if (_count == 0) return const SliverToBoxAdapter();
    final item = widget.items[_index];
    return DesktopHeroBackground.responsive(
      builder: (context, width) {
        final compact = width < 640;
        final height = DesktopHotBanner.heightFor(width);
        final inset = (width * .037).clamp(16.0, 60.0);
        final scheme = ColorScheme.of(context);
        final tint = Color.alphaBlend(
          scheme.primary.withValues(alpha: .17),
          const Color(0xff101116),
        );
        final imageWidth = math.min(width, height * 2.23);
        return DesktopHeroBackground(
          height: height,
          radius: BorderRadius.circular(18),
          fadeColor: const Color(0x50000000),
          image: ColoredBox(
            color: tint,
            child: Align(
              alignment: Alignment.centerRight,
              child: AnimatedSwitcher(
                duration: DesktopMotion.durationOf(context),
                child: NetworkImgLayer(
                  key: ValueKey(item.cover),
                  src: item.cover,
                  width: imageWidth,
                  height: height,
                  quality: 100,
                  cacheWidth: true,
                  desktopMotion: true,
                  borderRadius: BorderRadius.zero,
                  getPlaceHolder: () => const SizedBox.expand(),
                ),
              ),
            ),
          ),
          foreground: CallbackShortcuts(
            bindings: {
              if (_count > 1) ...{
                const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                    _step(-1),
                const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                    _step(1),
              },
            },
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => widget.onPlay(item),
                child: Container(
                  height: height,
                  padding: EdgeInsets.symmetric(
                    horizontal: inset,
                    vertical: height * .09,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        tint,
                        tint.withValues(alpha: .93),
                        tint.withValues(alpha: compact ? .55 : 0),
                      ],
                      stops: [
                        0,
                        math.max(1 - imageWidth / width, compact ? .14 : .29),
                        compact
                            ? 1
                            : math.max(.68, 1 - imageWidth / width * .55),
                      ],
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: SizedBox(
                          width: compact ? width : width * .425,
                          child: FittedBox(
                            alignment: Alignment.centerLeft,
                            fit: BoxFit.scaleDown,
                            child: SizedBox(
                              width: compact ? width - inset * 2 : width * .425,
                              child: _details(context, item, width),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: FilledButton.icon(
                              key: const ValueKey('hot-play'),
                              onPressed: () => widget.onPlay(item),
                              style: FilledButton.styleFrom(
                                backgroundColor: scheme.primary,
                                foregroundColor: scheme.onPrimary,
                                padding: EdgeInsets.symmetric(
                                  horizontal: compact ? 12 : 22,
                                ),
                                minimumSize: const Size(40, 42),
                              ),
                              icon: const Icon(
                                Icons.play_arrow_rounded,
                                size: 24,
                              ),
                              label: Text(
                                width < 390
                                    ? context.l10n.playerPlay
                                    : context.l10n.videoPlayNow,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          if (_count > 1) ...[
                            const SizedBox(width: 8),
                            _controls(context, width),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _details(BuildContext context, HotVideoItemModel item, double width) {
    final locale = Localizations.localeOf(context);
    final label = switch (locale.languageCode) {
      'zh'
          when locale.scriptCode == 'Hant' ||
              locale.countryCode == 'TW' ||
              locale.countryCode == 'HK' =>
        '熱門精選',
      'zh' => '热门精选',
      'en' => 'Trending picks',
      _ => context.l10n.navigationTrending,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.local_fire_department_rounded,
              size: 19,
              color: Color(0xffffae98),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                color: Color(0xffffc3b5),
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          item.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: (width * .027).clamp(22.0, 40.0),
            color: Colors.white,
            height: 1.28,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 14),
        DefaultTextStyle(
          style: const TextStyle(color: Colors.white70, fontSize: 14),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  item.owner.name ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (item.stat.view case final views?) ...[
                const SizedBox(width: 16),
                const Icon(
                  Icons.play_circle_outline_rounded,
                  size: 16,
                  color: Colors.white70,
                ),
                const SizedBox(width: 5),
                Text(NumUtils.numFormat(views)),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _controls(BuildContext context, double width) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: const ValueKey('hot-prev'),
            tooltip: context.l10n.commonPrevious,
            onPressed: () => _step(-1),
            color: Colors.white,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          if (width >= 310)
            Text(
              '${_index + 1} / $_count',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          IconButton(
            key: const ValueKey('hot-next'),
            tooltip: context.l10n.commonNext,
            onPressed: () => _step(1),
            color: Colors.white,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}
