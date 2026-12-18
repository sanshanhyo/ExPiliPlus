import 'package:ex_piliplus/models/common/search/search_type.dart';
import 'package:get/get.dart';

class SearchResultController extends GetxController {
  SearchResultController({String? keyword, this.desktop = false})
    : keyword = keyword ?? Get.parameters['keyword'] ?? '';

  final String keyword;
  final bool desktop;
  SearchType? activeCategory;
  final _releasePanels = <SearchType, void Function()>{};

  /// Controllers own the query data even when their list is unmounted.
  void retainPanel(SearchType category, void Function() release) {
    _releasePanels[category] = release;
  }

  final RxList<int> count = List.filled(SearchType.values.length, -1).obs;
  final RxInt toTopIndex = (-1).obs;
  final RxInt refreshIndex = (-1).obs;

  @override
  void onClose() {
    for (final release in _releasePanels.values) {
      release();
    }
    _releasePanels.clear();
    toTopIndex.close();
    refreshIndex.close();
    super.onClose();
  }
}
