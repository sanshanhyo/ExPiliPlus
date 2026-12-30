import 'dart:async';

import 'package:flutter/rendering.dart' show RenderAbstractViewport;

import 'package:yuri/common/assets.dart';
import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/desktop_motion.dart';
import 'package:yuri/models/common/image_type.dart';
import 'package:yuri/common/widgets/image/thumbnail_decode.dart';
import 'package:yuri/utils/image_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

class NetworkImgLayer extends StatelessWidget {
  const NetworkImgLayer({
    super.key,
    required this.src,
    required this.width,
    required this.height,
    this.type = .def,
    this.fadeOutDuration = const Duration(milliseconds: 120),
    this.fadeInDuration = const Duration(milliseconds: 120),
    this.desktopMotion = false,
    this.quality = 1,
    this.borderRadius = Style.mdRadius,
    this.getPlaceHolder,
    this.fit = .cover,
    this.alignment = .center,
    this.cacheWidth,
    this.sourceAspectRatio,
  });

  final String? src;
  final double width;
  final double height;
  final ImageType type;
  final Duration fadeOutDuration;
  final Duration fadeInDuration;
  final bool desktopMotion;
  final int quality;
  final BorderRadius borderRadius;
  final ValueGetter<Widget>? getPlaceHolder;
  final BoxFit fit;
  final Alignment alignment;
  final bool? cacheWidth;
  final double? sourceAspectRatio;

  static Color? reduceLuxColor = Pref.reduceLuxColor;
  static bool reduce = false;

  @override
  Widget build(BuildContext context) {
    final isEmote = type == ImageType.emote;
    final isAvatar = type == ImageType.avatar;
    if (src?.isNotEmpty == true) {
      Widget child = _buildImage(context, isEmote: isEmote, isAvatar: isAvatar);
      if (isEmote) {
        return child;
      } else if (isAvatar) {
        return ClipOval(child: child);
      } else {
        return ClipRRect(borderRadius: borderRadius, child: child);
      }
    } else {
      return getPlaceHolder?.call() ??
          _placeholder(context, isEmote: isEmote, isAvatar: isAvatar);
    }
  }

  Widget _buildImage(
    BuildContext context, {
    required bool isEmote,
    required bool isAvatar,
  }) {
    var byWidth = cacheWidth ?? width <= height;
    if (byWidth && (!width.isFinite || width <= 0)) {
      byWidth = false;
    } else if (!byWidth && (!height.isFinite || height <= 0)) {
      byWidth = true;
    }
    final extent = thumbnailDecodeExtent(
      logicalExtent: byWidth ? width : height,
      devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
      byWidth: byWidth,
      avatar: isAvatar,
      sourceAspectRatio: sourceAspectRatio,
    );
    final thumbnail = ImageUtils.thumbnailUrl(src, quality);
    // A failed thumbnail used to display the loading icon indefinitely. Only
    // mounted failed covers pay for a timer; successful images stay stateless.
    Widget load(BuildContext context, int attempt) => CachedNetworkImage(
      gaplessPlayback: true,
      imageUrl: attempt == 2 ? ImageUtils.thumbnailUrl(src, 100) : thumbnail,
      width: width,
      height: height,
      memCacheWidth: byWidth ? extent : null,
      memCacheHeight: byWidth ? null : extent,
      // Only keep the previous physical bucket for the same desktop cover.
      // A larger target always requests a new decode, including on Retina.
      memCacheHeightTolerance:
          desktopMotion &&
              PlatformUtils.isDesktop &&
              isEmote &&
              !byWidth &&
              sourceAspectRatio == Style.aspectRatio16x9 &&
              attempt == 0
          ? 16
          : 0,
      fit: fit,
      alignment: alignment,
      fadeOutDuration: desktopMotion
          ? DesktopMotion.durationOf(context, DesktopMotion.exit)
          : fadeOutDuration,
      fadeInDuration: desktopMotion
          ? DesktopMotion.durationOf(context)
          : fadeInDuration,
      fadeOutCurve: desktopMotion ? DesktopMotion.curve : Curves.easeOut,
      fadeInCurve: desktopMotion ? DesktopMotion.curve : Curves.easeIn,
      filterQuality: FilterQuality.low,
      placeholder: (_, _) =>
          getPlaceHolder?.call() ??
          _placeholder(context, isEmote: isEmote, isAvatar: isAvatar),
      errorBuilder: (context, _, _) {
        final fallback = _placeholder(
          context,
          isEmote: isEmote,
          isAvatar: isAvatar,
        );
        if (!desktopMotion || attempt >= 2) return fallback;
        return _RetryCover(
          key: ValueKey((thumbnail, attempt)),
          delay: Duration(
            milliseconds:
                (attempt == 0 ? 500 : 1800) + thumbnail.hashCode % 450,
          ),
          placeholder: fallback,
          reload: (context) => load(context, attempt + 1),
        );
      },
      colorBlendMode: reduce ? BlendMode.modulate : null,
      color: reduce ? reduceLuxColor : null,
    );
    return load(context, 0);
  }

  Widget _placeholder(
    BuildContext context, {
    required bool isEmote,
    required bool isAvatar,
  }) {
    // These bundled placeholders are only 180/200 px. Share one native
    // decode per asset instead of caching an upscaled copy per window width.
    final asset = isAvatar
        ? const AssetImage(Assets.avatarPlaceHolder)
        : const AssetImage(Assets.loading);
    final background = ColorScheme.of(context).onInverseSurface.withValues(
      alpha: 0.4,
    );
    final content = Image(
      image: asset,
      width: width,
      height: height,
      fit: BoxFit.contain,
      colorBlendMode: reduce ? BlendMode.modulate : null,
      color: reduce ? reduceLuxColor : null,
    );
    final tile = ColoredBox(color: background, child: content);
    if (isEmote) return tile;
    return isAvatar
        ? ClipOval(child: tile)
        : ClipRRect(borderRadius: borderRadius, child: tile);
  }
}

class _RetryCover extends StatefulWidget {
  const _RetryCover({
    required super.key,
    required this.delay,
    required this.placeholder,
    required this.reload,
  });

  final Duration delay;
  final Widget placeholder;
  final WidgetBuilder reload;

  @override
  State<_RetryCover> createState() => _RetryCoverState();
}

class _RetryCoverState extends State<_RetryCover> {
  Timer? _timer;
  ScrollPosition? _position;
  bool _started = false;
  bool _active = false;

  void _detach() {
    _position?.isScrollingNotifier.removeListener(_schedule);
    _position?.removeListener(_onOffset);
  }

  // jumpTo can move a cached tile into view without a scrolling activity.
  void _onOffset() {
    if (_position?.isScrollingNotifier.value == false) _schedule();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _active = TickerMode.valuesOf(context).enabled;
    _detach();
    _position = Scrollable.maybeOf(context)?.position;
    if (!_started) {
      _position?.isScrollingNotifier.addListener(_schedule);
      _position?.addListener(_onOffset);
      _schedule();
    }
  }

  // Cache-extent children are mounted even outside the viewport. Wait until
  // scrolling has settled, then retry only if the cover actually intersects it.
  void _schedule() {
    if (!_active || _started || _position?.isScrollingNotifier.value == true) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    if (_timer?.isActive == true) return;
    _timer = Timer(widget.delay, () {
      if (!mounted || !_active || _started) return;
      final box = context.findRenderObject();
      if (box == null || !box.attached) return;
      final viewport = RenderAbstractViewport.maybeOf(box);
      if (viewport != null) {
        final bounds = MatrixUtils.transformRect(
          box.getTransformTo(viewport),
          box.paintBounds,
        );
        if (!viewport.paintBounds.overlaps(bounds)) return;
      }
      _detach();
      setState(() => _started = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_started) return widget.placeholder;
    // CachedNetworkImage skips its own fade for a synchronously recovered
    // memory image. Keep the original placeholder underneath in either case.
    final recovered = widget.reload(context);
    if (DesktopMotion.reduced(context)) return recovered;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: DesktopMotion.enter,
      curve: DesktopMotion.curve,
      child: recovered,
      builder: (context, progress, child) => Stack(
        fit: StackFit.passthrough,
        children: [
          if (progress < 1) Positioned.fill(child: widget.placeholder),
          Opacity(
            key: const ValueKey('recovered'),
            opacity: progress,
            child: child,
          ),
        ],
      ),
    );
  }
}
