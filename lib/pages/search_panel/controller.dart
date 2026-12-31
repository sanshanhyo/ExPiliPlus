import 'package:yuri/services/lua/lua_public_video.dart';
import 'package:yuri/services/lua/lua_content.dart';

import 'dart:async' show StreamSubscription, Timer, unawaited;

import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/search.dart';
import 'package:yuri/models/common/search/article_search_type.dart';
import 'package:yuri/models/common/search/search_type.dart';
import 'package:yuri/models/common/search/user_search_type.dart';
import 'package:yuri/models/common/search/video_search_type.dart';
import 'package:yuri/models/search/result.dart';
import 'package:yuri/pages/common/common_list_controller.dart';
import 'package:yuri/pages/search_result/controller.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/extension/scroll_controller_ext.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class SearchPanelController<R extends SearchNumData<T>, T>
    extends CommonListController<R, T> {
  SearchPanelController({
    required this.keyword,
    required this.searchType,
    required this.tag,
  });
  final String tag;
  final String keyword;
  final SearchType searchType;
  SearchType get searchType_ => searchType;

  // sort
  // common
  String order = '';

  // video
  VideoDurationType? videoDurationType; // int duration
  VideoZoneType? videoZoneType; // int? tids;
  int? pubBegin;
  int? pubEnd;

  // user
  Rx<UserOrderType>? userOrderType;
  Rx<UserType>? userType;

  // article
  Rx<ArticleZoneType>? articleZoneType; // int? categoryId;

  SearchResultController? searchResultController;

  void onSortSearch({
    bool getBack = true,
    String? label,
  }) {
    if (getBack) Get.back();
    SmartDialog.dismiss();
    if (label != null) {
      SmartDialog.showToast(Get.context!.l10n.searchFilteredBy(label));
    }
    SmartDialog.showLoading(msg: 'loading');
    onReload().whenComplete(SmartDialog.dismiss);
  }

  StreamSubscription? _listener;
  StreamSubscription? _refreshListener;

  void cancelListener() {
    _listener?.cancel();
    _refreshListener?.cancel();
  }

  @override
  void onInit() {
    super.onInit();
    try {
      final results = Get.find<SearchResultController>(tag: tag);
      searchResultController = results;
      _listener = results.toTopIndex.listen((index) {
        if (index == searchType.index) {
          scrollController.animToTop();
        }
      });
      _refreshListener = results.refreshIndex.listen((index) {
        if (index == searchType.index && !isClosed) unawaited(onReload());
      });
    } catch (_) {}
    queryData();
  }

  @override
  List<T>? getDataList(R response) {
    return response.list;
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<R> response) {
    final results = searchResultController;
    if (isRefresh && !isClosed && results != null && !results.isClosed) {
      results.count[searchType.index] = response.response.numResults ?? 0;
    }
    return false;
  }

  bool get isActivePanel {
    final result = searchResultController;
    return !isClosed &&
        (result == null ||
            !result.desktop ||
            (!result.isClosed && result.activeCategory == searchType));
  }

  @override
  Future<void> onLoadMore() =>
      isActivePanel ? super.onLoadMore() : Future.value();

  String? gaiaVtoken;

  Timer? _timer;
  void _stopTimer() {
    if (_timer != null) {
      _timer!.cancel();
      _timer = null;
    }
  }

  @override
  Future<LoadingState<R>> customGetData() {
    final first = page;
    final type = searchType_;
    final generation = requestGeneration;
    bool current() => !isClosed && generation == requestGeneration;
    SearchVideoData? combined;
    Future<LoadingState<R>> fetch(int n) async {
      final result = await SearchHttp.searchByType<R>(
        searchType: type == .all && n != first ? .video : type,
        keyword: keyword,
        page: n,
        order: order,
        duration: videoDurationType?.index,
        tids: videoZoneType?.tids,
        orderSort: userOrderType?.value.orderSort,
        userType: userType?.value.index,
        categoryId: articleZoneType?.value.categoryId,
        pubBegin: pubBegin,
        pubEnd: pubEnd,
        gaiaVtoken: gaiaVtoken,
        onSuccess: _onSuccess,
      );
      final Object? data = result.dataOrNull;
      if (type == .all &&
          data is SearchVideoData &&
          current() &&
          LuaContent.has('search')) {
        if (n == first) {
          combined = data;
          final users = data.searchUser;
          if (users != null) {
            data.searchUser = await LuaPublicVideo.apply(
              'search',
              users,
              stillCurrent: current,
            );
            final videos = [for (final user in data.searchUser!) ...?user.res];
            if (videos.isNotEmpty && current()) {
              final selected = await LuaPublicVideo.apply(
                'search',
                videos,
                stillCurrent: current,
              );
              for (final user in data.searchUser!) {
                final originals = user.res?.toSet();
                if (originals != null) {
                  user.res = selected.where(originals.contains).toList();
                }
              }
            }
          }
        } else if (combined != null) {
          data
            ..searchUser = combined!.searchUser
            ..searchMedia = combined!.searchMedia
            ..searchActivity = combined!.searchActivity
            ..searchEsports = combined!.searchEsports;
        }
      }
      return result;
    }

    if ((type != .all && type != .video && type != .bili_user) ||
        !LuaContent.has('search')) {
      return fetch(first);
    }
    return LuaPublicVideo.page<R, T>(
      source: 'search',
      first: first,
      fetch: fetch,
      rows: (data) => data.list,
      replace: (data, items) => data..list = items,
      current: current,
      consumed: consumeFilteredPage,
      hasMore: (data, n) =>
          data.numResults == null || n * 20 < data.numResults!,
    );
  }

  void _onSuccess(String gaiaVtoken) {
    if (!isActivePanel) return;
    this.gaiaVtoken = gaiaVtoken;
    SmartDialog.showLoading(onDismiss: _stopTimer);
    _timer = Timer(const Duration(milliseconds: 500), _onRequery);
  }

  void _onRequery() {
    _stopTimer();
    SmartDialog.dismiss(status: .loading);
    if (isActivePanel) queryData(page == 1);
  }

  @override
  Future<void> onReload() {
    scrollController.jumpToTop();
    return super.onReload();
  }

  @override
  void onClose() {
    cancelListener();
    _stopTimer();
    super.onClose();
  }
}
