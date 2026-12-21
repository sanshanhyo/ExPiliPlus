import 'dart:async';
import 'dart:math' as math;

import 'package:ex_piliplus/common/widgets/desktop_hero_background.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/http/api.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/http/video.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_index_result/list.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Only retain the artwork and short copy, never the full episode list.
class PgcSpotlight {
  const PgcSpotlight({
    this.image,
    this.description,
    this.tags = const [],
    this.followed,
    this.loggedIn = false,
  });
  final String? image;
  final String? description;
  final List<String> tags;
  final bool? followed;
  final bool loggedIn;

  factory PgcSpotlight.fromJson(Map json) {
    final episodes = json['episodes'];
    final stills = [
      json['bkg_cover'],
      if (episodes is List)
        ...episodes.whereType<Map>().take(3).map((e) => e['cover']),
    ];
    final url = stills
        .whereType<String>()
        .map((s) => s.trim())
        .firstWhere(
          (s) =>
              s.startsWith('https://') ||
              s.startsWith('http://') ||
              s.startsWith('//'),
          orElse: () => '',
        );
    final status = json['user_status'] as Map?;
    final rating = (json['rating'] as Map?)?['score'];
    final styles = json['styles'];
    return PgcSpotlight(
      image: url.isEmpty
          ? null
          : url.startsWith('//')
          ? 'https:$url'
          : url.replaceFirst('http://', 'https://'),
      description: (json['evaluate'] as String?)
          ?.replaceAll(RegExp(r'\s+'), ' ')
          .trim(),
      tags: [
        if (rating is num && rating > 0) '★ $rating',
        if (styles is List) ...styles.whereType<String>().take(2),
      ],
      loggedIn: status?['login'] == 1,
      followed: status?['follow'] == null ? null : status?['follow'] == 1,
    );
  }

  static Future<PgcSpotlight> load(int id) async {
    try {
      final res = await Request().get(
        Api.pgcInfo,
        queryParameters: {'season_id': id},
      );
      if (res.data['code'] == 0 && res.data['result'] is Map) {
        final data = res.data['result'] as Map;
        return PgcSpotlight.fromJson(data);
      }
    } catch (_) {
      // The catalog is still usable without the optional season artwork.
    }
    return const PgcSpotlight();
  }
}

class DesktopPgcHero extends StatefulWidget {
  const DesktopPgcHero({
    super.key,
    required this.items,
    required this.isBangumi,
    required this.scrollController,
    this.onFollowChanged,
  });
  final List<PgcIndexItem> items;
  final bool isBangumi;
  final ScrollController scrollController;
  final VoidCallback? onFollowChanged;

  @override
  State<DesktopPgcHero> createState() => _DesktopPgcHeroState();
}

class _DesktopPgcHeroState extends State<DesktopPgcHero> {
  final _details = <int, Future<PgcSpotlight>>{};
  final _added = <int>{};
  final _pending = <int>{};
  int _index = 0;
  bool _hover = false, _focused = false;
  Timer? _timer;
  double _height = 0;
  List<PgcIndexItem> get _items =>
      widget.items.where((e) => (e.seasonId ?? 0) > 0).take(5).toList();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _schedule();
  }

  @override
  void didUpdateWidget(DesktopPgcHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.firstOrNull?.seasonId !=
            widget.items.firstOrNull?.seasonId ||
        _index >= _items.length) {
      _index = 0;
    }
    if (!identical(oldWidget.items, widget.items)) {
      _details.clear();
      _added.clear();
    }
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    if (_hover ||
        _focused ||
        _items.length < 2 ||
        DesktopMotion.reduced(context) ||
        !TickerMode.valuesOf(context).enabled) {
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 9), (_) {
      final scroll = widget.scrollController;
      if (scroll.positions.length != 1 ||
          scroll.offset >= _height ||
          scroll.position.isScrollingNotifier.value ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      _step(1);
    });
  }

  void _step(int delta) {
    final count = _items.length;
    if (count > 1) setState(() => _index = (_index + delta) % count);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _add(int id, PgcSpotlight info) async {
    if (!info.loggedIn) {
      SmartDialog.showToast(context.l10n.accountPleaseSignIn);
      return;
    }
    if (!_pending.add(id)) return;
    setState(() {});
    try {
      final result = await VideoHttp.pgcAdd(seasonId: id);
      if (!mounted) return;
      if (result.isSuccess) {
        _added.add(id);
        SmartDialog.showToast(result.data);
        widget.onFollowChanged?.call();
      } else {
        result.toast();
      }
    } catch (e) {
      if (mounted) SmartDialog.showToast(e.toString());
    } finally {
      if (mounted) setState(() => _pending.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items.isEmpty) return const SliverToBoxAdapter();
    final item = items[_index % items.length];
    final id = item.seasonId!;
    return FutureBuilder<PgcSpotlight>(
      future: _details.putIfAbsent(id, () => PgcSpotlight.load(id)),
      builder: (context, snapshot) => DesktopHeroBackground.responsive(
        builder: (context, w) {
          final info = snapshot.connectionState == ConnectionState.done
              ? snapshot.data ?? const PgcSpotlight()
              : const PgcSpotlight();
          final compact = w < 660;
          final h = _height = (w * .365).clamp(310.0, 535.0);
          final inset = (w * .045).clamp(18.0, 78.0);
          final scheme = ColorScheme.of(context);
          final shade = Color.alphaBlend(
            scheme.primary.withValues(alpha: .095),
            const Color(0xff070a10),
          );
          final landscape = info.image != null;
          final iw = landscape ? math.min(w, h * 2.32) : math.min(w, h * .75);
          final labels = [
            ...info.tags,
            item.indexShow,
            item.badge,
          ].whereType<String>().where((e) => e.isNotEmpty).join('   ·   ');
          final added = info.followed == true || _added.contains(id);
          final follow = widget.isBangumi
              ? context.l10n.videoFollowAnime
              : context.l10n.videoFollowSeries;
          void play() => PageUtils.viewPgc(seasonId: id);
          return DesktopHeroBackground(
            height: h,
            image: ColoredBox(
              color: shade,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: AnimatedSwitcher(
                      duration: DesktopMotion.durationOf(
                        context,
                        const Duration(milliseconds: 450),
                      ),
                      child: NetworkImgLayer(
                        key: ValueKey(info.image ?? item.cover),
                        src: info.image ?? item.cover,
                        width: iw,
                        height: h,
                        quality: 100,
                        cacheWidth: true,
                        borderRadius: BorderRadius.zero,
                        desktopMotion: true,
                        getPlaceHolder: () => const SizedBox.expand(),
                      ),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          shade,
                          shade.withValues(alpha: .99),
                          shade.withValues(alpha: .73),
                          shade.withValues(alpha: compact ? .3 : 0),
                        ],
                        stops: [
                          0,
                          1 - iw / w,
                          math.max(1 - iw / w * .72, .31),
                          math.max(1 - iw / w * .15, .79),
                        ],
                      ),
                    ),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Color(0x10000000),
                          Color(0x95000000),
                        ],
                        stops: [0, .45, 1],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            foreground: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                    _step(-1),
                const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                    _step(1),
              },
              child: Focus(
                onFocusChange: (value) {
                  _focused = value;
                  _schedule();
                },
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  onEnter: (_) {
                    _hover = true;
                    _schedule();
                  },
                  onExit: (_) {
                    _hover = false;
                    _schedule();
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: play,
                    child: SizedBox(
                      height: h,
                      child: Stack(
                        children: [
                          Positioned(
                            left: inset,
                            width: compact
                                ? w - inset * 2
                                : math.min(w * .48, 660),
                            top: h * .09,
                            bottom: h * .19,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Flexible(
                                  child: Text(
                                    item.title ?? '',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: (w * .039).clamp(27, 59),
                                      fontWeight: FontWeight.w800,
                                      height: 1.12,
                                      letterSpacing: -.8,
                                    ),
                                  ),
                                ),
                                if (labels.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 13),
                                    child: Text(
                                      labels,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                if (!compact &&
                                    h >= 355 &&
                                    info.description?.isNotEmpty == true)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 11),
                                    child: Text(
                                      info.description!,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Color(0xffe0e1e4),
                                        fontSize: 15,
                                        height: 1.48,
                                      ),
                                    ),
                                  ),
                                SizedBox(height: compact ? 17 : 23),
                                Row(
                                  children: [
                                    Flexible(
                                      child: FilledButton.icon(
                                        style: FilledButton.styleFrom(
                                          backgroundColor: Colors.white,
                                          foregroundColor: Colors.black,
                                          minimumSize: const Size(124, 45),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              11,
                                            ),
                                          ),
                                        ),
                                        onPressed: play,
                                        icon: const Icon(
                                          Icons.play_arrow_rounded,
                                          size: 25,
                                        ),
                                        label: Text(
                                          context.l10n.videoPlayNow,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (info.followed != null) ...[
                                      const SizedBox(width: 12),
                                      IconButton.filled(
                                        tooltip: added
                                            ? context.l10n
                                                  .videoAlreadyFollowing(follow)
                                            : follow,
                                        style: IconButton.styleFrom(
                                          backgroundColor: Colors.white24,
                                          foregroundColor: Colors.white,
                                          disabledForegroundColor: Colors.white,
                                          disabledBackgroundColor:
                                              Colors.white24,
                                          fixedSize: const Size.square(44),
                                        ),
                                        onPressed:
                                            added || _pending.contains(id)
                                            ? null
                                            : () => _add(id, info),
                                        icon: Icon(
                                          added
                                              ? Icons.check_rounded
                                              : Icons.add_rounded,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (items.length > 1)
                            Positioned(
                              right: inset,
                              bottom: h * .102,
                              child: Row(
                                children: [
                                  IconButton(
                                    tooltip: context.l10n.commonPrevious,
                                    onPressed: () => _step(-1),
                                    icon: const Icon(
                                      Icons.chevron_left_rounded,
                                      color: Colors.white,
                                    ),
                                  ),
                                  for (int i = 0; i < items.length; i++)
                                    GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => _step(i - _index),
                                      child: SizedBox(
                                        width: 19,
                                        height: 36,
                                        child: Center(
                                          child: AnimatedContainer(
                                            duration: DesktopMotion.durationOf(
                                              context,
                                            ),
                                            width: i == _index ? 16 : 6,
                                            height: 6,
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                              color: i == _index
                                                  ? Colors.white
                                                  : Colors.white54,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  IconButton(
                                    tooltip: context.l10n.commonNext,
                                    onPressed: () => _step(1),
                                    icon: const Icon(
                                      Icons.chevron_right_rounded,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
