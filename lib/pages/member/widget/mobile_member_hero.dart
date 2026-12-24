import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/pendant_avatar.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/models/common/image_preview_type.dart';
import 'package:ex_piliplus/models_new/space/space/card.dart';
import 'package:ex_piliplus/models_new/space/space/data.dart';
import 'package:ex_piliplus/pages/fan/view.dart';
import 'package:ex_piliplus/pages/follow/view.dart';
import 'package:ex_piliplus/pages/member/controller.dart';
import 'package:ex_piliplus/utils/bili_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/string_ext.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Both the bottom of the header and the tab bar sample one continuous ramp.
/// The smoothstep endpoints keep the join with a flat surface invisible.
LinearGradient mobileMemberGradient(
  Color tint,
  Color surface, {
  double from = 0,
  double to = 1,
}) {
  assert(from >= 0 && from <= to && to <= 1);
  return LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: List.generate(13, (index) {
      final t = index == 12 ? to : from + (to - from) * index / 12;
      if (t == 0) return tint;
      if (t == 1) return surface;
      return Color.lerp(tint, surface, t * t * (3 - 2 * t))!;
    }, growable: false),
  );
}

/// One animated palette for both slivers, including the first frame before
/// artwork is decoded. The content below the profile is never rebuilt by it.
class MobileMemberBackdrop extends StatefulWidget {
  const MobileMemberBackdrop({
    super.key,
    required this.collapse,
    required this.child,
    this.hasTabs = true,
  });

  /// Share the exact animated header colour with non-profile artwork.
  static Color colorOf(BuildContext context) {
    final colors = ColorScheme.of(context);
    return context.dependOnInheritedWidgetOfExactType<_MemberPalette>()?.tint ??
        _profileTint(colors.primary, colors.brightness);
  }

  static void setSeed(BuildContext context, Color seed) {
    context.findAncestorStateOfType<_MobileMemberBackdropState>()?._setTint(
      _profileTint(seed, ColorScheme.of(context).brightness),
    );
  }

  final ValueListenable<double> collapse;
  final bool hasTabs;
  final Widget child;

  @override
  State<MobileMemberBackdrop> createState() => _MobileMemberBackdropState();
}

Color _profileTint(Color seed, Brightness brightness) {
  final tone = HSLColor.fromColor(seed);
  final tint = tone
      .withLightness(brightness == Brightness.dark ? .24 : .33)
      .withSaturation(tone.saturation.clamp(.28, .82))
      .toColor();
  return Color.alphaBlend(
    Colors.black.withValues(
      alpha: (tint.computeLuminance() - .12).clamp(0.0, .42),
    ),
    tint,
  );
}

class _MobileMemberBackdropState extends State<MobileMemberBackdrop> {
  Color? _color;

  void _setTint(Color color) {
    if (mounted && _color != color) setState(() => _color = color);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final tint = _color ?? _profileTint(scheme.primary, scheme.brightness);
    final effects = VisualEffects.of(context);
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: tint),
      duration: effects.lightweight ? Duration.zero : effects.duration(320),
      child: widget.child,
      builder: (_, value, child) => _MemberPalette(
        tint: value ?? tint,
        collapse: widget.collapse,
        hasTabs: widget.hasTabs,
        child: child!,
      ),
    );
  }
}

class _MemberPalette extends InheritedWidget {
  const _MemberPalette({
    required this.tint,
    required this.collapse,
    required this.hasTabs,
    required super.child,
  });
  final Color tint;
  final ValueListenable<double> collapse;
  final bool hasTabs;

  @override
  bool updateShouldNotify(_MemberPalette oldWidget) =>
      oldWidget.tint != tint ||
      oldWidget.collapse != collapse ||
      oldWidget.hasTabs != hasTabs;
}

/// The join advances down the same ramp on both sides while pinning.
/// The final frame is flat surface behind the tabs, even during a fast fling.
class MobileMemberFade extends StatelessWidget {
  const MobileMemberFade({super.key, required this.child}) : _header = false;
  const MobileMemberFade.header({super.key}) : _header = true, child = null;

  final Widget? child;
  final bool _header;

  @override
  Widget build(BuildContext context) {
    final palette = context
        .dependOnInheritedWidgetOfExactType<_MemberPalette>();
    final colors = ColorScheme.of(context);
    final tint =
        palette?.tint ?? _profileTint(colors.primary, colors.brightness);
    Widget paint(double split, Widget? content) => SizedBox(
      width: double.infinity,
      height: _header ? 36 : null,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: mobileMemberGradient(
            tint,
            colors.surface,
            from: _header ? 0 : split,
            to: _header ? split : 1,
          ),
        ),
        child: content,
      ),
    );
    if (palette == null || !palette.hasTabs) return paint(1, child);
    return ValueListenableBuilder<double>(
      valueListenable: palette.collapse,
      child: child,
      builder: (_, pin, content) =>
          paint(.4 + .6 * pin.clamp(0.0, 1.0), content),
    );
  }
}

class _MemberArtwork extends StatelessWidget {
  const _MemberArtwork({required this.builder, required this.child});
  final TransitionBuilder builder;
  final Widget child;
  @override
  Widget build(BuildContext context) => builder(context, child);
}

class MobileMemberHero extends StatefulWidget {
  const MobileMemberHero({
    super.key,
    required this.controller,
    required this.data,
    required this.onMedal,
    this.overscroll,
  });

  final MemberController controller;
  final SpaceData data;
  final VoidCallback onMedal;
  final ValueListenable<double>? overscroll;

  @override
  State<MobileMemberHero> createState() => _MobileMemberHeroState();
}

class _MobileMemberHeroState extends State<MobileMemberHero> {
  Color? _accent;
  Color? _lastTint;
  String? _source;
  bool _expanded = false;
  bool _busy = false;

  MemberController get _controller => widget.controller;

  String get _cover {
    final images = widget.data.images;
    final night = Theme.of(context).brightness == Brightness.dark;
    return [
              images?.collectionTopSimple?.top?.imgUrls?.firstOrNull?.header,
              if (night) images?.nightImgurl,
              images?.imgUrl,
              images?.nightImgurl,
            ]
            .whereType<String>()
            .where((src) => src.trim().isNotEmpty)
            .firstOrNull
            ?.trim()
            .http2https ??
        '';
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateColor();
  }

  @override
  void didUpdateWidget(MobileMemberHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller.mid != oldWidget.controller.mid) _expanded = false;
    _updateColor();
  }

  void _updateColor() {
    final cover = _cover;
    final url = cover.isEmpty ? widget.data.card?.face.http2https ?? '' : cover;
    if (url == _source) return;
    _source = url;
    _accent = null;
    if (url.isNotEmpty) _extractColor(url);
  }

  Future<void> _extractColor(String url) async {
    try {
      final palette = await ColorScheme.fromImageProvider(
        provider: ResizeImage(CachedNetworkImageProvider(url), width: 112),
        dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      );
      if (!mounted || url != _source) return;
      setState(() => _accent = palette.primary);
    } catch (_) {
      // A missing cover should never block the profile or its actions.
    }
  }

  Future<void> _follow() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _controller.onFollow(context);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.data.card;
    if (card == null) return const SizedBox.shrink();
    final scheme = ColorScheme.of(context);
    final effects = VisualEffects.of(context);
    final base = _profileTint(_accent ?? scheme.primary, scheme.brightness);
    if (base != _lastTint) {
      _lastTint = base;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _lastTint == base) {
          context
              .findAncestorStateOfType<_MobileMemberBackdropState>()
              ?._setTint(base);
        }
      });
    }
    final top = MediaQuery.viewPaddingOf(context).top + kToolbarHeight;
    final hasCover = _cover.isNotEmpty;
    final space = hasCover
        ? (MediaQuery.sizeOf(context).width * .21).clamp(56.0, 116.0)
        : 24.0;
    final size = hasCover ? 96.0 : 136.0;
    final sign = card.sign?.trim();
    return _MemberArtwork(
      builder: (context, child) {
        final tint =
            context
                .dependOnInheritedWidgetOfExactType<_MemberPalette>()
                ?.tint ??
            base;
        return Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: -MediaQuery.sizeOf(context).height,
              bottom: 0,
              child: IgnorePointer(child: ColoredBox(color: tint)),
            ),
            if (!hasCover)
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: top + size + space + 50,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        radius: .62,
                        center: const Alignment(0, .18),
                        colors: [
                          Colors.white.withValues(alpha: .17),
                          Colors.white.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (hasCover)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: top + space + size + 15,
                child: _banner(tint, top + space + size + 15),
              ),
            const Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: IgnorePointer(child: MobileMemberFade.header()),
            ),
            child!,
          ],
        );
      },
      child: SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, top + space, 18, 36),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: DefaultTextStyle(
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                height: 1.35,
              ),
              textAlign: TextAlign.center,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _avatar(card, size),
                  const SizedBox(height: 18),
                  _name(card),
                  if (sign != null && sign.isNotEmpty)
                    GestureDetector(
                      onTap: () => setState(() => _expanded = !_expanded),
                      onLongPress: () => Utils.copyText(sign),
                      child: AnimatedSize(
                        duration: effects.duration(210),
                        alignment: Alignment.topCenter,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 7),
                          child: Text(
                            sign,
                            maxLines: _expanded ? null : 2,
                            overflow: _expanded
                                ? TextOverflow.visible
                                : TextOverflow.ellipsis,
                            style: const TextStyle(color: Color(0xEEFFFFFF)),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  _badges(card),
                  if (card.silence == 1) Text(context.l10n.memberAccountBanned),
                  const SizedBox(height: 20),
                  _actions(card, base),
                  const SizedBox(height: 23),
                  _statistics(card, base),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _banner(Color tint, double height) {
    final album = widget.data.images?.collectionTopSimple?.top?.imgUrls;
    final url = _cover;
    final background = GestureDetector(
      onTap: () => PageUtils.imageView(
        imgList: album != null && album.isNotEmpty
            ? [
                for (final image in album)
                  SourceModel(url: image.fullCover.http2https),
              ]
            : [SourceModel(url: url)],
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.cover,
            memCacheWidth:
                (MediaQuery.sizeOf(context).width *
                        MediaQuery.devicePixelRatioOf(context))
                    .round(),
            alignment: Alignment(
              0,
              album?.firstOrNull?.dy.clamp(-1.0, 1.0) ?? 0,
            ),
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
            fadeInDuration: VisualEffects.of(context).duration(180),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black45,
                  Colors.black12,
                  tint.withValues(alpha: .10),
                  tint.withValues(alpha: .24),
                  tint.withValues(alpha: .54),
                  tint.withValues(alpha: .82),
                  tint.withValues(alpha: .96),
                  tint,
                ],
                stops: const [0, .30, .42, .53, .65, .78, .90, 1],
              ),
            ),
          ),
        ],
      ),
    );
    final pull = widget.overscroll;
    if (pull == null) return background;
    return ValueListenableBuilder<double>(
      valueListenable: pull,
      child: background,
      builder: (context, offset, child) => Transform.scale(
        scale: 1 + offset / height,
        alignment: Alignment.bottomCenter,
        child: child,
      ),
    );
  }

  Widget _avatar(SpaceCard card, double size) {
    final face = card.face.http2https;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white38, width: 1.2),
        color: Colors.white12,
        boxShadow: const [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 20,
            offset: Offset(0, 7),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: face.isEmpty
            ? SizedBox.square(
                dimension: size,
                child: Icon(
                  Icons.person_rounded,
                  size: size * .6,
                  color: Colors.white70,
                ),
              )
            : PendantAvatar(
                face,
                size: size,
                pendentOffset: 13,
                pendantImage: card.pendant?.image,
                roomId: widget.data.live?.liveStatus == 1
                    ? widget.data.live?.roomid
                    : null,
                onTap: () =>
                    PageUtils.imageView(imgList: [SourceModel(url: face)]),
              ),
      ),
    );
  }

  Widget _name(SpaceCard card) {
    final verify = card.officialVerify;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: GestureDetector(
            onTap: () => Utils.copyText(card.name ?? ''),
            child: Text(
              card.name ?? '',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 29,
                fontWeight: FontWeight.w700,
                height: 1.18,
              ),
            ),
          ),
        ),
        if ((verify?.type ?? -1) >= 0) ...[
          const SizedBox(width: 6),
          Tooltip(
            message: verify?.desc ?? '',
            child: Icon(
              Icons.verified_rounded,
              size: 21,
              color: verify?.type == 0
                  ? const Color(0xffffd58a)
                  : const Color(0xff8cdeff),
            ),
          ),
        ],
      ],
    );
  }

  Widget _badges(SpaceCard card) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 9,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        GestureDetector(
          onTap: () => Utils.copyText(_controller.mid.toString()),
          child: Text(
            'UID ${_controller.mid}',
            style: const TextStyle(fontSize: 12, color: Colors.white70),
          ),
        ),
        if (card.levelInfo?.currentLevel case final level?)
          BiliUtils.levelPicture(
            level,
            isSeniorMember: card.levelInfo?.identity == 2,
            height: 13,
          ),
        if (card.vip?.status == 1)
          DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xffc44171),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                card.vip?.label?.text ?? context.l10n.accountPremium,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        if (_controller.medal == 1 || card.liveFansWearing != null)
          GestureDetector(
            onTap: widget.onMedal,
            child: Icon(
              Icons.workspace_premium_outlined,
              color: Colors.white,
              size: 20,
              semanticLabel: context.l10n.memberFanMedalWall,
            ),
          ),
      ],
    );
  }

  Widget _actions(SpaceCard card, Color tint) {
    final l = context.l10n;
    final owner = _controller.mid == _controller.account.mid;
    final mid = _controller.mid;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (!owner)
          _action(
            l.settingsUnreadPrivateMessages,
            Icons.mail_outline_rounded,
            tint,
            _controller.account.isLogin
                ? () => Get.toNamed(
                    '/whisperDetail',
                    arguments: {
                      'talkerId': mid,
                      'name': card.name,
                      'face': card.face,
                      'mid': mid,
                      'isLive': widget.data.live?.liveStatus == 1,
                    },
                  )
                : null,
          ),
        Flexible(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Obx(() {
              final relation = _controller.relation.value;
              final (label, icon) = owner
                  ? (l.memberEditProfile, Icons.edit_outlined)
                  : switch (relation) {
                      1 => (
                        l.memberQuietlyFollowing,
                        Icons.visibility_off_outlined,
                      ),
                      2 => (l.memberFollowing, Icons.check_rounded),
                      4 ||
                      6 => (l.memberMutualFollow, Icons.swap_horiz_rounded),
                      -10 => (l.memberSpecialFollow, Icons.star_rounded),
                      128 => (l.memberRemoveFromBlocked, Icons.block),
                      -1 => (l.memberFollow, Icons.block),
                      _ => (l.memberFollow, Icons.add_rounded),
                    };
              return _action(
                label,
                icon,
                tint,
                _busy || (!owner && relation == -1) ? null : _follow,
                main: true,
                solid: owner || relation == 0,
                loading: _busy,
              );
            }),
          ),
        ),
        if (!owner)
          _action(
            l.memberSupport,
            Icons.bolt_rounded,
            tint,
            widget.data.elec == null
                ? null
                : () => Get.toNamed(
                    '/webview',
                    parameters: {
                      'url':
                          'https://member.bilibili.com/mall/upower-pay?mid=$mid&oid=$mid',
                    },
                  ),
          ),
      ],
    );
  }

  Widget _action(
    String label,
    IconData icon,
    Color tint,
    VoidCallback? onTap, {
    bool main = false,
    bool solid = false,
    bool loading = false,
  }) {
    final color = solid
        ? tint
        : (onTap != null || loading ? Colors.white : Colors.white38);
    final duration = VisualEffects.of(context).duration(200);
    return Tooltip(
      message: label,
      child: AnimatedContainer(
        duration: duration,
        width: main ? 70 : 48,
        height: main ? 70 : 48,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: solid
              ? Colors.white
              : (onTap == null
                    ? Colors.white10
                    : Colors.white.withValues(alpha: .16)),
          border: Border.all(color: Colors.white24, width: .8),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Center(
              child: AnimatedSwitcher(
                duration: duration,
                transitionBuilder: (child, animation) => ScaleTransition(
                  scale: animation,
                  child: FadeTransition(opacity: animation, child: child),
                ),
                child: loading
                    ? GlassMotion.ring(size: 26, color: color)
                    : Icon(
                        icon,
                        key: ValueKey(icon),
                        size: main ? 36 : 24,
                        color: color,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _statistics(SpaceCard card, Color tint) {
    final l = context.l10n;
    Widget stat(int? value, String label, [VoidCallback? onTap]) {
      void exact() {
        if (value != null) SmartDialog.showToast('$label $value');
      }

      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap ?? exact,
          onLongPress: exact,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 3),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value == null ? '—' : NumUtils.numFormat(value),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xe6ffffff),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final effects = VisualEffects.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(23),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(Colors.white.withValues(alpha: .16), tint),
            Color.alphaBlend(
              Colors.white.withValues(alpha: .06),
              tint,
            ).withValues(alpha: effects.opacity(.91)),
          ],
        ),
        border: Border.all(color: Colors.white24, width: .8),
      ),
      child: Row(
        children: [
          stat(
            card.attention,
            l.mineFollowing,
            () => FollowPage.toFollowPage(
              mid: _controller.mid,
              name: card.name,
              following: card.attention,
              followers: card.fans,
            ),
          ),
          stat(
            card.fans,
            l.mineFollowers,
            () => FansPage.toFansPage(
              mid: _controller.mid,
              name: card.name,
              following: card.attention,
              followers: card.fans,
            ),
          ),
          stat(card.likes?.likeNum, l.memberLikesReceived),
        ],
      ),
    );
  }
}
