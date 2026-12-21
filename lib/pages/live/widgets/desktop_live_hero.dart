import 'dart:async';
import 'dart:math' as math;

import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/user.dart';
import 'package:ex_piliplus/models_new/live/live_feed_index/card_data_list_item.dart';
import 'package:ex_piliplus/pages/live/desktop_live_preview.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/request_utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

class DesktopLiveHero extends StatefulWidget {
  const DesktopLiveHero({
    super.key,
    required this.rooms,
    required this.scrollController,
  });
  final List<CardLiveItem> rooms;
  final ScrollController scrollController;
  @override
  State<DesktopLiveHero> createState() => _DesktopLiveHeroState();
}

class _DesktopLiveHeroState extends State<DesktopLiveHero> {
  final _relations = <(int?, int), bool>{};
  int index = 0;
  bool hover = false,
      focused = false,
      muted = true,
      playing = false,
      inView = true;
  double height = 0;
  Timer? timer;
  int get count => math.min(widget.rooms.length, 5);
  bool get active =>
      inView &&
      TickerMode.valuesOf(context).enabled &&
      ModalRoute.isCurrentOf(context) != false;

  @override
  void initState() {
    super.initState();
    widget.scrollController.addListener(_scroll);
  }

  void _checkVisibilityAfterLayout() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scroll();
    });
  }

  void _scroll() {
    final s = widget.scrollController;
    final v = s.positions.length == 1 && s.offset < height;
    if (inView != v) {
      setState(() {
        inView = v;
        muted = true;
      });
      _schedule();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _schedule();
  }

  @override
  void didUpdateWidget(DesktopLiveHero old) {
    super.didUpdateWidget(old);
    if (old.scrollController != widget.scrollController) {
      old.scrollController.removeListener(_scroll);
      widget.scrollController.addListener(_scroll);
      _checkVisibilityAfterLayout();
    }
    _relations.removeWhere(
      (key, _) =>
          key.$1 != Accounts.main.mid ||
          !widget.rooms.take(5).any((e) => e.uid == key.$2),
    );
    if (index >= count ||
        old.rooms.elementAtOrNull(index)?.roomid !=
            widget.rooms.elementAtOrNull(index)?.roomid) {
      index = 0;
      muted = true;
      playing = false;
    }
    _schedule();
  }

  void _schedule() {
    timer?.cancel();
    if (count < 2 ||
        hover ||
        focused ||
        !active ||
        DesktopMotion.reduced(context)) {
      return;
    }
    timer = Timer(const Duration(seconds: 12), () {
      if (mounted) _step(1);
    });
  }

  void _step(int n) {
    if (count < 2) return;
    setState(() {
      index = (index + n) % count;
      muted = true;
      playing = false;
    });
    _schedule();
  }

  @override
  void dispose() {
    timer?.cancel();
    widget.scrollController.removeListener(_scroll);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (count == 0) return const SizedBox.shrink();
    final r = widget.rooms[index];
    final id = r.roomid;
    if (id == null) return const SizedBox.shrink();
    final visible = active;
    final reduced = DesktopMotion.reduced(context);
    final l = context.l10n;
    final en = Localizations.localeOf(context).languageCode == 'en';
    final bg = ColorScheme.of(context).surface;
    void open() => PageUtils.toLiveRoom(id);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _step(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _step(1),
      },
      child: Focus(
        onFocusChange: (v) {
          focused = v;
          _schedule();
        },
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) {
            setState(() => hover = true);
            _schedule();
          },
          onExit: (_) {
            setState(() {
              hover = false;
              muted = true;
            });
            _schedule();
          },
          child: GestureDetector(
            onTap: open,
            child: LayoutBuilder(
              builder: (context, c) {
                final w = c.maxWidth;
                final compact = w < 650;
                final h = (w * .34).clamp(305.0, 515.0);
                if (height != h) {
                  height = h;
                  _checkVisibilityAfterLayout();
                }
                final x = (w * .045).clamp(16.0, 80.0);
                final iw = math.min(w, h * 2.12);
                const shade = Color(0xff10121b);
                final cover = (r.cover?.isNotEmpty ?? false)
                    ? r.cover
                    : r.systemCover;
                return SizedBox(
                  height: h,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const ColoredBox(color: shade),
                      Align(
                        alignment: Alignment.centerRight,
                        child: SizedBox(
                          width: iw,
                          height: h,
                          child: ClipRect(
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                AnimatedBuilder(
                                  animation: widget.scrollController,
                                  builder: (ctx, child) {
                                    final s = widget.scrollController;
                                    final dy =
                                        reduced || s.positions.length != 1
                                        ? 0.0
                                        : s.offset.clamp(0.0, h) * .15;
                                    return Transform.translate(
                                      offset: Offset(0, dy),
                                      child: child,
                                    );
                                  },
                                  child: AnimatedSwitcher(
                                    duration: DesktopMotion.durationOf(
                                      context,
                                      const Duration(milliseconds: 300),
                                    ),
                                    child: NetworkImgLayer(
                                      key: ValueKey(cover),
                                      src: cover,
                                      width: iw,
                                      height: h,
                                      quality: 100,
                                      cacheWidth: true,
                                      borderRadius: BorderRadius.zero,
                                      getPlaceHolder: () =>
                                          const SizedBox.expand(),
                                    ),
                                  ),
                                ),
                                IgnorePointer(
                                  child: DesktopLivePreview(
                                    roomId: id,
                                    hovered: hover,
                                    visible: visible,
                                    muted: muted,
                                    onPlaying: (value) {
                                      if (mounted &&
                                          widget.rooms
                                                  .elementAtOrNull(index)
                                                  ?.roomid ==
                                              id &&
                                          playing != value) {
                                        setState(() {
                                          playing = value;
                                          if (!value) muted = true;
                                        });
                                      }
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              shade,
                              shade,
                              shade.withValues(alpha: .72),
                              shade.withValues(alpha: compact ? .26 : 0),
                            ],
                            stops: [
                              0,
                              1 - iw / w,
                              1 - .64 * iw / w,
                              1 - .1 * iw / w,
                            ],
                          ),
                        ),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              const Color(0x22000000),
                              const Color(0x88000000),
                              bg,
                            ],
                            stops: const [0, .5, .82, 1],
                          ),
                        ),
                      ),
                      Positioned(
                        left: x,
                        top: 0,
                        bottom: compact ? 47 : 22,
                        width: compact ? w - 2 * x : w * .49,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: SizedBox(
                              width: math.max(
                                310,
                                compact ? w - 2 * x : w * .49,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: Color(0xffed3658),
                                          borderRadius: BorderRadius.all(
                                            Radius.circular(5),
                                          ),
                                        ),
                                        child: Padding(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 4,
                                          ),
                                          child: Text(
                                            '●  LIVE',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w800,
                                              fontSize: 12,
                                              letterSpacing: .8,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          [r.areaName, r.watchedShow?.textLarge]
                                              .whereType<String>()
                                              .where((e) => e.isNotEmpty)
                                              .join('   ·   '),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  SizedBox(height: compact ? 12 : 20),
                                  Text(
                                    r.title ?? r.uname ?? '',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: (w * .032).clamp(24.0, 48.0),
                                      fontWeight: FontWeight.w800,
                                      height: 1.18,
                                      shadows: const [
                                        Shadow(
                                          color: Colors.black38,
                                          blurRadius: 10,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  Row(
                                    children: [
                                      if (r.face?.isNotEmpty ?? false) ...[
                                        ClipOval(
                                          child: NetworkImgLayer(
                                            src: r.face,
                                            width: 29,
                                            height: 29,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                      ],
                                      Expanded(
                                        child: Text(
                                          r.uname ?? '',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            color: Colors.white,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  SizedBox(height: compact ? 14 : 26),
                                  Row(
                                    children: [
                                      FilledButton.icon(
                                        style: FilledButton.styleFrom(
                                          backgroundColor: Colors.white,
                                          foregroundColor: Colors.black,
                                          minimumSize: const Size(0, 44),
                                        ),
                                        onPressed: open,
                                        icon: const Icon(
                                          Icons.play_arrow_rounded,
                                          size: 25,
                                        ),
                                        label: Text(
                                          en ? 'Watch live' : '进入直播间',
                                        ),
                                      ),
                                      if ((r.uid ?? 0) > 0 &&
                                          r.uid != Accounts.main.mid) ...[
                                        const SizedBox(width: 10),
                                        Flexible(
                                          child: _Follow(
                                            key: ValueKey((
                                              Accounts.main.mid,
                                              r.uid,
                                            )),
                                            uid: r.uid!,
                                            cache: _relations,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: x,
                        bottom: compact ? 22 : h * .13,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (playing)
                              IconButton.filledTonal(
                                tooltip: l.desktopShortcutMute,
                                onPressed: () => setState(() => muted = !muted),
                                icon: Icon(
                                  muted
                                      ? Icons.volume_off_rounded
                                      : Icons.volume_up_rounded,
                                ),
                              ),
                            if (count > 1) ...[
                              IconButton.filledTonal(
                                tooltip: l.commonPrevious,
                                onPressed: () => _step(-1),
                                icon: const Icon(Icons.chevron_left_rounded),
                              ),
                              for (var i = 0; i < count; i++)
                                AnimatedContainer(
                                  duration: DesktopMotion.durationOf(
                                    context,
                                    const Duration(milliseconds: 180),
                                  ),
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 3,
                                  ),
                                  height: 6,
                                  width: i == index ? 20 : 6,
                                  decoration: BoxDecoration(
                                    color: i == index
                                        ? Colors.white
                                        : Colors.white54,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              IconButton.filledTonal(
                                tooltip: l.commonNext,
                                onPressed: () => _step(1),
                                icon: const Icon(Icons.chevron_right_rounded),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Follow extends StatefulWidget {
  const _Follow({super.key, required this.uid, required this.cache});
  final Map<(int?, int), bool> cache;
  final int uid;
  @override
  State<_Follow> createState() => _FollowState();
}

class _FollowState extends State<_Follow> {
  bool busy = false, following = false;
  bool blocked = false;
  @override
  void initState() {
    super.initState();
    final cached = widget.cache[(Accounts.main.mid, widget.uid)];
    if (cached != null) {
      following = cached;
    } else if (Accounts.main.isLogin) {
      unawaited(_act(readOnly: true));
    }
  }

  Future<void> _act({bool readOnly = false}) async {
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast(context.l10n.accountPleaseSignIn);
      return;
    }
    final account = Accounts.main.mid;
    setState(() => busy = true);
    try {
      final res = await UserHttp.userRelation(widget.uid);
      if (!mounted || account != Accounts.main.mid) return;
      if (res case Success(:final response)) {
        if (response.attribute == 128) {
          setState(() => blocked = true);
          return;
        }
        final existing = (response.attribute ?? 0) > 0;
        widget.cache[(account, widget.uid)] = existing;
        if (readOnly) {
          setState(() => following = existing);
          return;
        }
        if (existing) {
          setState(() => following = true);
          return;
        }
        await RequestUtils.actionRelationMod(
          context: context,
          mid: widget.uid,
          isFollow: false,
          afterMod: (a) {
            if (mounted && account == Accounts.main.mid) {
              widget.cache[(account, widget.uid)] = a > 0;
              setState(() => following = a > 0);
            }
          },
        );
      } else {
        if (!readOnly) res.toast();
      }
    } catch (_) {
      if (!readOnly && mounted) {
        SmartDialog.showToast(
          Localizations.localeOf(context).languageCode == "en"
              ? "Unable to follow"
              : "关注失败，请重试",
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => blocked
      ? const SizedBox.shrink()
      : FilledButton.tonalIcon(
          onPressed: busy || following ? null : _act,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white24,
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 44),
          ),
          icon: Icon(following ? Icons.check : Icons.add),
          label: Text(
            following
                ? context.l10n.followActionFollowing
                : context.l10n.followActionFollow,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        );
}
