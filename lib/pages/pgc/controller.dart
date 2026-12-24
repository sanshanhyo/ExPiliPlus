import 'package:ex_piliplus/http/fav.dart';
import 'package:ex_piliplus/models_new/history/list.dart';
import 'package:ex_piliplus/pages/pgc/desktop_pgc_history.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/pgc.dart';
import 'package:ex_piliplus/models/common/home_tab_type.dart';
import 'package:ex_piliplus/models_new/fav/fav_pgc/list.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_index_result/list.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_timeline/result.dart';
import 'package:ex_piliplus/pages/common/common_controller.dart'
    show RefreshImplMixin;
import 'package:ex_piliplus/pages/common/common_list_controller.dart';
import 'package:ex_piliplus/services/account_service.dart';
import 'package:ex_piliplus/utils/extension/scroll_controller_ext.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter/widgets.dart' show ScrollController;
import 'package:get/get.dart';

class PgcController
    extends CommonListController<List<PgcIndexItem>?, PgcIndexItem>
    with AccountMixin, RefreshImplMixin {
  PgcController({required this.tabType})
    : indexType = tabType == HomeTabType.cinema ? 102 : null;

  final HomeTabType tabType;
  final int? indexType;

  late final showPgcTimeline =
      tabType == HomeTabType.bangumi && Pref.showPgcTimeline;

  @override
  final accountService = Get.find<AccountService>();

  @override
  void onInit() {
    super.onInit();

    queryData();
    refreshHistory();
    queryPgcFollow();
    if (showPgcTimeline) {
      queryPgcTimeline();
    }
  }

  @override
  Future<void> onRefresh() {
    refreshHistory();
    if (accountService.isLogin.value) {
      refreshPgcFollow();
    }
    if (showPgcTimeline) {
      queryPgcTimeline();
    }
    return super.onRefresh();
  }

  final history = Rx<List<HistoryItemModel>>(const []);
  int _historyGeneration = 0;
  final accountEpoch = 0.obs;
  int _timelineGeneration = 0;
  int _followGeneration = 0;

  Future<void> refreshHistory() async {
    final generation = ++_historyGeneration;
    if (!accountService.isLogin.value) {
      history.value = const [];
      return;
    }
    final result = await DesktopPgcHistory.load(tabType);
    if (!isClosed &&
        generation == _historyGeneration &&
        accountService.isLogin.value) {
      history.value = result;
    }
  }

  void refreshPgcFollow() {
    followPage = 1;
    followEnd = false;
    queryPgcFollow();
  }

  // follow
  late int followPage = 1;
  late RxInt followCount = (-1).obs;
  late bool followLoading = false;
  late bool followEnd = false;
  late Rx<LoadingState<List<FavPgcItemModel>?>> followState =
      LoadingState<List<FavPgcItemModel>?>.loading().obs;
  final followController = ScrollController();

  // timeline
  late Rx<LoadingState<List<TimelineResult>?>> timelineState =
      LoadingState<List<TimelineResult>?>.loading().obs;

  Future<void> queryPgcTimeline() async {
    final generation = ++_timelineGeneration;
    final res = await Future.wait([
      PgcHttp.pgcTimeline(types: 1, before: 6, after: 6),
      PgcHttp.pgcTimeline(types: 4, before: 6, after: 6),
    ]);
    if (isClosed || generation != _timelineGeneration) return;
    if (res.first is Error && res.last is Error) {
      timelineState.value = res.first;
      return;
    }
    final list1 = res.first.dataOrNull;
    final list2 = res[1].dataOrNull;
    if (list1 != null &&
        list2 != null &&
        list1.isNotEmpty &&
        list2.isNotEmpty) {
      for (var i = 0; i < list1.length && i < list2.length; i++) {
        list1[i].addAll(list2[i]);
      }
    }
    timelineState.value = Success(list1?.isNotEmpty == true ? list1 : list2);
  }

  // 我的订阅
  Future<void> queryPgcFollow([bool isRefresh = true]) async {
    if (!accountService.isLogin.value ||
        (!isRefresh && followLoading) ||
        (!isRefresh && followEnd)) {
      return;
    }
    final generation = ++_followGeneration;
    followLoading = true;
    try {
      final res = await FavHttp.favPgc(
        type: tabType == HomeTabType.bangumi ? 1 : 2,
        pn: followPage,
      );

      if (isClosed || generation != _followGeneration) return;
      if (res case Success(:final response)) {
        final list = response.list;
        followCount.value = response.total ?? -1;

        if (list == null || list.isEmpty) {
          followEnd = true;
          if (isRefresh) {
            followState.value = Success(list);
          }
          return;
        }

        if (isRefresh) {
          if (list.length >= followCount.value) {
            followEnd = true;
          }
          followState.value = Success(list);
          followController.jumpToTop();
        } else if (followState.value case Success(:final response)) {
          final currentList = response!..addAll(list);
          if (currentList.length >= followCount.value) {
            followEnd = true;
          }
          followState.refresh();
        }
        followPage++;
      } else if (isRefresh) {
        followState.value = res as Error;
      }
    } finally {
      if (generation == _followGeneration) followLoading = false;
    }
  }

  @override
  Future<LoadingState<List<PgcIndexItem>?>> customGetData() => PgcHttp.pgcIndex(
    page: page,
    indexType: indexType,
  );

  @override
  void onClose() {
    followController.dispose();
    super.onClose();
  }

  @override
  void onChangeAccount(bool isLogin) {
    accountEpoch.value++;
    _followGeneration++;
    followLoading = false;
    followCount.value = -1;
    followState.value = LoadingState.loading();
    if (showPgcTimeline) {
      timelineState.value = LoadingState.loading();
      queryPgcTimeline();
    }
    history.value = const [];
    refreshHistory();
    if (isLogin) {
      refreshPgcFollow();
    }
  }
}
