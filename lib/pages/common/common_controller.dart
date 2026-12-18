import 'dart:async';

import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/utils/extension/scroll_controller_ext.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:flutter/widgets.dart' show ScrollController, GlobalKey;
import 'package:get/get.dart';

mixin RefreshImplMixin on ScrollOrRefreshMixin {
  @override
  final GlobalKey<RefreshIndicatorState> refreshKey = .new();

  @override
  Future<void> showRefresh() => refreshKey.currentState?.show() ?? onRefresh();
}

mixin ScrollOrRefreshMixin {
  ScrollController get scrollController;

  GlobalKey<RefreshIndicatorState>? get refreshKey => null;

  void animateToTop() => scrollController.animToTop();

  Future<void> onRefresh();

  Future<void> showRefresh() => onRefresh();

  void toTopOrRefresh() {
    if (scrollController.hasClients) {
      if (scrollController.position.pixels == 0) {
        EasyThrottle.throttle(
          'topOrRefresh',
          const Duration(milliseconds: 500),
          showRefresh,
        );
      } else {
        animateToTop();
      }
    }
  }
}

abstract class CommonController<R, T> extends GetxController
    with ScrollOrRefreshMixin {
  @override
  final ScrollController scrollController = ScrollController();

  bool isLoading = false;
  int _requestGeneration = 0;
  int get requestGeneration => _requestGeneration;

  /// A refresh supersedes any pending request; pagination is single-flight.
  /// Keep the generation check next to the write so a stale failure cannot
  /// clear a newer request's loading flag or replace its data.
  Future<void> runPageRequest({
    required bool isRefresh,
    required void Function(LoadingState<R>) publish,
    required void Function(Object) onError,
  }) async {
    if (isClosed || (!isRefresh && isLoading)) return;
    final generation = ++_requestGeneration;
    isLoading = true;
    try {
      final result = await customGetData();
      if (!isClosed && generation == _requestGeneration) publish(result);
    } catch (error) {
      if (!isClosed && generation == _requestGeneration) onError(error);
    } finally {
      if (generation == _requestGeneration) isLoading = false;
    }
  }

  Rx<LoadingState> get loadingState;

  Future<LoadingState<R>> customGetData();

  Future<void> queryData([bool isRefresh = true]);

  bool customHandleResponse(bool isRefresh, Success<R> response) {
    return false;
  }

  bool handleError(String? errMsg) {
    return false;
  }

  @override
  Future<void> onRefresh() {
    return queryData();
  }

  Future<void> onLoadMore() {
    return queryData(false);
  }

  Future<void> onReload() {
    return onRefresh();
  }

  @override
  void onClose() {
    scrollController.dispose();
    super.onClose();
  }
}
