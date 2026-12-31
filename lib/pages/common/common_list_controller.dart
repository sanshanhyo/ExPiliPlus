import 'package:yuri/http/loading_state.dart';
import 'package:yuri/pages/common/common_controller.dart';
import 'package:get/get.dart';

abstract class CommonListController<R, T> extends CommonController<R, T> {
  int page = 1;
  bool isEnd = false;
  bool get endIfNullOrEmpty => true;
  bool get hasFooter => false;

  // An empty projected page is not necessarily an empty server page. Pause
  // auto-paging after the filter budget until the user explicitly continues.
  bool filteredPagePending = false;
  int? _deferredGeneration;

  void consumeFilteredPage(int serverPage, bool pending) {
    page = serverPage;
    filteredPagePending = pending;
    _deferredGeneration = pending ? requestGeneration : null;
  }

  @override
  Future<void> onLoadMore() =>
      filteredPagePending ? Future.value() : super.onLoadMore();

  Future<void> resumeFilteredPage() {
    if (!filteredPagePending || isLoading || isClosed) return Future.value();
    return queryData(false);
  }

  @override
  Rx<LoadingState<List<T>?>> loadingState =
      LoadingState<List<T>?>.loading().obs;

  void handleListResponse(List<T> dataList) {}

  List<T>? getDataList(R response) {
    return response as List<T>?;
  }

  void checkIsEnd(int length) {}

  @override
  Future<void> queryData([bool isRefresh = true]) {
    if (!isRefresh && isEnd) return Future.value();
    final previouslyPaused = filteredPagePending;
    if (isRefresh) filteredPagePending = false;
    return runPageRequest(
      isRefresh: isRefresh,
      publish: (res) {
        if (res case Success(:final response)) {
          if (!customHandleResponse(isRefresh, res)) {
            final dataList = getDataList(response);
            if (dataList == null || dataList.isEmpty) {
              if (filteredPagePending &&
                  _deferredGeneration == requestGeneration &&
                  dataList != null) {
                page++;
                if (isRefresh) {
                  loadingState.value = Success(dataList);
                } else {
                  loadingState.refresh();
                }
                return;
              }
              filteredPagePending = false;
              if (endIfNullOrEmpty) isEnd = true;
              if (isRefresh) {
                loadingState.value = Success(dataList);
              } else if (hasFooter || previouslyPaused) {
                loadingState.refresh();
              }
              return;
            }
            filteredPagePending = false;
            handleListResponse(dataList);
            if (isRefresh) {
              checkIsEnd(dataList.length);
              loadingState.value = Success(dataList);
            } else if (loadingState.value case Success(:final response)) {
              response!.addAll(dataList);
              checkIsEnd(response.length);
              loadingState.refresh();
            }
          }
          page++;
        } else {
          if (isRefresh && !handleError(res is Error ? res.errMsg : null)) {
            loadingState.value = res as Error;
          }
        }
      },
      onError: (error) {
        if (isRefresh || loadingState.value is! Success) {
          loadingState.value = Error(error.toString());
        } else {
          handleError(error.toString());
        }
      },
    );
  }

  @override
  Future<void> onRefresh() {
    page = 1;
    isEnd = false;
    return super.onRefresh();
  }

  @override
  Future<void> onReload() {
    loadingState.value = LoadingState<List<T>?>.loading();
    return super.onReload();
  }
}
