import 'dart:math';

import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/models_new/space/space/tab2.dart';
import 'package:yuri/pages/member/controller.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

import 'package:get/get.dart';

class MemberContributeCtr extends GetxController
    with GetSingleTickerProviderStateMixin {
  MemberContributeCtr({
    required this.heroTag,
    required this.initialIndex,
  });
  final String? heroTag;
  final int? initialIndex;

  TabController? tabController;
  List<Tab>? tabs;
  late final _ctr = Get.find<MemberController>(tag: heroTag);
  List<SpaceTab2Item>? items;

  @override
  void onInit() {
    super.onInit();
    SpaceTab2 contribute = _ctr.tab2!.firstWhere(
      (item) => item.param == 'contribute',
    );
    final l10n = Get.context!.l10n;
    final choices = resolveItems(
      contribute.items,
      mobile: PlatformUtils.isMobile,
      hasCollections: _ctr.hasSeasonOrSeries == true,
      videoTitle: l10n.commonVideos,
      collectionTitle: l10n.memberAllCollectionsAndLists,
    );
    items = choices;
    if (choices.length < 2) return;
    tabs = choices
        .map((item) => Tab(text: item.title ?? item.param ?? ''))
        .toList();
    tabController = AppTabController(
      vsync: this,
      length: choices.length,
      initialIndex: min(choices.length - 1, max(0, initialIndex ?? 0)),
    );
  }

  // The mobile profile has its own collections tab. Never mutate the
  // response list: the same model also drives the profile navigation.
  static List<SpaceTab2Item> resolveItems(
    List<SpaceTab2Item>? source, {
    required bool mobile,
    required bool hasCollections,
    required String videoTitle,
    required String collectionTitle,
  }) {
    final choices = source?.toList() ?? <SpaceTab2Item>[];
    if (mobile) {
      choices.removeWhere((tab) => tab.param == 'ugcSeason');
      if (choices.isEmpty) {
        choices.add(SpaceTab2Item(param: 'video', title: videoTitle));
      }
    } else if (hasCollections &&
        choices.length > 1 &&
        !choices.any((item) => item.param == 'ugcSeason')) {
      choices.add(SpaceTab2Item(param: 'ugcSeason', title: collectionTitle));
    }
    return choices;
  }

  @override
  void onClose() {
    tabController?.dispose();
    super.onClose();
  }
}
