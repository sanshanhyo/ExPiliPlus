import 'dart:async';
import 'dart:math' as math;

import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/video.dart';
import 'package:ex_piliplus/models/common/rcmd_source.dart';
import 'package:ex_piliplus/models/model_rec_video_item.dart';
import 'package:ex_piliplus/models/model_video.dart';
import 'package:ex_piliplus/pages/common/common_controller.dart'
    show RefreshImplMixin;
import 'package:ex_piliplus/pages/common/common_list_controller.dart';
import 'package:ex_piliplus/pages/rcmd/desktop_recommendation_session.dart';
import 'package:ex_piliplus/services/up_follower_lookup.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/scroll_controller_ext.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/recommend_filter.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:get/get.dart';

typedef RecommendationPageFetcher =
    Future<LoadingState<List<BaseVideoItemModel>>> Function(
      RcmdSource source,
      int page,
    );

typedef RecommendationFollowerLookup = Future<Map<int, int>> Function(
  Iterable<int> mids, {
  Duration? timeout,
});

class RcmdController
    extends CommonListController<List<BaseVideoItemModel>, BaseVideoItemModel>
    with RefreshImplMixin {
  RcmdController({
    RecommendationPageFetcher? fetchPage,
    RecommendationFollowerLookup? lookupFollowers,
    RcmdSource? source,
    int? minUpFollowerCount,
    bool? useDesktopFeed,
  }) : useDesktopFeed = useDesktopFeed ?? PlatformUtils.isDesktop,
       _fetchPage = fetchPage ?? _fetchRecommendationPage,
       _lookupFollowers =
           lookupFollowers ?? UpFollowerLookup.instance.getFollowerCounts,
       rcmdSource = source ?? Pref.rcmdSource,
       _minUpFollowerCount =
           minUpFollowerCount ?? Pref.minUpFollowerCountForRecommend;

  static const _maxFollowerFilterPages = 3;
  static const _followerLookupBudget = Duration(seconds: 2);

  final RecommendationPageFetcher _fetchPage;
  final RecommendationFollowerLookup _lookupFollowers;
  int _minUpFollowerCount;
  int _generation = 0;
  bool _closed = false;
  bool _followerFilterPaused = false;
  Future<void>? _activeRequest;

  final bool useDesktopFeed;
  final desktopRefresh = ValueNotifier(0);

  late bool _enableSaveLastData = Pref.enableSaveLastData;

  bool get enableSaveLastData => _enableSaveLastData;

  set enableSaveLastData(bool value) {
    _enableSaveLastData = value;
    if (useDesktopFeed) {
      _desktopSession.setHistoryEnabled(value);
    }
  }

  /// 可在设置页切换后立即生效，无需重启
  RcmdSource rcmdSource;

  int? lastRefreshAt;
  late bool savedRcmdTip = Pref.savedRcmdTip;

  final RxBool desktopCanGoBack = false.obs;
  final RxBool desktopCanGoForward = false.obs;
  final RxBool desktopLoading = false.obs;
  final RxBool desktopRefreshing = false.obs;
  final _desktopError = Rxn<Error>();

  String desktopErrorText(String fallback) {
    final error = _desktopError.value;
    if (error == null) return '';
    final message = error.errMsg;
    return message == null || message.isEmpty ? fallback : message;
  }

  final RxBool desktopPausedOnEmpty = false.obs;
  final RxBool desktopPausedOnLimit = false.obs;

  final _desktopLookupTime = Stopwatch();
  int _desktopScreenCount = 12;
  bool _desktopViewportConfigured = false;
  int _desktopRevision = 0;
  List<BaseVideoItemModel>? _visibleDesktopItems;
  late final DesktopRecommendationSession<BaseVideoItemModel> _desktopSession =
      DesktopRecommendationSession(
        fetchPage: _fetchDesktopPage,
        itemKey: _desktopItemKey,
        onChanged: _publishDesktopState,
        onFillStarted: _desktopLookupTime.reset,
      );

  bool get followerFilterPaused => _followerFilterPaused;

  @override
  bool get isEnd => _followerFilterPaused;

  @override
  void onInit() {
    super.onInit();
    Accounts.recommendRevision.addListener(_onRecommendationRoleChanged);
    page = 0;
    queryData();
  }

  void _onRecommendationRoleChanged() {
    if (_closed) return;
    // Reset synchronously so Back cannot expose the previous account while
    // its HTTP request is being drained.
    _visibleDesktopItems = null;
    unawaited(onReload());
  }

  void setDesktopPrefetchEnabled(bool enabled) {
    if (!_closed && useDesktopFeed) {
      unawaited(_desktopSession.setPrefetchEnabled(enabled));
    }
  }

  /// Called with the actual grid dimensions, including the selected density.
  void configureDesktopViewport({
    required int columns,
    required double viewportHeight,
    required double itemExtent,
  }) {
    if (!useDesktopFeed ||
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
    if (!useDesktopFeed || _desktopSession.isLoading) {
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
    if (_closed) return;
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
    _desktopError.value = switch (session.error) {
      null => null,
      final Error error => error,
      _ => const Error(null),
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
          if (_closed ||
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
      loadingState.value = _desktopError.value!;
    } else if (session.isLoading) {
      loadingState.value = LoadingState.loading();
    } else {
      loadingState.value = const Success([]);
    }
  }

  static String? _desktopItemKey(BaseVideoItemModel item) {
    final aid = item.aid;
    if (aid != null && aid > 0) return 'av:$aid';
    final bvid = item.bvid;
    if (bvid != null && bvid.isNotEmpty) return 'bv:$bvid';
    final uri = item is BaseRcmdVideoItemModel ? item.uri : null;
    return uri == null || uri.isEmpty ? null : 'uri:$uri';
  }

  Future<List<BaseVideoItemModel>> _fetchDesktopPage(int page) async {
    final source = rcmdSource;
    final minimum = _minUpFollowerCount;
    final revision = _desktopRevision;
    final result = await _fetchPage(source, page);
    if (_closed || revision != _desktopRevision) return const [];
    return switch (result) {
      Success(:final response) => _filterFollowers(
        response,
        minimum,
        _desktopLookupTime,
      ),
      final Error error => throw error,
      _ => throw const Error(null),
    };
  }

  static Future<LoadingState<List<BaseVideoItemModel>>>
  _fetchRecommendationPage(
    RcmdSource source,
    int page,
  ) {
    return switch (source) {
      RcmdSource.app => VideoHttp.rcmdVideoListApp(freshIdx: page),
      // 桌面端：与官方 Windows 客户端一致，每次请求 30 条
      RcmdSource.desktop => VideoHttp.rcmdVideoList(
        freshIdx: page,
        ps: 30,
        desktop: true,
      ),
      RcmdSource.web => VideoHttp.rcmdVideoList(freshIdx: page, ps: 20),
    };
  }

  @override
  Future<LoadingState<List<BaseVideoItemModel>>> customGetData() =>
      _fetchPage(rcmdSource, page);

  bool _isCurrent(int generation, RcmdSource source, int minimum) =>
      !_closed &&
      generation == _generation &&
      source == rcmdSource &&
      minimum == _minUpFollowerCount;

  Future<List<BaseVideoItemModel>> _filterFollowers(
    List<BaseVideoItemModel> items,
    int minimum,
    Stopwatch lookupTime,
  ) async {
    if (minimum <= 0 || items.isEmpty) return items;
    final mids = items
        .map((item) => item.owner.mid)
        .whereType<int>()
        .where((mid) => mid > 0)
        .toSet();
    if (mids.isEmpty) return items;
    final remaining = _followerLookupBudget - lookupTime.elapsed;
    Map<int, int> counts;
    lookupTime.start();
    try {
      counts = await _lookupFollowers(
        mids,
        timeout: remaining.isNegative ? Duration.zero : remaining,
      );
    } catch (_) {
      // A failed statistics lookup must not make the recommendation feed vanish.
      return items;
    } finally {
      lookupTime.stop();
    }
    return items.where((item) {
      final followers = counts[item.owner.mid];
      return followers == null || followers < 0 || followers >= minimum;
    }).toList();
  }

  @override
  Future<void> queryData([bool isRefresh = true]) {
    if (useDesktopFeed) {
      return isRefresh ? onRefresh() : ensureDesktopBuffer();
    }
    if (_closed || isLoading || (!isRefresh && _followerFilterPaused)) {
      return Future.value();
    }
    isLoading = true;
    final request = _queryData(
      isRefresh: isRefresh,
      generation: _generation,
      source: rcmdSource,
      minimum: _minUpFollowerCount,
      firstPage: page,
    );
    _activeRequest = request;
    return request;
  }

  Future<void> _queryData({
    required bool isRefresh,
    required int generation,
    required RcmdSource source,
    required int minimum,
    required int firstPage,
  }) async {
    var nextPage = firstPage;
    final lookupTime = Stopwatch();
    try {
      var items = <BaseVideoItemModel>[];
      final attempts = minimum > 0 ? _maxFollowerFilterPages : 1;
      for (var attempt = 0; attempt < attempts; attempt++) {
        final result = await _fetchPage(source, nextPage);
        if (!_isCurrent(generation, source, minimum)) return;
        if (result case Success(:final response)) {
          // Retain the previous no-filter empty-page behavior. With follower
          // filtering, every fetched page is consumed even when none survive.
          if (minimum > 0 || response.isNotEmpty) nextPage++;
          items = await _filterFollowers(response, minimum, lookupTime);
          if (!_isCurrent(generation, source, minimum)) return;
          if (items.isNotEmpty || minimum <= 0) break;
        } else {
          page = nextPage;
          if (isRefresh && !handleError(result.toString())) {
            loadingState.value = result;
          }
          return;
        }
      }

      if (items.isNotEmpty &&
          isRefresh &&
          firstPage == 0 &&
          enableSaveLastData) {
        final previous = loadingState.value.dataOrNull;
        if (previous != null && previous.isNotEmpty) {
          final retained = await _filterFollowers(
            previous.length > 200 ? previous.take(50).toList() : previous,
            minimum,
            lookupTime,
          );
          if (!_isCurrent(generation, source, minimum)) return;
          if (retained.isNotEmpty) {
            if (savedRcmdTip) lastRefreshAt = items.length;
            items.addAll(retained);
          }
        }
      }
      page = nextPage;
      _followerFilterPaused = minimum > 0 && items.isEmpty;
      if (isRefresh) {
        loadingState.value = Success(items);
      } else if (loadingState.value case Success(:final response)) {
        response?.addAll(items);
        loadingState.refresh();
      }
    } catch (error) {
      if (!_isCurrent(generation, source, minimum)) return;
      page = nextPage;
      if (isRefresh && !handleError(error.toString())) {
        loadingState.value = Error(error.toString());
      }
    } finally {
      isLoading = false;
      _activeRequest = null;
    }
  }

  @override
  bool handleError(String? errMsg) =>
      enableSaveLastData &&
      (loadingState.value.dataOrNull?.isNotEmpty ?? false);

  Future<void> _refresh({required bool clearPrevious}) async {
    final generation = ++_generation;
    page = 0;
    isEnd = false;
    lastRefreshAt = null;
    _followerFilterPaused = false;
    if (clearPrevious) {
      loadingState.value = LoadingState.loading();
    } else {
      loadingState.refresh();
    }
    // Finish the superseded request before starting another. Rapid setting or
    // source changes only launch the latest refresh, and never publish old data.
    await _activeRequest;
    if (_closed || generation != _generation) return;
    await queryData();
  }

  Future<void> reloadAfterSetup() {
    if (_closed || !useDesktopFeed) return Future.value();
    rcmdSource = Pref.rcmdSource;
    _minUpFollowerCount = Pref.minUpFollowerCountForRecommend;
    enableSaveLastData = Pref.enableSaveLastData;
    RecommendFilter.minDurationForRcmd = Pref.minDurationForRcmd;
    RecommendFilter.minPlayForRcmd = Pref.minPlayForRcmd;
    RecommendFilter.minLikeRatioForRecommend = Pref.minLikeRatioForRecommend;
    RecommendFilter.exemptFilterForFollowed = Pref.exemptFilterForFollowed;
    RecommendFilter.applyFilterToRelatedVideos =
        Pref.applyFilterToRelatedVideos;
    RecommendFilter.rcmdRegExp = _importedPattern(Pref.banWordForRecommend);
    RecommendFilter.enableFilter =
        RecommendFilter.rcmdRegExp.pattern.isNotEmpty;
    VideoHttp.zoneRegExp = _importedPattern(Pref.banWordForZone);
    VideoHttp.enableFilter = VideoHttp.zoneRegExp.pattern.isNotEmpty;
    return onReload();
  }

  static RegExp _importedPattern(String pattern) {
    try {
      return RegExp(pattern, caseSensitive: false);
    } on FormatException {
      return RegExp(RegExp.escape(pattern), caseSensitive: false);
    }
  }

  Future<void> applyFollowerThreshold(int value) async {
    final minimum = value < 0 ? 0 : value;
    if (_minUpFollowerCount == minimum) return;
    _minUpFollowerCount = minimum;
    await onReload();
  }

  bool get desktopFollowerFilterPaused =>
      _minUpFollowerCount > 0 && desktopPausedOnEmpty.value;

  Future<void> loadNextRecommendations() {
    if (_closed || isLoading) return Future.value();
    final hasItems = loadingState.value.dataOrNull?.isNotEmpty ?? false;
    _followerFilterPaused = false;
    if (hasItems) {
      loadingState.refresh();
    } else {
      loadingState.value = LoadingState.loading();
    }
    return queryData(!hasItems);
  }

  @override
  Future<void> onRefresh() {
    if (!useDesktopFeed) return _refresh(clearPrevious: false);
    if (_desktopSession.isLoading) return Future.value();
    _saveDesktopOffset();
    return _refreshDesktop();
  }

  Future<void> _refreshDesktop() {
    desktopRefresh.value++;
    return _desktopSession.refresh(keepHistory: enableSaveLastData);
  }

  @override
  Future<void> onReload() async {
    if (!useDesktopFeed) return _refresh(clearPrevious: true);
    final revision = ++_desktopRevision;
    await _desktopSession.reset();
    if (_closed || revision != _desktopRevision) return;
    _visibleDesktopItems = null;
    await _refreshDesktop();
  }

  void toTopAndRefresh() {
    if (useDesktopFeed) {
      unawaited(onRefresh());
      return;
    }
    scrollController.jumpToTop();
    showRefresh();
  }

  @override
  void onClose() {
    Accounts.recommendRevision.removeListener(_onRecommendationRoleChanged);
    _closed = true;
    _generation++;
    desktopRefresh.dispose();
    if (useDesktopFeed) _desktopSession.dispose();
    super.onClose();
  }
}
