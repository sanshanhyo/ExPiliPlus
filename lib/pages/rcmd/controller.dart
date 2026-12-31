import 'package:yuri/services/lua/lua_public_video.dart';
import 'package:yuri/services/lua/lua_content.dart';

import 'dart:async';

import 'package:yuri/features/recommendations/desktop_recommendation_session.dart';
import 'package:yuri/features/recommendations/mobile_recommendation_session.dart';
import 'package:yuri/features/recommendations/recommendation_repository.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/common/rcmd_source.dart';
import 'package:yuri/models/model_video.dart';
import 'package:yuri/pages/common/common_controller.dart' show RefreshImplMixin;
import 'package:yuri/pages/common/common_list_controller.dart';
import 'package:yuri/services/lua/lua_video_hooks.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/extension/scroll_controller_ext.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:get/get.dart';

export 'package:yuri/features/recommendations/recommendation_repository.dart'
    show RecommendationPageFetcher, RecommendationFollowerLookup;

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
       _repository = RecommendationRepository(
         fetchPage: fetchPage,
         lookupFollowers: lookupFollowers,
       ),
       rcmdSource = source ?? Pref.rcmdSource,
       _minUpFollowerCount =
           minUpFollowerCount ?? Pref.minUpFollowerCountForRecommend;

  final RecommendationRepository _repository;
  late final _mobile = MobileRecommendationSession<BaseVideoItemModel>();
  int _minUpFollowerCount;
  bool _closed = false;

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
  // Loading another page must not push the user's trailing shelves forever
  // beyond the viewport. Record the original, post-filter page boundary.
  int firstMobileBatchLength = 0;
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
  int _desktopRevision = 0;
  List<BaseVideoItemModel>? _visibleDesktopItems;
  int _visibleAppendRevision = 0;
  late final DesktopRecommendationSession<BaseVideoItemModel> _desktopSession =
      DesktopRecommendationSession(
        fetchPage: _fetchDesktopPage,
        itemKey: RecommendationRepository.itemKey,
        onChanged: _publishDesktopState,
        onFillStarted: _desktopLookupTime.reset,
      );

  bool get followerFilterPaused => !useDesktopFeed && _mobile.paused;

  @override
  bool get isEnd => followerFilterPaused;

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
    if (_closed || !useDesktopFeed) return;
    unawaited(
      _desktopSession.configureViewport(
        columns: columns,
        viewportHeight: viewportHeight,
        itemExtent: itemExtent,
      ),
    );
  }

  Future<void> ensureDesktopBuffer() {
    if (_closed || !useDesktopFeed || _desktopSession.isLoading) {
      return Future.value();
    }
    return _desktopSession.ensureBuffer(
      nearEnd:
          !scrollController.hasClients ||
          scrollController.position.extentAfter <=
              scrollController.position.viewportDimension,
    );
  }

  Future<void> desktopRetry() =>
      _desktopSession.retryViewport(keepHistory: enableSaveLastData);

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
      // The footer observes its own status fields. Only invalidate the grid
      // for a batch swap or an append to its existing mutable list.
      final revision = session.active!.appendRevision;
      if (!identical(loadingState.rawValue.dataOrNull, session.items)) {
        loadingState.value = Success(session.items);
      } else if (_visibleAppendRevision != revision) {
        loadingState.refresh();
      }
      _visibleAppendRevision = revision;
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

  Future<List<BaseVideoItemModel>> _filterVideos(
    List<BaseVideoItemModel> items,
    bool Function() current,
  ) async {
    final legacy = await filterLuaRecommendations(items, current);
    if (!current() || !LuaContent.has('recommend')) return legacy;
    return LuaPublicVideo.apply('recommend', legacy, stillCurrent: current);
  }

  Future<List<BaseVideoItemModel>> _fetchDesktopPage(int page) async {
    final minimum = _minUpFollowerCount;
    final revision = _desktopRevision;
    final items = await _repository.load(rcmdSource, page);
    if (_closed || revision != _desktopRevision) return const [];
    final filtered = await _repository.filterFollowers(
      items,
      minimum,
      _desktopLookupTime,
    );
    bool current() => !_closed && revision == _desktopRevision;
    if (!current()) return const [];
    final result = await _filterVideos(filtered, current);
    return current() ? result : const [];
  }

  @override
  Future<LoadingState<List<BaseVideoItemModel>>> customGetData() =>
      _repository.fetchPage(rcmdSource, page);

  @override
  Future<void> queryData([bool isRefresh = true]) async {
    if (_closed) return;
    if (useDesktopFeed) {
      return isRefresh ? onRefresh() : ensureDesktopBuffer();
    }
    if (isLoading || (!isRefresh && _mobile.paused)) return;
    final source = rcmdSource;
    final minimum = _minUpFollowerCount;
    final budget = Stopwatch();
    isLoading = true;
    try {
      bool current() =>
          !_closed && source == rcmdSource && minimum == _minUpFollowerCount;
      await _mobile.load(
        refresh: isRefresh,
        filterEnabled:
            minimum > 0 ||
            LuaService.instance.hasHook('filter') ||
            LuaContent.has('recommend'),
        stillCurrent: current,
        fetch: (page) => _repository.load(source, page),
        filter: (items) async {
          final filtered = await _repository.filterFollowers(
            items,
            minimum,
            budget,
          );
          if (!current()) return const [];
          return _filterVideos(filtered, current);
        },
        previous: () =>
            enableSaveLastData ? loadingState.value.dataOrNull : null,
        publish: (items, boundary) {
          page = _mobile.nextPage;
          if (isRefresh) {
            firstMobileBatchLength = boundary ?? items.length;
            lastRefreshAt = boundary != null && savedRcmdTip ? boundary : null;
            loadingState.value = Success(items);
          } else if (loadingState.value case Success(:final response)) {
            response?.addAll(items);
            loadingState.refresh();
          }
        },
        onError: (error) {
          page = _mobile.nextPage;
          if (isRefresh && !handleError(error.toString())) {
            loadingState.value = error is Error
                ? error
                : Error(error.toString());
          }
        },
      );
    } finally {
      isLoading = _mobile.isLoading;
    }
  }

  @override
  bool handleError(String? errMsg) =>
      enableSaveLastData &&
      (loadingState.value.dataOrNull?.isNotEmpty ?? false);

  Future<void> _refresh({required bool clearPrevious}) async {
    final pending = _mobile.reset();
    page = 0;
    lastRefreshAt = null;
    if (clearPrevious) {
      loadingState.value = LoadingState.loading();
    } else {
      loadingState.refresh();
    }
    if (!await pending || _closed) return;
    isLoading = _mobile.isLoading;
    await queryData();
  }

  Future<void> reloadAfterSetup() {
    if (_closed || !useDesktopFeed) return Future.value();
    rcmdSource = Pref.rcmdSource;
    _minUpFollowerCount = Pref.minUpFollowerCountForRecommend;
    enableSaveLastData = Pref.enableSaveLastData;
    RecommendationRepository.reloadFilters();
    return onReload();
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
    _mobile.paused = false;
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
    if (_desktopSession.isRefreshing) return Future.value();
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
    if (!useDesktopFeed) _mobile.dispose();
    desktopRefresh.dispose();
    if (useDesktopFeed) _desktopSession.dispose();
    super.onClose();
  }
}
