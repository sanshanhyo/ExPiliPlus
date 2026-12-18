import 'dart:async' show StreamSubscription, Timer, unawaited;

import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/search.dart';
import 'package:ex_piliplus/models/common/search/article_search_type.dart';
import 'package:ex_piliplus/models/common/search/search_type.dart';
import 'package:ex_piliplus/models/common/search/user_search_type.dart';
import 'package:ex_piliplus/models/common/search/video_search_type.dart';
import 'package:ex_piliplus/models/search/result.dart';
import 'package:ex_piliplus/pages/common/common_list_controller.dart';
import 'package:ex_piliplus/pages/search_result/controller.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/scroll_controller_ext.dart';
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
      if (results.desktop) {
        _refreshListener = results.refreshIndex.listen((index) {
          if (index == searchType.index && !isClosed) unawaited(onReload());
        });
      }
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
  Future<LoadingState<R>> customGetData() => SearchHttp.searchByType<R>(
    searchType: searchType_,
    keyword: keyword,
    page: page,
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
