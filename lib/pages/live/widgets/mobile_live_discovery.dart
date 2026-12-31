import 'package:yuri/services/lua/lua_video_hooks.dart' show LuaContentBadge;
import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/glass_motion.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/media_library.dart';
import 'package:yuri/common/widgets/visual_effects.dart';
import 'package:yuri/pages/member/widget/mobile_member_shell.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/grid.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

PreferredSizeWidget liveBrowseBar({
  required Widget title,
  List<Widget>? actions,
  bool automaticallyImplyLeading = true,
}) => PlatformUtils.isMobile
    ? LibraryAppBar(title: title, actions: actions)
    : AppBar(
        title: title,
        actions: actions,
        automaticallyImplyLeading: automaticallyImplyLeading,
      );

TabBar liveCategories(
  BuildContext context, {
  required TabController? controller,
  required List<Widget> tabs,
  ValueChanged<int>? onTap,
  bool scroll = true,
}) {
  if (!PlatformUtils.isMobile) {
    return TabBar(
      controller: controller,
      tabs: tabs,
      onTap: onTap,
      isScrollable: scroll,
      tabAlignment: scroll ? TabAlignment.start : TabAlignment.fill,
    );
  }
  final colors = ColorScheme.of(context);
  final effects = VisualEffects.of(context);
  return TabBar(
    controller: controller,
    isScrollable: scroll,
    tabAlignment: scroll ? TabAlignment.start : TabAlignment.fill,
    dividerHeight: 0,
    labelColor: colors.onSurface,
    unselectedLabelColor: colors.onSurfaceVariant,
    labelStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
    unselectedLabelStyle: const TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w500,
    ),
    labelPadding: const EdgeInsets.symmetric(horizontal: 15),
    indicatorSize: TabBarIndicatorSize.tab,
    indicatorAnimation: effects.reduced
        ? TabIndicatorAnimation.linear
        : TabIndicatorAnimation.elastic,
    indicator: MobileProfileIndicator(
      const AlwaysStoppedAnimation<double>(1),
      colors.onSurface,
      !effects.blur || MediaQuery.highContrastOf(context),
    ),
    onTap: onTap,
    tabs: tabs,
  );
}

SliverGridDelegateWithExtentAndRatio liveRoomGrid(
  BuildContext context, {
  double desktopCaption = 90,
}) {
  final scaler = MediaQuery.textScalerOf(context);
  return SliverGridDelegateWithExtentAndRatio(
    mainAxisSpacing: PlatformUtils.isMobile ? 12 : Style.cardSpace,
    crossAxisSpacing: PlatformUtils.isMobile ? 10 : Style.cardSpace,
    maxCrossAxisExtent: Grid.smallCardWidth,
    childAspectRatio: Style.aspectRatio,
    mainAxisExtent: PlatformUtils.isMobile
        ? mobileLiveCaptionHeight(scaler)
        : scaler.scale(desktopCaption),
  );
}

double mobileLiveCaptionHeight(TextScaler scaler) =>
    14 +
    2 * (scaler.scale(14) * 1.3).ceil() +
    (scaler.scale(12) * 1.2).ceil().clamp(28, double.infinity).toDouble();

class MobileLiveTile extends StatelessWidget {
  const MobileLiveTile({
    super.key,
    required this.cover,
    required this.name,
    required this.title,
    required this.onTap,
    required this.onLongPress,
    this.face,
    this.area,
    this.watchers,
    this.feedback,
    this.showLive = true,
    this.badgeSource,
  });

  final String? cover, face, name, title, area, watchers;
  final VoidCallback onTap, onLongPress;
  final Widget? feedback;
  final bool showLive;
  final Object? badgeSource;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: Style.mdRadius,
        onTap: onTap,
        onLongPress: onLongPress,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: Style.aspectRatio,
              child: ClipRRect(
                borderRadius: const BorderRadius.all(Radius.circular(13)),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        NetworkImgLayer(
                          src: cover,
                          type: .emote,
                          width: constraints.maxWidth,
                          height: constraints.maxHeight,
                        ),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Color(0xb8000000)],
                              stops: [.5, 1],
                            ),
                          ),
                        ),
                        if (badgeSource case final source?)
                          Positioned(
                            top: 7,
                            left: 68,
                            right: 7,
                            child: Align(
                              alignment: Alignment.topRight,
                              child: LuaContentBadge(item: source),
                            ),
                          ),
                        if (showLive)
                          Positioned(
                            top: 7,
                            left: 7,
                            child: Semantics(
                              label: context.l10n.liveNow,
                              child: const DecoratedBox(
                                decoration: ShapeDecoration(
                                  color: Color(0xe2d91f50),
                                  shape: StadiumBorder(),
                                ),
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 3,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.graphic_eq_rounded,
                                        size: 12,
                                        color: Colors.white,
                                      ),
                                      SizedBox(width: 3),
                                      Text(
                                        'LIVE',
                                        textScaler: TextScaler.noScaling,
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          height: 1.2,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Positioned(
                          bottom: 6,
                          left: 8,
                          right: 8,
                          child: MediaQuery.withClampedTextScaling(
                            maxScaleFactor: 1.35,
                            child: DefaultTextStyle(
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: Colors.white,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              child: Row(
                                children: [
                                  Expanded(child: Text(area ?? '')),
                                  if (watchers?.isNotEmpty == true) ...[
                                    const SizedBox(width: 6),
                                    Flexible(
                                      flex: 2,
                                      fit: FlexFit.tight,
                                      child: Text(
                                        watchers!,
                                        textAlign: TextAlign.end,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 7),
            Text(
              title ?? '',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 14,
                height: 1.3,
              ),
            ),
            const Spacer(),
            SizedBox(
              height: (MediaQuery.textScalerOf(context).scale(12) * 1.2)
                  .ceil()
                  .clamp(28, double.infinity)
                  .toDouble(),
              child: Row(
                children: [
                  if (face?.isNotEmpty == true) ...[
                    NetworkImgLayer(
                      src: face,
                      type: .avatar,
                      width: 20,
                      height: 20,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Text(
                      name ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.2,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  ?feedback,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class LiveAvatar extends StatelessWidget {
  const LiveAvatar({
    super.key,
    required this.src,
    required this.large,
    required this.name,
  });
  final String? src;
  final bool large;
  final String name;
  static const _red = Color(0xffe53762);
  @override
  Widget build(BuildContext context) {
    final d = large ? 38.0 : 34.0;
    final effects = VisualEffects.of(context);
    final moving =
        !effects.lightweight &&
        !effects.reduced &&
        !MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: '$name ${context.l10n.liveNow}',
      button: true,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: _red, width: 1.5),
                ),
                child: NetworkImgLayer(
                  src: src,
                  width: d,
                  height: d,
                  type: .avatar,
                ),
              ),
              Positioned(
                bottom: -2,
                right: -2,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: _red,
                    shape: BoxShape.circle,
                    border: Border.all(
                      width: 1.5,
                      color: ColorScheme.of(context).surface,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: moving
                        ? const GlassMotion.wave(size: 12, color: Colors.white)
                        : const Icon(
                            Icons.graphic_eq_rounded,
                            color: Colors.white,
                            size: 12,
                          ),
                  ),
                ),
              ),
            ],
          ),
          if (large) ...[
            const SizedBox(height: 5),
            Text(
              name,
              style: const TextStyle(fontSize: 12, height: 1.15),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}
