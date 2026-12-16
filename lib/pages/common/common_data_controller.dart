import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/pages/common/common_controller.dart';
import 'package:get/get.dart';

abstract class CommonDataController<R, T> extends CommonController<R, T> {
  @override
  Rx<LoadingState<T>> loadingState = LoadingState<T>.loading().obs;

  int _requestGeneration = 0;

  @override
  Future<void> queryData([bool isRefresh = true]) async {
    if (!isRefresh && isLoading) return;
    final generation = ++_requestGeneration;
    isLoading = true;
    try {
      final LoadingState<R> res = await customGetData();
      if (isClosed || generation != _requestGeneration) return;
      if (res is Success<R>) {
        if (!customHandleResponse(isRefresh, res)) {
          loadingState.value = res as LoadingState<T>;
        }
      } else {
        if (isRefresh && !handleError(res is Error ? res.errMsg : null)) {
          loadingState.value = res as Error;
        }
      }
    } catch (error) {
      if (!isClosed && generation == _requestGeneration) {
        loadingState.value = Error(error.toString());
      }
    } finally {
      if (generation == _requestGeneration) isLoading = false;
    }
  }

  @override
  Future<void> onReload() {
    loadingState.value = LoadingState<T>.loading();
    return super.onReload();
  }
}
