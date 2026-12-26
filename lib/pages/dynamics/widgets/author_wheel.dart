import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/models/dynamics/up.dart';
import 'package:ex_piliplus/pages/dynamics/controller.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/author_wheel_motion.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/mobile_feed_header.dart';
import 'package:ex_piliplus/pages/main/widgets/mobile_edge_zones.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';

typedef WheelData = ({List<UpItem> authors, Set<int> live, int selected});

class AuthorWheel extends StatefulWidget {
  const AuthorWheel({
    super.key,
    required this.child,
    required this.data,
    required this.select,
    this.pulse,
    this.loadMore,
    this.itemBuilder,
    this.subtitle,
    this.allowStart,
  });
  factory AuthorWheel.forFeed({
    required DynamicsController owner,
    required Widget child,
  }) => AuthorWheel(
    child: child,
    loadMore: () async {
      if (owner.hasMoreAuthors && !owner.isLoading && !owner.isClosed) {
        await owner.onLoadMore();
      }
    },
    data: (context) {
      if (!owner.canUseAuthorWheel) return null;
      final source = owner.loadingState.value.data;
      final authors = feedHeaderAuthors(
        source,
        includeLive: owner.showLiveUp || source.upList?.isNotEmpty != true,
      );
      return (
        authors: [
          UpItem(mid: -1, uname: context.l10n.feedAllUpdates),
          ...authors,
        ],
        live: {
          for (final a in source.liveUsers?.items ?? const <LiveUserItem>[])
            a.mid,
        },
        selected: owner.currentMid,
      );
    },
    select: (item, index) {
      if (item.mid == owner.currentMid) return;
      item.hasUpdate = false;
      owner.onSelectUp(item.mid);
      owner.loadingState.refresh();
      final scroll = owner.scrollController;
      if (scroll.hasClients) {
        final offset =
            ((index - .5) * 47 - scroll.position.viewportDimension / 2).clamp(
              0.0,
              scroll.position.maxScrollExtent,
            );
        final duration = VisualEffects.read(
          scroll.position.context.notificationContext,
        ).duration(190);
        if (duration == Duration.zero) {
          scroll.jumpTo(offset);
        } else {
          scroll.animateTo(
            offset,
            duration: duration,
            curve: Curves.easeOutCubic,
          );
        }
      }
      if (index > 0 &&
          owner.hasMoreAuthors &&
          scroll.hasClients &&
          index * 47 > scroll.position.maxScrollExtent - 200) {
        owner.onLoadMore();
      }
    },
  );
  final Future<void> Function()? loadMore;
  final Widget Function(UpItem item, Color accent)? itemBuilder;
  final String? Function(UpItem item)? subtitle;
  final bool Function(Offset globalPosition)? allowStart;
  final Widget child;
  final WheelData? Function(BuildContext) data;
  final void Function(UpItem, int) select;
  final ValueChanged<WheelPulse>? pulse;
  @override
  State<AuthorWheel> createState() => _AuthorWheelState();
}

class _EdgeDrag extends HorizontalDragGestureRecognizer {
  late bool Function(Offset) shouldTrack;
  @override
  bool isPointerAllowed(PointerEvent event) =>
      super.isPointerAllowed(event) && shouldTrack(event.position);
}

class _AuthorWheelState extends State<AuthorWheel>
    with TickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _offset = ValueNotifier<double>(0);
  Duration _previous = Duration.zero;
  int _requestedCount = 0;

  void _tick(Duration time) {
    final m = motion;
    if (!mounted || !dragging || m == null) {
      _stop();
      return;
    }
    final elapsed = time - _previous;
    _previous = time;
    final before = m.index;
    if (m.advance(elapsed)) {
      _offset.value = m.position;
      if (before != m.index) _animation.value = m.progress;
    }
    _preload(m);
    if (!_canMove(m)) _stop();
  }

  void _stop() {
    if (_ticker.isActive) _ticker.stop();
    _previous = Duration.zero;
  }

  bool _canMove(AuthorWheelMotion m) =>
      m.active && !m.cancelling && m.speed != 0 && m.count > 1;
  void _syncTicker(AuthorWheelMotion m) {
    if (!_canMove(m)) {
      _stop();
      return;
    }
    if (!_ticker.isActive) _ticker.start();
  }

  Future<void> _preload(AuthorWheelMotion m) async {
    final load = widget.loadMore;
    if (load == null ||
        m.speed <= 0 ||
        m.cancelling ||
        m.count - m.index > 12 ||
        _requestedCount == m.count) {
      return;
    }
    _requestedCount = m.count;
    await load();
    if (!mounted || !dragging || motion != m) return;
    final page = widget.data(context);
    if (page == null) return;
    final existing = data!.authors.map((e) => e.mid).toSet();
    final extra = page.authors.where((e) => existing.add(e.mid)).toList();
    if (extra.isEmpty) return;
    data = (
      authors: [...data!.authors, ...extra],
      live: page.live,
      selected: data!.selected,
    );
    m.count = data!.authors.length;
    _offset.value = m.position;
    _animation.value = m.progress;
    _syncTicker(m);
  }

  late final _animation = AnimationController(vsync: this);
  AuthorWheelMotion? motion;
  WheelData? data;
  double center = 0;
  bool dragging = false;
  MediaQueryData get media => MediaQueryData.fromView(View.of(context));
  @override
  void dispose() {
    _ticker.dispose();
    _offset.dispose();
    _animation.dispose();
    motion?.dispose();
    super.dispose();
  }

  void _start(Offset at) {
    final view = media;
    final side = MobileEdgeZones.wheelSide(view, at);
    if (side == 0) return;
    final source = widget.data(context);
    if (source == null || source.authors.isEmpty) return;
    _stop();
    _requestedCount = 0;
    data = source;
    final box = context.findRenderObject()! as RenderBox;
    final local = box.globalToLocal(at);
    final safeTop = math.max(
      0.0,
      box.globalToLocal(Offset(0, view.viewPadding.top)).dy,
    );
    final bottom = box.size.height - view.viewPadding.bottom - 70;
    final high = math.max(safeTop + 75, bottom - 115);
    center = (local.dy - 76).clamp(math.min(high, safeTop + 158), high);
    final start = source.authors.indexWhere((e) => e.mid == source.selected);
    motion?.dispose();
    motion = AuthorWheelMotion(
      initialIndex: math.max(0, start),
      count: source.authors.length,
      fromLeft: side < 0,
      origin: at,
      size: view.size,
      padding: view.viewPadding,
      pulse: widget.pulse ?? defaultWheelPulse,
    );
    _offset.value = motion!.position;
    _animation.stop();
    dragging = true;
  }

  void _move(Offset at) {
    final m = motion;
    if (!dragging || m == null) return;
    m.move(at);
    _offset.value = m.position;
    _syncTicker(m);
    _preload(m);
    _animation.value = m.progress;
  }

  void _end(bool cancel) {
    final m = motion;
    if (!dragging || m == null) return;
    dragging = false;
    _stop();
    final selection = m.finish(cancelled: cancel);
    _animation.animateBack(
      0,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : VisualEffects.read(context).duration(170),
      curve: Curves.easeOutCubic,
    );
    if (selection != null) widget.select(data!.authors[selection], selection);
  }

  @override
  Widget build(BuildContext context) {
    final effects = VisualEffects.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        Positioned.fill(
          child: RawGestureDetector(
            behavior: HitTestBehavior.translucent,
            excludeFromSemantics: true,
            gestures: {
              _EdgeDrag: GestureRecognizerFactoryWithHandlers<_EdgeDrag>(
                _EdgeDrag.new,
                (drag) {
                  drag
                    ..shouldTrack = ((position) =>
                        MobileEdgeZones.wheelSide(media, position) != 0 &&
                        (widget.allowStart?.call(position) ?? true))
                    ..dragStartBehavior = DragStartBehavior.down
                    ..onStart = ((d) => _start(d.globalPosition))
                    ..onUpdate = ((d) => _move(d.globalPosition))
                    ..onEnd = ((_) => _end(false))
                    ..onCancel = () => _end(true);
                },
              ),
            },
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _animation,
              builder: (_, _) {
                final m = motion;
                if (m == null || _animation.value == 0) {
                  return const SizedBox.shrink();
                }
                return _Arc(
                  data: data!,
                  itemBuilder: widget.itemBuilder,
                  subtitle: widget.subtitle,
                  motion: m,
                  offset: _offset,
                  progress: _animation.value,
                  center: center,
                  effects: effects,
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _Arc extends StatelessWidget {
  const _Arc({
    required this.data,
    required this.motion,
    required this.itemBuilder,
    required this.subtitle,
    required this.offset,
    required this.progress,
    required this.center,
    required this.effects,
  });
  final String? Function(UpItem item)? subtitle;
  final WheelData data;
  final AuthorWheelMotion motion;
  final Widget Function(UpItem item, Color accent)? itemBuilder;
  final ValueNotifier<double> offset;
  final double progress, center;
  final VisualEffects effects;
  static final _filter = ui.ImageFilter.blur(sigmaX: 15, sigmaY: 15);
  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final left = motion.fromLeft;
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final cancel = motion.cancelling;
    final accent = cancel ? colors.error : colors.primary;
    final focus = motion.slot;
    final item = data.authors[motion.index];
    final detail = cancel ? null : subtitle?.call(item);
    final radius = math.min(4, data.authors.length ~/ 2);

    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = math
            .min(
              1.0,
              math.min(
                constraints.maxWidth / 356,
                (constraints.maxHeight - 60) / 390,
              ),
            )
            .clamp(.52, 1.0);
        final width = 188 * scale;
        final height = 306 * scale;
        final edge = -width * (1 - progress);
        final badgeWidth = math.min(168.0, constraints.maxWidth - width - 10);
        Widget pin(double x, double y, Widget child) => Positioned(
          top: y,
          left: left ? x : null,
          right: left ? null : x,
          child: child,
        );
        Widget avatar(int i) {
          final author = data.authors[motion.indexForSlot(i)];
          final size = 63 * scale;
          final live = data.live.contains(author.mid);
          return Positioned(
            key: ValueKey((i, author.mid)),
            top: height / 2 - size / 2,
            left: left ? 0 : null,
            right: left ? null : 0,
            child: ValueListenableBuilder<double>(
              valueListenable: offset,
              builder: (context, position, child) {
                final delta = i - position;
                final distance = delta.abs();
                final angle = delta * .37;
                final zoom = math.max(0.0, 1 - distance);
                final dx = math.cos(angle) * 142 * scale - size / 2;
                final dy = math.sin(angle) * 142 * scale;
                return Transform.translate(
                  offset: Offset(left ? dx : -dx, dy),
                  child: Transform.scale(
                    scale: (42 + 21 * zoom) / 63,
                    child: Opacity(
                      opacity:
                          (1 - distance * .21).clamp(0.0, 1.0) *
                          (math.min(4.5, data.authors.length / 2 + .5) -
                                  distance)
                              .clamp(0.0, 1.0),
                      child: child,
                    ),
                  ),
                );
              },
              child: Container(
                width: size,
                height: size,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: colors.surfaceContainerHigh,
                  border: Border.all(
                    width: 2,
                    color: i == focus
                        ? accent
                        : live
                        ? const Color(0xffe85c7f)
                        : author.hasUpdate == true
                        ? colors.primary
                        : Colors.transparent,
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  clipBehavior: Clip.none,
                  children: [
                    if (itemBuilder != null)
                      itemBuilder!(author, accent)
                    else if (author.mid < 0 || author.face?.isNotEmpty != true)
                      Center(
                        child: Icon(
                          author.mid < 0
                              ? Icons.dynamic_feed_rounded
                              : Icons.person_outline_rounded,
                          size: size * .52,
                          color: accent,
                        ),
                      )
                    else
                      NetworkImgLayer(
                        width: 54,
                        height: 54,
                        type: .avatar,
                        src: author.face,
                      ),
                    if (live || author.hasUpdate == true)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: CircleAvatar(
                          radius: live ? 8 : 4,
                          backgroundColor: live
                              ? const Color(0xffe85c7f)
                              : colors.primary,
                          child: live
                              ? const Icon(
                                  Icons.graphic_eq_rounded,
                                  size: 12,
                                  color: Colors.white,
                                )
                              : null,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        }

        Widget label(String value, {bool primary = false}) => DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(
              alpha: effects.opacity(.96),
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: accent.withValues(alpha: .35), width: .7),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: primary ? colors.onSurface : accent,
                    fontSize: primary ? 14 : 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (detail != null && detail.isNotEmpty)
                  Text(
                    detail,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
        );
        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            pin(
              edge,
              center - height * .74,
              IgnorePointer(
                child: SizedBox(
                  width: width * 1.46,
                  height: height * 1.48,
                  child: ClipRect(
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (rect) => ui.Gradient.radial(
                        Offset(left ? 0 : rect.width, rect.width),
                        rect.width,
                        const [
                          Colors.white,
                          Color(0xeaffffff),
                          Color(0x88ffffff),
                          Colors.transparent,
                        ],
                        const [0, .39, .62, 1],
                        TileMode.clamp,
                        Matrix4.diagonal3Values(
                          1,
                          rect.height / (2 * rect.width),
                          1,
                        ).storage,
                      ),
                      child: BackdropFilter(
                        enabled: effects.blur,
                        filter: _filter,
                        blendMode: BlendMode.src,
                        child: ColoredBox(
                          color: colors.surfaceContainerHigh.withValues(
                            alpha:
                                effects.opacity(.82) *
                                progress *
                                (cancel ? .55 : 1),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            pin(
              edge,
              center - height / 2,
              AnimatedScale(
                scale: cancel ? .88 : 1,
                duration: effects.duration(130),
                alignment: left ? Alignment.centerLeft : Alignment.centerRight,
                child: AnimatedOpacity(
                  duration: effects.duration(130),
                  opacity: cancel ? .55 : 1,
                  child: SizedBox(
                    width: width,
                    height: height,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        for (int i = focus - radius; i <= focus + radius; i++)
                          if (i != focus) avatar(i),
                        avatar(focus),
                        pin(
                          12,
                          height / 2 - 12,
                          Icon(
                            motion.speed == 0
                                ? Icons.unfold_more_rounded
                                : motion.speed > 0
                                ? (motion.fast
                                      ? Icons.keyboard_double_arrow_up_rounded
                                      : Icons.keyboard_arrow_up_rounded)
                                : (motion.fast
                                      ? Icons.keyboard_double_arrow_down_rounded
                                      : Icons.keyboard_arrow_down_rounded),
                            color: accent,
                            size: 22,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            pin(
              edge + width + 4,
              center - 18,
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: badgeWidth),
                child: label(
                  cancel
                      ? (zh ? '松手取消' : 'Release to cancel')
                      : item.uname ?? 'UID ${item.mid}',
                  primary: !cancel,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
