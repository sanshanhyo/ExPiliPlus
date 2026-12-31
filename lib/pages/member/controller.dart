import 'package:yuri/services/lua/lua_public_video.dart';
import 'package:yuri/services/lua/lua_content.dart';
import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/common/widgets/glass_routes.dart';

import 'dart:math';

import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/member.dart';
import 'package:yuri/http/search.dart';
import 'package:yuri/http/user.dart';
import 'package:yuri/http/video.dart';
import 'package:yuri/models/common/member/tab_type.dart';
import 'package:yuri/models/model_owner.dart';
import 'package:yuri/models_new/space/space/data.dart';
import 'package:yuri/models_new/space/space/elec.dart';
import 'package:yuri/models_new/space/space/live.dart';
import 'package:yuri/models_new/space/space/reservation_card_list.dart';
import 'package:yuri/models_new/space/space/setting.dart';
import 'package:yuri/models_new/space/space/tab2.dart';
import 'package:yuri/pages/common/common_data_controller.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/extension/nested_scroll_ext.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/request_utils.dart';
import 'package:yuri/utils/share_utils.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart'
    show ExtendedNestedScrollViewState;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class MemberController extends CommonDataController<SpaceData, SpaceData?>
    with GetTickerProviderStateMixin {
  MemberController({required this.mid});
  int mid;
  String? username;
  String? userAvatar;

  // Only requested by the full desktop space. Reuse across tab/header rebuilds.
  late final Future<String?> desktopTopPhoto = _loadDesktopTopPhoto();

  Future<String?> _loadDesktopTopPhoto() async {
    try {
      final info = (await MemberHttp.memberInfo(mid: mid)).dataOrNull;
      return info?.mid == mid ? info?.topPhoto : null;
    } catch (_) {
      // Web space metadata is optional. Keep the already loaded app header.
      return null;
    }
  }

  late final account = Accounts.main;

  Live? live;
  int? silence;

  int? isFollowed; // 被关注
  RxInt relation = 0.obs;
  bool get isFollow {
    final relation = this.relation.value;
    return relation != 0 && relation != 128 && relation != -1;
  }

  SpaceSetting? spaceSetting;
  List<SpaceTab2>? tab2;
  late List<Tab> tabs;
  TabController? tabController;
  RxInt contributeInitialIndex = 0.obs;

  bool? hasSeasonOrSeries;

  List<ElecItem>? charges;
  int? chargeCount;
  bool get hasCharge => chargeCount != null && chargeCount! > 0;

  int? medal;
  List<Owner>? guards;
  Object? guardCount;
  bool get hasGuard => guards?.isNotEmpty ?? false;

  List<ReservationCardItem>? reserves;

  final fromViewAid = Get.parameters['from_view_aid'];

  final scrollKey = GlobalKey<ExtendedNestedScrollViewState>();
  final randomVideoLoading = false.obs;

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<SpaceData> response) {
    final data = response.response;
    final card = data.card;
    username = card?.name ?? '';
    userAvatar = card?.face;

    isFollowed = card?.relation?.isFollowed;

    // charge
    final elec = data.elec;
    charges = elec?.list;
    chargeCount = elec?.total;
    // guard
    final guard = data.guard;
    guards = guard?.item;
    guardCount = guard?.count;
    // medal
    medal = data.medal;

    reserves = data.reservationCardList;

    switch (data.relation) {
      case -1:
        relation.value = 128;
      case -999:
        if (data.guestRelation == -1) {
          relation.value = -1;
        }
      default:
        relation.value = card?.relation?.isFollow == 1
            ? data.relSpecial == 1
                  ? -10
                  : card?.relation?.status ?? 2
            : data.relation ?? 0;
    }
    live = data.live;
    silence = card?.silence;
    hasSeasonOrSeries =
        (data.ugcSeason?.count ?? 0) > 0 ||
        data.ugcSeason?.item?.isNotEmpty == true ||
        data.series?.item?.isNotEmpty == true;
    final sections = PlatformUtils.isDesktop
        ? [
            if (data.card != null &&
                data.tab2?.any((tab) => tab.param == 'home') != true)
              const SpaceTab2(param: 'home'),
            ...?data.tab2?.where(
              (tab) => tab.param != null && MemberTabType.contains(tab.param!),
            ),
          ]
        : mobileMemberSections(data);
    tab2 = sections;
    tabController?.dispose();
    tabController = null;
    final l10n = Get.context!.l10n;
    tabs = [
      for (final section in sections)
        Tab(
          text: section.param == 'ugcSeason'
              ? l10n.videoCollectionLabel
              : MemberTabType.values
                    .byName(section.param!)
                    .localizedTitle(l10n),
        ),
    ];
    if (sections.isNotEmpty) {
      final preferred = Pref.memberTab;
      final preferredName =
          preferred == MemberTabType.def && PlatformUtils.isDesktop
          ? 'home'
          : preferred.name;
      int initialIndex = sections.indexWhere(
        (tab) => tab.param == preferredName,
      );
      if (initialIndex < 0) {
        final fallback = data.defaultTab == 'video'
            ? 'contribute'
            : data.defaultTab;
        initialIndex = sections.indexWhere((tab) => tab.param == fallback);
      }
      tabController = TabController(
        animationDuration: PlatformUtils.isMobile
            ? MobilePageRoute.tabDuration(Get.context)
            : null,
        vsync: this,
        length: sections.length,
        initialIndex: max(0, initialIndex),
      );
    }
    if (mid == account.mid) {
      spaceSetting = data.setting;
    }
    loadingState.value = response;
    return true;
  }

  @override
  bool handleError(String? errMsg) {
    final l10n = Get.context!.l10n;
    tab2 = [
      SpaceTab2(title: l10n.memberTabFeed, param: 'dynamic'),
      SpaceTab2(
        title: l10n.memberTabUploads,
        param: 'contribute',
        items: [SpaceTab2Item(title: l10n.commonVideos, param: 'video')],
      ),
      SpaceTab2(title: l10n.memberTabFavorites, param: 'favorite'),
      SpaceTab2(title: l10n.memberTabAnime, param: 'bangumi'),
    ];
    tabs = tab2!.map((item) => Tab(text: item.title)).toList();
    tabController?.dispose();
    tabController = TabController(
      animationDuration: PlatformUtils.isMobile
          ? MobilePageRoute.tabDuration(Get.context)
          : null,
      vsync: this,
      length: tabs.length,
    );
    username = errMsg;
    loadingState.value = const Success(null);
    return true;
  }

  @override
  Future<LoadingState<SpaceData>> customGetData() => MemberHttp.space(
    mid: mid,
    fromViewAid: fromViewAid,
  );

  void blockUser(BuildContext context) {
    if (!account.isLogin) {
      SmartDialog.showToast(context.l10n.accountPleaseSignIn);
      return;
    }
    showGlassDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.commonNotice),
        content: Text(
          relation.value != 128
              ? context.l10n.memberBlockConfirm
              : context.l10n.memberUnblockConfirm,
        ),
        actions: [
          TextButton(
            onPressed: () {
              Get.back();
              Pref.setBlackMid(mid);
            },
            child: const Text('本地屏蔽'),
          ),
          TextButton(
            onPressed: Get.back,
            child: Text(
              context.l10n.commonCancel,
              style: TextStyle(color: Theme.of(context).colorScheme.outline),
            ),
          ),
          TextButton(
            onPressed: () {
              Get.back();
              _onBlock();
            },
            child: Text(context.l10n.commonConfirm),
          ),
        ],
      ),
    );
  }

  void shareUser() {
    ShareUtils.shareText('https://space.bilibili.com/$mid');
  }

  Future<void> _onBlock() async {
    final isBlocked = relation.value == 128;
    final res = await VideoHttp.relationMod(
      mid: mid,
      act: isBlocked ? 6 : 5,
      reSrc: 11,
    );
    if (res.isSuccess) {
      relation.value = isBlocked ? 0 : 128;
    }
  }

  Future<void> onFollow(BuildContext context) async {
    if (mid == account.mid) {
      Get.toNamed('/editProfile');
    } else if (relation.value == 128) {
      await _onBlock();
    } else {
      if (!account.isLogin) {
        SmartDialog.showToast(context.l10n.accountPleaseSignIn);
        return;
      }
      await RequestUtils.actionRelationMod(
        context: context,
        mid: mid,
        isFollow: isFollow,
        afterMod: (attribute) => relation.value = attribute,
      );
    }
  }

  @override
  void onClose() {
    tabController?.dispose();
    super.onClose();
  }

  Future<void> onRemoveFan() async {
    final res = await VideoHttp.relationMod(mid: mid, act: 7, reSrc: 11);
    if (res.isSuccess) {
      isFollowed = null;
      if (relation.value == 4) {
        relation.value = 2;
      }
      SmartDialog.showToast(Get.context!.l10n.memberFollowerRemoved);
    } else {
      res.toast();
    }
  }

  void onTapTab(int value) {
    if (tabController?.indexIsChanging == false) {
      scrollKey.currentState?.animToTop();
    }
  }

  Future<void> vipExpAdd() async {
    final res = await UserHttp.vipExpAdd();
    if (res.isSuccess) {
      SmartDialog.showToast(Get.context!.l10n.memberPremiumRewardClaimed);
    } else {
      res.toast();
    }
  }

  Future<void> playRandomVideo() async {
    if (randomVideoLoading.value) return;
    randomVideoLoading.value = true;
    try {
      const pageSize = 30;
      var result = await MemberHttp.searchArchive(
        mid: mid,
        ps: pageSize,
        pn: 1,
      );
      final response = result.dataOrNull;
      if (response == null) {
        await result.toast();
        return;
      }

      final count = response.page?.count ?? 0;
      if (count == 0) {
        await SmartDialog.showToast(
          Get.context!.l10n.memberNoPlayableVideos,
        );
        return;
      }

      final randomIndex = Random().nextInt(count);
      final targetPage = randomIndex ~/ pageSize + 1;
      if (targetPage != 1) {
        result = await MemberHttp.searchArchive(
          mid: mid,
          ps: pageSize,
          pn: targetPage,
        );
        if (!result.isSuccess) {
          await result.toast();
          return;
        }
      }

      final candidates = result.data.list?.vlist;
      final videos = candidates != null && LuaContent.has('space')
          ? await LuaPublicVideo.apply(
              'space',
              candidates,
              spaceId: mid,
              stillCurrent: () => !isClosed,
            )
          : candidates;
      if (isClosed) return;
      if (videos == null || videos.isEmpty) {
        await SmartDialog.showToast(
          Get.context!.l10n.memberNoPlayableVideos,
        );
        return;
      }
      final video =
          videos[videos.length == candidates?.length
              ? min(randomIndex % pageSize, videos.length - 1)
              : Random().nextInt(videos.length)];

      if (video.isPugv == true && video.seasonId != null) {
        PageUtils.viewPugv(seasonId: video.seasonId);
        return;
      }
      if (video.redirectUrl?.isNotEmpty == true &&
          PageUtils.viewPgcFromUri(video.redirectUrl!)) {
        return;
      }

      final playInfo = await SearchHttp.ab2cWithDimension(
        aid: video.aid,
        bvid: video.bvid,
      );
      if (playInfo?.cid case final cid?) {
        PageUtils.toVideoPage(
          aid: video.aid,
          bvid: video.bvid,
          cid: cid,
          cover: video.cover,
          title: video.title,
          dimension: playInfo?.dimension,
        );
      } else {
        await SmartDialog.showToast(
          Get.context!.l10n.memberVideoPlayInfoUnavailable,
        );
      }
    } catch (e) {
      await SmartDialog.showToast(
        Get.context!.l10n.memberRandomVideoFailed(e.toString()),
      );
    } finally {
      randomVideoLoading.value = false;
    }
  }
}

/// Only show categories advertised by the member's space. The app API can
/// expose collections as an upload subcategory, or as separate content.
List<SpaceTab2> mobileMemberSections(SpaceData data) {
  final available = {
    for (final tab in data.tab2 ?? const <SpaceTab2>[])
      if (tab.param != null &&
          tab.param != 'home' &&
          (MemberTabType.contains(tab.param!) || tab.param == 'ugcSeason'))
        tab.param!: tab,
  };
  if (data.archive?.item?.isNotEmpty == true) {
    available.putIfAbsent(
      'contribute',
      () => const SpaceTab2(param: 'contribute'),
    );
  }
  if (data.favourite2?.item?.isNotEmpty == true) {
    available.putIfAbsent('favorite', () => const SpaceTab2(param: 'favorite'));
  }
  if ((data.ugcSeason?.count ?? 0) > 0 ||
      data.ugcSeason?.item?.isNotEmpty == true ||
      data.series?.item?.isNotEmpty == true ||
      available['contribute']?.items?.any((e) => e.param == 'ugcSeason') ==
          true) {
    available['ugcSeason'] = const SpaceTab2(param: 'ugcSeason');
  }
  return [
    for (final key in const [
      'dynamic',
      'contribute',
      'ugcSeason',
      'favorite',
      'bangumi',
      'cheese',
      'shop',
    ])
      ?available[key],
  ];
}
