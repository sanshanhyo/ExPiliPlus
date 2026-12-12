import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/member.dart';
import 'package:ex_piliplus/models_new/follow/data.dart';
import 'package:ex_piliplus/models_new/follow/list.dart';
import 'package:ex_piliplus/pages/common/search/common_search_controller.dart';

class FollowSearchController
    extends CommonSearchController<FollowData, FollowItemModel> {
  FollowSearchController(this.mid);
  final int mid;

  String _keyword = '';
  int _requestSerial = 0;
  bool _closed = false;

  @override
  Future<LoadingState<FollowData>> customGetData() =>
      MemberHttp.getfollowSearch(
        mid: mid,
        ps: 20,
        pn: page,
        name: _keyword,
      );

  @override
  Future<void> onRefresh() => queryData();

  @override
  Future<void> queryData([bool isRefresh = true]) async {
    if (_closed) return;
    if (isRefresh) {
      final keyword = editController.text.trim();
      if (keyword.isEmpty) {
        _clearSearch();
        return;
      }
      _keyword = keyword;
      page = 1;
      isEnd = false;
      loadingState.value = LoadingState.loading();
    } else if (isLoading || isEnd || _keyword.isEmpty) {
      return;
    }

    // A new search supersedes both earlier searches and their pending pages.
    final requestSerial = ++_requestSerial;
    final requestPage = page;
    isLoading = true;
    try {
      final result = await customGetData();
      if (_closed || requestSerial != _requestSerial) return;

      if (result case Success(:final response)) {
        final items = getDataList(response);
        if (items == null || items.isEmpty) {
          isEnd = true;
          if (isRefresh) loadingState.value = Success(items);
          return;
        }
        page = requestPage + 1;
        loadingState.value = Success(
          isRefresh ? items : [...?loadingState.value.dataOrNull, ...items],
        );
      } else if (isRefresh) {
        loadingState.value = result as Error;
      }
    } catch (error) {
      if (!_closed && requestSerial == _requestSerial && isRefresh) {
        loadingState.value = Error(error.toString());
      }
    } finally {
      if (!_closed && requestSerial == _requestSerial) isLoading = false;
    }
  }

  void _clearSearch() {
    _requestSerial++;
    _keyword = '';
    page = 1;
    isEnd = false;
    isLoading = false;
    loadingState.value = LoadingState.loading();
  }

  @override
  void onClear() {
    _clearSearch();
    super.onClear();
  }

  @override
  void onClose() {
    _closed = true;
    _requestSerial++;
    isLoading = false;
    super.onClose();
  }

  @override
  List<FollowItemModel>? getDataList(FollowData response) {
    return response.list;
  }
}
