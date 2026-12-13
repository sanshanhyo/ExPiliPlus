import 'dart:async';
import 'dart:math' as math;

import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/video.dart';
import 'package:ex_piliplus/models/common/rcmd_source.dart';
import 'package:ex_piliplus/models/model_rec_video_item.dart';
import 'package:ex_piliplus/pages/common/common_controller.dart'
    show RefreshImplMixin;
import 'package:ex_piliplus/pages/common/common_list_controller.dart';
import 'package:ex_piliplus/pages/rcmd/desktop_recommendation_session.dart';
import 'package:ex_piliplus/utils/extension/scroll_controller_ext.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:get/get.dart';

class RcmdController extends CommonListController with RefreshImplMixin {
  late bool _enableSaveLastData = Pref.enableSaveLastData;

  bool get enableSaveLastData => _enableSaveLastData;

  set enableSaveLastData(bool value) {
    _enableSaveLastData = value;
    if (PlatformUtils.isDesktop) {
      _desktopSession.setHistoryEnabled(value);
    }
  }

  /// 可在设置页切换后立即生效，无需重启
  RcmdSource rcmdSource = Pref.rcmdSource;

  int? lastRefreshAt;
  late bool savedRcmdTip = Pref.savedRcmdTip;

  final RxBool desktopCanGoBack = false.obs;
  final RxBool desktopCanGoForward = false.obs;
  final RxBool desktopLoading = false.obs;
  final RxBool desktopRefreshing = false.obs;
  final RxString desktopError = ''.obs;
  final RxBool desktopPausedOnEmpty = false.obs;
  final RxBool desktopPausedOnLimit = false.obs;

  int _desktopScreenCount = 12;
  bool _desktopViewportConfigured = false;
  int _desktopRevision = 0;
  bool _desktopClosed = false;
  List<BaseRcmdVideoItemModel>? _visibleDesktopItems;
  late final DesktopRecommendationSession<BaseRcmdVideoItemModel>
  _desktopSession = DesktopRecommendationSession(
    fetchPage: _fetchDesktopPage,
    itemKey: _desktopItemKey,
    onChanged: _publishDesktopState,
  );

  @override
  bool get isEnd => false;

  @override
  void onInit() {
    super.onInit();
    page = 0;
    queryData();
  }

  /// Called with the actual grid dimensions, including the selected density.
  void configureDesktopViewport({
    required int columns,
    required double viewportHeight,
    required double itemExtent,
  }) {
    if (!PlatformUtils.isDesktop ||
        columns < 1 ||
        !viewportHeight.isFinite ||
        !itemExtent.isFinite ||
        viewportHeight <= 0 ||
        itemExtent <= 0) {
      return;
    }
    final rows = (viewportHeight / itemExtent).ceil().clamp(1, 12);
    final screenCount = (columns * rows).clamp(1, 120);
    final changed =
        !_desktopViewportConfigured || screenCount != _desktopScreenCount;
    _desktopViewportConfigured = true;
    _desktopScreenCount = screenCount;
    _desktopSession.minimumItemCount = (screenCount * 2).clamp(12, 120);
    if (changed && !_desktopSession.isLoading) {
      unawaited(_desktopSession.fillTo(_desktopSession.minimumItemCount));
    }
  }

  /// The view calls this about one viewport before reaching the bottom.
  Future<void> ensureDesktopBuffer() {
    if (!PlatformUtils.isDesktop || _desktopSession.isLoading) {
      return Future.value();
    }
    if (_desktopSession.items.length < _desktopSession.minimumItemCount) {
      return _desktopSession.fillTo(_desktopSession.minimumItemCount);
    }
    if (scrollController.hasClients &&
        scrollController.position.extentAfter >
            scrollController.position.viewportDimension) {
      return Future.value();
    }
    return _desktopSession.fillTo(
      _desktopSession.items.length + _desktopScreenCount,
    );
  }

  Future<void> desktopRetry() {
    return _desktopSession.retry(
      keepHistory: enableSaveLastData,
      targetCount: math.max(
        _desktopSession.minimumItemCount,
        _desktopSession.items.length + _desktopScreenCount,
      ),
    );
  }

  void desktopPrevious() {
    _saveDesktopOffset();
    _desktopSession.previous();
  }

  void desktopNext() {
    _saveDesktopOffset();
    _desktopSession.next();
  }

  void _saveDesktopOffset() {
    if (scrollController.hasClients) {
      _desktopSession.active?.scrollOffset = scrollController.offset;
    }
  }

  void _publishDesktopState() {
    if (_desktopClosed) return;
    final session = _desktopSession;
    isLoading = session.isLoading;
    page = session.active?.nextPage ?? 0;
    lastRefreshAt = null;
    desktopLoading.value = session.isLoading;
    desktopRefreshing.value = session.isRefreshing;
    desktopCanGoBack.value = session.canGoBack;
    desktopCanGoForward.value = session.canGoForward;
    desktopPausedOnEmpty.value = session.pausedOnEmpty;
    desktopPausedOnLimit.value = session.pausedOnLimit;
    desktopError.value = switch (session.error) {
      null => '',
      _DesktopRecommendationError error => error.toString(),
      _ => '请求推荐失败，请重试',
    };
    if (session.items.isNotEmpty) {
      loadingState
        ..value = Success(session.items)
        ..refresh();
      if (!identical(_visibleDesktopItems, session.items)) {
        _visibleDesktopItems = session.items;
        final items = session.items;
        final offset = session.active?.scrollOffset ?? 0;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_desktopClosed ||
              !identical(_desktopSession.items, items) ||
              !scrollController.hasClients) {
            return;
          }
          scrollController.jumpTo(
            offset.clamp(0, scrollController.position.maxScrollExtent),
          );
        });
      }
    } else if (session.error != null) {
      loadingState.value = Error(desktopError.value);
    } else if (session.isLoading) {
      loadingState.value = LoadingState.loading();
    } else {
      loadingState.value = const Success([]);
    }
  }

  static String? _desktopItemKey(BaseRcmdVideoItemModel item) {
    final aid = item.aid;
    if (aid != null && aid > 0) return 'av:$aid';
    final bvid = item.bvid;
    if (bvid != null && bvid.isNotEmpty) return 'bv:$bvid';
    final uri = item.uri;
    return uri == null || uri.isEmpty ? null : 'uri:$uri';
  }

  Future<List<BaseRcmdVideoItemModel>> _fetchDesktopPage(int page) async {
    final result = await _getRecommendations(rcmdSource, page);
    return switch (result) {
      Success(:final response) => List<BaseRcmdVideoItemModel>.from(
        response as List,
      ),
      Error(:final errMsg) => throw _DesktopRecommendationError(errMsg),
      _ => throw const _DesktopRecommendationError(null),
    };
  }

  @override
  Future<LoadingState> customGetData() {
    return _getRecommendations(rcmdSource, page);
  }

  Future<LoadingState> _getRecommendations(RcmdSource source, int freshIdx) {
    return switch (source) {
      RcmdSource.app => VideoHttp.rcmdVideoListApp(freshIdx: freshIdx),
      // 桌面端：与官方 Windows 客户端一致，每次请求 30 条
      RcmdSource.desktop => VideoHttp.rcmdVideoList(
        freshIdx: freshIdx,
        ps: 30,
        desktop: true,
      ),
      RcmdSource.web => VideoHttp.rcmdVideoList(freshIdx: freshIdx, ps: 20),
    };
  }

  @override
  Future<void> queryData([bool isRefresh = true]) {
    if (PlatformUtils.isDesktop) {
      return isRefresh ? onRefresh() : ensureDesktopBuffer();
    }
    return super.queryData(isRefresh);
  }

  @override
  bool handleError(String? errMsg) {
    return enableSaveLastData;
  }

  @override
  void handleListResponse(List dataList) {
    if (enableSaveLastData && page == 0) {
      if (loadingState.value case Success(:final response)) {
        if (response != null && response.isNotEmpty) {
          if (savedRcmdTip) {
            lastRefreshAt = dataList.length;
          }
          if (response.length > 200) {
            dataList.addAll(response.take(50));
          } else {
            dataList.addAll(response);
          }
        }
      }
    }
  }

  @override
  Future<void> onRefresh() {
    if (PlatformUtils.isDesktop) {
      if (_desktopSession.isLoading) return Future.value();
      _saveDesktopOffset();
      return _refreshDesktop();
    }
    page = 0;
    isEnd = false;
    return queryData();
  }

  Future<void> _refreshDesktop() {
    return _desktopSession.refresh(keepHistory: enableSaveLastData);
  }

  @override
  Future<void> onReload() async {
    if (!PlatformUtils.isDesktop) return super.onReload();
    final revision = ++_desktopRevision;
    await _desktopSession.reset();
    if (_desktopClosed || revision != _desktopRevision) return;
    _visibleDesktopItems = null;
    await _refreshDesktop();
  }

  void toTopAndRefresh() {
    if (PlatformUtils.isDesktop) {
      unawaited(onRefresh());
      return;
    }
    scrollController.jumpToTop();
    showRefresh();
  }

  @override
  void onClose() {
    _desktopClosed = true;
    if (PlatformUtils.isDesktop) _desktopSession.dispose();
    super.onClose();
  }
}

class _DesktopRecommendationError implements Exception {
  const _DesktopRecommendationError(this.message);

  final String? message;

  @override
  String toString() => message?.isNotEmpty == true ? message! : '请求推荐失败，请重试';
}
