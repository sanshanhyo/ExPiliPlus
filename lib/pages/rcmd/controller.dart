import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/video.dart';
import 'package:ex_piliplus/models/common/rcmd_source.dart';
import 'package:ex_piliplus/models/model_video.dart';
import 'package:ex_piliplus/pages/common/common_controller.dart'
    show RefreshImplMixin;
import 'package:ex_piliplus/pages/common/common_list_controller.dart';
import 'package:ex_piliplus/services/up_follower_lookup.dart';
import 'package:ex_piliplus/utils/extension/scroll_controller_ext.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';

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
  }) : _fetchPage = fetchPage ?? _fetchRecommendationPage,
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

  late bool enableSaveLastData = Pref.enableSaveLastData;

  /// 可在设置页切换后立即生效，无需重启
  RcmdSource rcmdSource;

  int? lastRefreshAt;
  late bool savedRcmdTip = Pref.savedRcmdTip;

  bool get followerFilterPaused => _followerFilterPaused;

  @override
  bool get isEnd => _followerFilterPaused;

  @override
  void onInit() {
    super.onInit();
    page = 0;
    queryData();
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

  Future<void> applyFollowerThreshold(int value) async {
    final minimum = value < 0 ? 0 : value;
    if (_minUpFollowerCount == minimum) return;
    _minUpFollowerCount = minimum;
    await _refresh(clearPrevious: true);
  }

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
  Future<void> onRefresh() => _refresh(clearPrevious: false);

  @override
  Future<void> onReload() => _refresh(clearPrevious: true);

  void toTopAndRefresh() {
    scrollController.jumpToTop();
    showRefresh();
  }

  @override
  void onClose() {
    _closed = true;
    _generation++;
    super.onClose();
  }
}
