import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/pages/common/common_controller.dart';
import 'package:get/get.dart';

abstract class CommonDataController<R, T> extends CommonController<R, T> {
  @override
  Rx<LoadingState<T>> loadingState = LoadingState<T>.loading().obs;

  @override
  Future<void> queryData([bool isRefresh = true]) {
    return runPageRequest(
      isRefresh: isRefresh,
      publish: (res) {
        if (res is Success<R>) {
          if (!customHandleResponse(isRefresh, res)) {
            loadingState.value = res as LoadingState<T>;
          }
        } else {
          if (isRefresh && !handleError(res is Error ? res.errMsg : null)) {
            loadingState.value = res as Error;
          }
        }
      },
      onError: (error) {
        loadingState.value = Error(error.toString());
      },
    );
  }

  @override
  Future<void> onReload() {
    loadingState.value = LoadingState<T>.loading();
    return super.onReload();
  }
}
