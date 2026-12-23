import 'package:ex_piliplus/router/mobile_page_route.dart';
import 'package:ex_piliplus/pages/member_coin_arc/view.dart';
import 'package:ex_piliplus/pages/member_like_arc/view.dart';
import 'package:ex_piliplus/models_new/space/space/data.dart';
import 'package:ex_piliplus/models_new/space/space/images.dart';
import 'package:ex_piliplus/pages/member/widget/mobile_member_hero.dart';
import 'package:ex_piliplus/pages/member/widget/mobile_member_shell.dart';
import 'package:ex_piliplus/pages/member_season_series/view.dart';
import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';

import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/button/icon_button.dart';
import 'package:ex_piliplus/common/widgets/dialog/report_member.dart';
import 'package:ex_piliplus/common/widgets/gesture/tap_gesture_recognizer.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/loading_widget.dart';
import 'package:ex_piliplus/common/widgets/scroll_behavior.dart'
    show NoOverscrollIndicator;
import 'package:ex_piliplus/common/widgets/scroll_physics.dart';
import 'package:ex_piliplus/http/live.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/user.dart';
import 'package:ex_piliplus/models_new/live/live_medal_wall/data.dart';
import 'package:ex_piliplus/models_new/space/space/reservation_card_list.dart';
import 'package:ex_piliplus/pages/coin_log/controller.dart';
import 'package:ex_piliplus/pages/exp_log/controller.dart';
import 'package:ex_piliplus/pages/log_table/view.dart';
import 'package:ex_piliplus/pages/login_devices/view.dart';
import 'package:ex_piliplus/pages/login_log/controller.dart';
import 'package:ex_piliplus/pages/member/controller.dart';
import 'package:ex_piliplus/pages/member/widget/desktop_member_hero.dart';
import 'package:ex_piliplus/pages/member/widget/medal_wall.dart';
import 'package:ex_piliplus/pages/member/widget/reserve_button.dart';
import 'package:ex_piliplus/pages/member/widget/user_info_card.dart';
import 'package:ex_piliplus/pages/member_cheese/view.dart';
import 'package:ex_piliplus/pages/member_contribute/controller.dart';
import 'package:ex_piliplus/pages/member_contribute/view.dart';
import 'package:ex_piliplus/pages/member_dynamics/view.dart';
import 'package:ex_piliplus/pages/member_favorite/view.dart';
import 'package:ex_piliplus/pages/member_home/view.dart';
import 'package:ex_piliplus/pages/member_pgc/view.dart';
import 'package:ex_piliplus/pages/member_shop/view.dart';
import 'package:ex_piliplus/pages/member_video_web/archive/view.dart';
import 'package:ex_piliplus/pages/member_video_web/season_series/view.dart';
import 'package:ex_piliplus/utils/android/android_helper.dart';
import 'package:ex_piliplus/utils/cache_manager.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/desktop_chrome.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/string_ext.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';

class MemberPage extends StatefulWidget {
  const MemberPage({super.key});

  @override
  State<MemberPage> createState() => _MemberPageState();
}

class _MemberPageState extends State<MemberPage> {
  final _outer = ScrollController();
  final _pinned = ValueNotifier(false);
  late final int _mid;
  late final String _heroTag;
  late final MemberController _userController;
  PageController? _headerController;
  PageController getHeaderController() =>
      _headerController ??= PageController();

  @override
  void initState() {
    super.initState();
    if (PlatformUtils.isDesktop) {
      _outer.addListener(() {
        if (!_outer.hasClients) return;
        final pos = _outer.position;
        _pinned.value =
            pos.hasContentDimensions &&
            pos.maxScrollExtent > 0 &&
            pos.extentAfter < 1;
      });
    }
    _mid = int.tryParse(Get.parameters['mid']!) ?? -1;
    _heroTag = Utils.makeHeroTag(_mid);
    _userController = Get.put(
      MemberController(mid: _mid),
      tag: _heroTag,
    );
  }

  @override
  void dispose() {
    _outer.dispose();
    _pinned.dispose();
    _headerController?.dispose();
    _headerController = null;
    _cacheFollowTime = null;
    _cacheMedalData = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final desktop = PlatformUtils.isDesktop;
    final theme = Theme.of(context).colorScheme;
    final padding = MediaQuery.viewPaddingOf(context);
    return Material(
      color: theme.surface,
      child: Obx(
        () => switch (_userController.loadingState.value) {
          Loading() => m3eLoading,
          Success(:final response?) when !desktop && response.card != null =>
            _mobileOverview(response, theme),
          Success(:final response) => Stack(
            children: [
              ExtendedNestedScrollView(
                controller: desktop ? _outer : null,
                onlyOneScrollInBody: true,
                key: _userController.scrollKey,
                scrollBehavior: const NoOverscrollIndicator(),
                pinnedHeaderSliverHeightBuilder: () =>
                    desktop && response != null
                    ? 0
                    : kToolbarHeight + MediaQuery.viewPaddingOf(context).top,
                headerSliverBuilder: (context, innerBoxIsScrolled) {
                  if (desktop && response != null) {
                    return [
                      DesktopMemberHero(
                        controller: _userController,
                        data: response,
                        actions: _actions(theme, includeSearch: false),
                        onMedal: _showLiveMedalWall,
                      ),
                    ];
                  }
                  return [
                    SliverAppBar(
                      pinned: true,
                      actions: _actions(theme),
                      title: GestureDetector(
                        onTap: _userController.onReload,
                        behavior: HitTestBehavior.opaque,
                        child: Text(_userController.username ?? ''),
                      ),
                    ),
                  ];
                },
                body: _userController.tab2?.isNotEmpty == true
                    ? desktop
                          ? _desktopContent(context, theme)
                          : Padding(
                              padding: .only(
                                left: padding.left,
                                right: padding.right,
                              ),
                              child: Column(
                                children: [
                                  if ((_userController.tab2?.length ?? 0) > 1)
                                    SizedBox(
                                      height: 45,
                                      child: TabBar(
                                        controller:
                                            _userController.tabController,
                                        tabs: _userController.tabs,
                                        onTap: _userController.onTapTab,
                                        dividerColor: theme.outline.withValues(
                                          alpha: 0.2,
                                        ),
                                      ),
                                    ),
                                  Expanded(child: _buildBody),
                                ],
                              ),
                            )
                    : scrollableError,
              ),
              if (Pref.showRandomVideoButton &&
                  _userController.fromViewAid?.isNotEmpty != true)
                Positioned(
                  right: padding.right + 16,
                  bottom: padding.bottom + 16,
                  child: Obx(() {
                    final isLoading = _userController.randomVideoLoading.value;
                    return FloatingActionButton.small(
                      heroTag: 'random-video-$_heroTag',
                      tooltip: context.l10n.memberRandomPlay,
                      onPressed: isLoading
                          ? null
                          : _userController.playRandomVideo,
                      child: isLoading
                          ? const SizedBox.square(
                              dimension: 20,
                              child: GlassMotion.ring(),
                            )
                          : const Icon(Icons.shuffle),
                    );
                  }),
                ),
            ],
          ),
          Error(:final errMsg) => scrollErrorWidget(
            errMsg: errMsg,
            onReload: _userController.onReload,
          ),
        },
      ),
    );
  }

  Widget _mobileOverview(SpaceData data, ColorScheme colors) {
    final controller = _userController;
    final hasTabs = controller.tab2?.isNotEmpty == true;
    return MobileMemberShell(
      name: controller.username ?? '',
      onShare: controller.shareUser,
      menu: _moreButton(colors, overview: data),
      heroBuilder: (overscroll) => MobileMemberHero(
        controller: controller,
        data: data,
        overscroll: overscroll,
        onMedal: _showLiveMedalWall,
      ),
      scrollKey: controller.scrollKey,
      tabController: controller.tabController,
      tabs: controller.tabs,
      onTap: controller.onTapTab,
      content: hasTabs ? _buildBody : scrollableError,
    );
  }

  void _profileDetails(SpaceData data) {
    showGlassSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Obx(
            () => UserInfoCard(
              isOwner: _userController.mid == _userController.account.mid,
              relation: _userController.relation.value,
              card: data.card!,
              images: data.images ?? SpaceImages(),
              onFollow: () => _userController.onFollow(context),
              live: _userController.live,
              silence: _userController.silence,
              headerControllerBuilder: getHeaderController,
              showLiveMedalWall: _showLiveMedalWall,
              charges: _userController.charges,
              chargeCount: _userController.chargeCount,
              guards: _userController.guards,
              guardCount: _userController.guardCount,
              hasMedal: _userController.medal == 1,
            ),
          ),
        ),
      ),
    );
  }

  Widget _reserveBtn(List<ReservationCardItem> list, ColorScheme theme) {
    return IconButton(
      tooltip: context.l10n.memberReservation,
      onPressed: () => _showReserveList(list),
      icon: ReserveButton(
        count: list.length,
        color: theme.onSurfaceVariant,
        child: const Icon(Icons.notifications_none),
      ),
    );
  }

  void _showReserveList(List<ReservationCardItem> list) {
    showGlassSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxWidth: math.min(640, MediaQuery.shortestSideOf(context)),
      ),
      builder: (context) {
        final scheme = ColorScheme.of(context);
        return Padding(
          padding: .only(bottom: MediaQuery.viewPaddingOf(context).bottom + 30),
          child: Column(
            mainAxisSize: .min,
            children: [
              InkWell(
                onTap: Get.back,
                borderRadius: Style.bottomSheetRadius,
                child: SizedBox(
                  height: 35,
                  child: Center(
                    child: Container(
                      width: 32,
                      height: 3,
                      decoration: BoxDecoration(
                        color: scheme.outline,
                        borderRadius: const .all(.circular(1.5)),
                      ),
                    ),
                  ),
                ),
              ),
              ...list.map((e) {
                return Builder(
                  builder: (context) {
                    Widget trailing = FilledButton.tonal(
                      onPressed: () async {
                        final isFollow = e.isFollow;
                        final res = await UserHttp.spaceReserve(
                          sid: e.sid!,
                          isFollow: isFollow,
                        );
                        if (res.isSuccess) {
                          e
                            ..total += isFollow ? -1 : 1
                            ..isFollow = !isFollow;
                          if (!context.mounted) return;
                          (context as Element).markNeedsBuild();
                        } else {
                          res.toast();
                        }
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: e.isFollow
                            ? scheme.onInverseSurface
                            : null,
                        foregroundColor: e.isFollow ? scheme.outline : null,
                        tapTargetSize: .shrinkWrap,
                        minimumSize: const Size(68, 40),
                        padding: const .symmetric(horizontal: 10),
                        visualDensity: const .new(horizontal: -2, vertical: -3),
                        shape: const RoundedRectangleBorder(
                          borderRadius: .all(.circular(6)),
                        ),
                      ),
                      child: Text(
                        e.isFollow
                            ? context.l10n.memberReserved
                            : context.l10n.memberReservation,
                        style: const TextStyle(fontSize: 13),
                      ),
                    );
                    if (e.dynamicId?.isNotEmpty ?? false) {
                      trailing = Row(
                        spacing: 8,
                        mainAxisSize: .min,
                        children: [
                          iconButton(
                            tooltip: context.l10n.memberReservationPost,
                            size: 32,
                            iconSize: 20,
                            iconColor: scheme.outline,
                            icon: const Icon(Icons.open_in_browser),
                            onPressed: () => PageUtils.pushDynFromId(
                              id: e.dynamicId,
                            ),
                          ),
                          trailing,
                        ],
                      );
                    }
                    return ListTile(
                      dense: true,
                      title: Text(
                        e.name!,
                        style: const TextStyle(fontSize: 14),
                      ),
                      subtitle: Padding(
                        padding: const .only(top: 2.0),
                        child: Text.rich(
                          style: TextStyle(fontSize: 12, color: scheme.outline),
                          TextSpan(
                            children: [
                              TextSpan(
                                text:
                                    '${e.descText1 == null ? '' : '${e.descText1}  '}'
                                    '${context.l10n.memberReservationCount(
                                      NumUtils.numFormat(e.total),
                                    )}',
                              ),
                              if (e.lotteryPrizeInfo case final lottery?) ...[
                                const TextSpan(text: '\n'),
                                WidgetSpan(
                                  alignment: .middle,
                                  child: Icon(
                                    size: 15,
                                    Icons.card_giftcard,
                                    color: scheme.primary,
                                  ),
                                ),
                                TextSpan(
                                  text: ' ${lottery.text}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: scheme.primary,
                                  ),
                                  recognizer:
                                      lottery.jumpUrl?.isNotEmpty == true
                                      ? (NoDeadlineTapGestureRecognizer()
                                          ..onTap = () => Get.toNamed(
                                            '/webview',
                                            parameters: {
                                              'url': lottery.jumpUrl!,
                                            },
                                          ))
                                      : null,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      trailing: trailing,
                    );
                  },
                );
              }),
            ],
          ),
        );
      },
    );
  }

  void _searchMember() => Get.toNamed(
    Uri(
      path: '/memberSearch',
      queryParameters: {
        'mid': '$_mid',
        'uname': _userController.username ?? '',
      },
    ).toString(),
  );

  Widget _desktopContent(BuildContext context, ColorScheme colors) {
    return Column(
      children: [
        ValueListenableBuilder(
          valueListenable: _pinned,
          builder: (context, pinned, _) {
            final width = MediaQuery.widthOf(context);
            final compact = width < 740;
            final toolbarInset = pinned && DesktopChrome.sideBarTopInset > 0
                ? 80.0
                : 0.0;
            return DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border(
                  bottom: BorderSide(
                    color: colors.outlineVariant.withValues(alpha: .5),
                  ),
                ),
                boxShadow: pinned
                    ? [
                        BoxShadow(
                          color: colors.shadow.withValues(alpha: .055),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Center(
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 1440),
                  height: 54,
                  padding: EdgeInsets.only(
                    left: math.max(compact ? 8.0 : 16.0, toolbarInset),
                    right: pinned && DesktopChrome.showWindowsCaption
                        ? DesktopChrome.windowsCaptionWidth
                        : compact
                        ? 8
                        : 32,
                  ),
                  child: Row(
                    children: [
                      if (pinned) const BackButton(),
                      Expanded(
                        child: TabBar(
                          isScrollable: true,
                          tabAlignment: TabAlignment.start,
                          controller: _userController.tabController,
                          tabs: _userController.tabs,
                          onTap: _userController.onTapTab,
                          labelPadding: EdgeInsets.symmetric(
                            horizontal: compact ? 12 : 18,
                          ),
                          labelStyle: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                          unselectedLabelColor: colors.onSurfaceVariant,
                          dividerColor: Colors.transparent,
                          indicatorSize: TabBarIndicatorSize.label,
                        ),
                      ),
                      if (compact)
                        IconButton(
                          onPressed: _searchMember,
                          icon: const Icon(Icons.search_rounded),
                          tooltip: context.l10n.commonSearch,
                        )
                      else
                        SizedBox(
                          width: 216,
                          child: TextButton.icon(
                            style: TextButton.styleFrom(
                              alignment: Alignment.centerLeft,
                              foregroundColor: colors.onSurfaceVariant,
                              backgroundColor: colors.surfaceContainerHigh,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                            ),
                            icon: const Icon(Icons.search_rounded, size: 18),
                            onPressed: _searchMember,
                            label: Text(
                              context.l10n.memberSearchHint(
                                _userController.username ?? '',
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        Expanded(
          child: Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 1440),
              padding: EdgeInsets.symmetric(
                horizontal: MediaQuery.widthOf(context) < 740 ? 0 : 16,
              ),
              child: _buildBody,
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _actions(ColorScheme theme, {bool includeSearch = true}) => [
    if (_userController.reserves?.isNotEmpty ?? false)
      _reserveBtn(_userController.reserves!, theme),
    if (includeSearch)
      IconButton(
        tooltip: context.l10n.commonSearch,
        onPressed: _searchMember,
        icon: const Icon(Icons.search_outlined),
      ),
    _moreButton(theme),
    const SizedBox(width: 4),
  ];

  Widget _moreButton(
    ColorScheme theme, {
    SpaceData? overview,
  }) => glassPopupButton(
    icon: Icon(overview == null ? Icons.more_vert : Icons.more_horiz_rounded),
    itemBuilder: (_) => <PopupMenuEntry>[
      if (overview != null) ...[
        _mobileMenuItem(
          Icons.search_rounded,
          context.l10n.commonSearch,
          _searchMember,
        ),
        _mobileMenuItem(
          Icons.person_outline_rounded,
          context.l10n.profileTitle,
          () => _profileDetails(overview),
        ),
        if (overview.live?.roomStatus == 1 && (overview.live?.roomid ?? 0) > 0)
          _mobileMenuItem(
            Icons.live_tv_rounded,
            overview.live?.liveStatus == 1
                ? context.l10n.liveNow
                : context.l10n.commonLiveRooms,
            () => PageUtils.toLiveRoom(overview.live!.roomid),
          ),
        if (overview.coinArchive?.item?.isNotEmpty == true)
          _mobileMenuItem(
            Icons.monetization_on_outlined,
            context.l10n.memberHomeRecentCoinedVideos,
            () => MobilePageRoute.open(
              MemberCoinArcPage(mid: _mid, name: _userController.username),
            ),
          ),
        if (overview.likeArchive?.item?.isNotEmpty == true)
          _mobileMenuItem(
            Icons.thumb_up_outlined,
            context.l10n.memberHomeRecentLikedVideos,
            () => MobilePageRoute.open(
              MemberLikeArcPage(mid: _mid, name: _userController.username),
            ),
          ),
        if (_userController.reserves?.isNotEmpty == true)
          _mobileMenuItem(
            Icons.notifications_none,
            context.l10n.memberReservation,
            () => _showReserveList(_userController.reserves!),
          ),
        if (Pref.showRandomVideoButton &&
            _userController.fromViewAid?.isNotEmpty != true)
          _mobileMenuItem(
            Icons.shuffle,
            context.l10n.memberRandomPlay,
            _userController.playRandomVideo,
          ),
        const PopupMenuDivider(),
      ],
      if (_userController.account.mid != _mid) ...[
        PopupMenuItem(
          onTap: () => _userController.blockUser(context),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.block, size: 19),
              const SizedBox(width: 10),
              Text(
                _userController.relation.value != 128
                    ? context.l10n.memberAddToBlocked
                    : context.l10n.memberRemoveFromBlocked,
              ),
            ],
          ),
        ),
        if (_userController.account.isLogin && _userController.isFollowed == 1)
          PopupMenuItem(
            onTap: _userController.onRemoveFan,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.remove_circle_outline_outlined, size: 19),
                const SizedBox(width: 10),
                Text(context.l10n.memberRemoveFollower),
              ],
            ),
          ),
      ],
      if (overview == null)
        PopupMenuItem(
          onTap: _userController.shareUser,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.share_outlined, size: 19),
              const SizedBox(width: 10),
              Text(
                _userController.account.mid != _mid
                    ? context.l10n.memberShareUploader
                    : context.l10n.memberShareMyProfile,
              ),
            ],
          ),
        ),
      if (PlatformUtils.isMobile)
        PopupMenuItem(
          onTap: _createShortcut,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.add_box_outlined, size: 19),
              const SizedBox(width: 10),
              Text(context.l10n.memberAddToHomeScreen),
            ],
          ),
        ),
      // if (_userController.hasCharge)
      //   PopupMenuItem(
      //     onTap: () => UpowerRankPage.toUpowerRank(
      //       mid: _userController.mid,
      //       name: _userController.username ?? '',
      //       count: _userController.chargeCount,
      //     ),
      //     child: const Row(
      //       mainAxisSize: MainAxisSize.min,
      //       children: [
      //         Icon(Icons.electric_bolt, size: 19),
      //         SizedBox(width: 10),
      //         Text('充电排行榜'),
      //       ],
      //     ),
      //   ),
      // if (_userController.hasGuard)
      //   PopupMenuItem(
      //     onTap: () => MemberGuard.toMemberGuard(
      //       mid: _userController.mid,
      //       name: _userController.username ?? '',
      //       count: _userController.guardCount,
      //     ),
      //     child: const Row(
      //       mainAxisSize: MainAxisSize.min,
      //       children: [
      //         Icon(Icons.anchor, size: 19),
      //         SizedBox(width: 10),
      //         Text('大航海舰队'),
      //       ],
      //     ),
      //   ),
      if (Get.isRegistered<MemberContributeCtr>(tag: _heroTag))
        PopupMenuItem(
          onTap: _toWebArchive,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.extension_outlined, size: 19),
              const SizedBox(width: 10),
              Text(context.l10n.memberWebUploads),
            ],
          ),
        ),
      if (_userController.account.isLogin)
        if (_userController.mid == _userController.account.mid) ...[
          if ((_userController
                      .loadingState
                      .value
                      .dataOrNull
                      ?.card
                      ?.vip
                      ?.status ??
                  0) >
              0)
            PopupMenuItem(
              onTap: _userController.vipExpAdd,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.upcoming_outlined, size: 19),
                  const SizedBox(width: 10),
                  Text(context.l10n.memberPremiumXp),
                ],
              ),
            ),
          PopupMenuItem(
            onTap: () => MobilePageRoute.open(const LoginDevicesPage()),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.devices, size: 18),
                const SizedBox(width: 10),
                Text(context.l10n.loginDevicesTitle),
              ],
            ),
          ),
          PopupMenuItem(
            onTap: () => MobilePageRoute.open(
              const LogPage(),
              arguments: LoginLogController(),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.login, size: 18),
                const SizedBox(width: 10),
                Text(context.l10n.memberSignInHistory),
              ],
            ),
          ),
          PopupMenuItem(
            onTap: () => MobilePageRoute.open(
              const LogPage(),
              arguments: CoinLogController(),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(FontAwesomeIcons.b, size: 16),
                const SizedBox(width: 10),
                Text(context.l10n.memberCoinHistory),
              ],
            ),
          ),
          PopupMenuItem(
            onTap: () => MobilePageRoute.open(
              const LogPage(),
              arguments: ExpLogController(),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.linear_scale, size: 18),
                const SizedBox(width: 10),
                Text(context.l10n.memberXpHistory),
              ],
            ),
          ),
          PopupMenuItem(
            onTap: () => Get.toNamed('/spaceSetting'),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.settings_outlined, size: 19),
                const SizedBox(width: 10),
                Text(context.l10n.memberSpaceSettings),
              ],
            ),
          ),
        ] else ...[
          if (_userController.isFollow)
            PopupMenuItem(
              onTap: _showFollowTime,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.more_time_outlined, size: 19),
                  const SizedBox(width: 10),
                  Text(context.l10n.memberFollowingTime),
                ],
              ),
            ),
          const PopupMenuDivider(),
          PopupMenuItem(
            onTap: () => showMemberReportDialog(
              context,
              name: _userController.username,
              mid: _mid,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.error_outline,
                  size: 19,
                  color: theme.error,
                ),
                const SizedBox(width: 10),
                Text(
                  context.l10n.commonReport,
                  style: TextStyle(color: theme.error),
                ),
              ],
            ),
          ),
        ],
    ],
  );

  PopupMenuItem _mobileMenuItem(
    IconData icon,
    String text,
    VoidCallback action,
  ) => PopupMenuItem(
    onTap: action,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 19),
        const SizedBox(width: 10),
        Flexible(child: Text(text)),
      ],
    ),
  );

  Widget get _buildBody => tabBarView(
    controller: _userController.tabController,
    children: _userController.tab2!
        .map(
          (item) => KeyedSubtree(
            key: PageStorageKey('member-$_heroTag-${item.param}'),
            child: _sectionBody(item.param!, item.title),
          ),
        )
        .toList(),
  );

  Widget _sectionBody(String param, String? title) => switch (param) {
    'home' => MemberHome(heroTag: _heroTag),
    'ugcSeason' => SeasonSeriesPage(mid: _mid, heroTag: _heroTag),
    'dynamic' => MemberDynamicsPage(mid: _mid),
    'contribute' => Obx(
      () => MemberContribute(
        heroTag: _heroTag,
        initialIndex: _userController.contributeInitialIndex.value,
        mid: _mid,
      ),
    ),
    'bangumi' => MemberBangumi(
      heroTag: _heroTag,
      mid: _mid,
    ),
    'favorite' => MemberFavorite(
      heroTag: _heroTag,
      mid: _mid,
    ),
    'cheese' => MemberCheese(
      heroTag: _heroTag,
      mid: _mid,
    ),
    'shop' => MemberShop(
      heroTag: _heroTag,
      mid: _mid,
    ),
    _ => Center(child: Text(title ?? '')),
  };

  String? _cacheFollowTime;
  Future<void> _showFollowTime() async {
    final l10n = context.l10n;
    void onShow() {
      if (!mounted) return;
      showGlassDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(_userController.username ?? ''),
          content: Text(_cacheFollowTime!),
          actions: [
            TextButton(
              onPressed: Get.back,
              child: Text(
                context.l10n.commonClose,
                style: TextStyle(color: ColorScheme.of(context).outline),
              ),
            ),
          ],
        ),
      );
    }

    if (_cacheFollowTime != null) {
      onShow();
      return;
    }
    final res = await UserHttp.userRelation(_mid);
    if (res case Success(:final response)) {
      if (response.mtime == null) return;
      _cacheFollowTime = l10n.memberFollowingSince(
        DateFormatUtils.longFormatDs.format(
          DateTime.fromMillisecondsSinceEpoch(response.mtime! * 1000),
        ),
      );
      onShow();
    } else {
      res.toast();
    }
  }

  MedalWallData? _cacheMedalData;
  Future<void> _showLiveMedalWall() async {
    void onShow() {
      if (!mounted) return;
      showGlassDialog(
        context: context,
        builder: (context) => MedalWall(response: _cacheMedalData!),
      );
    }

    if (_cacheMedalData != null) {
      onShow();
      return;
    }
    SmartDialog.showLoading();
    final res = await LiveHttp.liveMedalWall(mid: _mid);
    SmartDialog.dismiss();
    if (res case Success(:final response)) {
      _cacheMedalData = response;
      onShow();
    } else {
      res.toast();
    }
  }

  void _toWebArchive() {
    try {
      final ctr = Get.find<MemberContributeCtr>(tag: _heroTag);
      final item = ctr.items?[ctr.tabController?.index ?? 0];
      if (item != null) {
        final id = item.seasonId ?? item.seriesId;
        if (id != null) {
          MemberSSWeb.toMemberSSWeb(
            type: item.seasonId != null ? .season : .series,
            id: id,
            mid: _mid,
            name: _userController.username ?? '',
          );
          return;
        }
      }
      MemberVideoWeb.toMemberVideoWeb(
        mid: _mid,
        name: _userController.username ?? '',
      );
    } catch (e) {
      SmartDialog.showToast(e.toString());
    }
  }

  void _createShortcut() {
    if (Platform.isIOS) {
      PageUtils.launchURL(
        'https://www.bilibili.com/blackboard/disablelink/go-to-up-space.html?mid=$_mid',
      );
    } else if (Platform.isAndroid) {
      _createShortcutAndroid();
    }
  }

  Future<void> _createShortcutAndroid() async {
    try {
      SmartDialog.showLoading();
      final file = (await CacheManager.manager.getSingleFile(
        '${_userController.userAvatar!}@200w_200h.webp'.http2https,
      ));
      SmartDialog.dismiss();
      PiliAndroidHelper.createShortcut(
        _userController.mid.toString(),
        'bilibili://space/${_userController.mid}',
        _userController.username!,
        file.path,
      );
    } catch (e) {
      SmartDialog.showToast(e.toString());
    }
  }
}
