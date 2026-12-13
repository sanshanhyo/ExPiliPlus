import 'package:ex_piliplus/models/common/search/search_type.dart';
import 'package:get/get.dart';

class SearchResultController extends GetxController {
  SearchResultController({String? keyword, this.desktop = false})
    : keyword = keyword ?? Get.parameters['keyword'] ?? '';

  final String keyword;
  final bool desktop;

  final RxList<int> count = List.filled(SearchType.values.length, -1).obs;
  final RxInt toTopIndex = (-1).obs;
  final RxInt refreshIndex = (-1).obs;

  @override
  void onClose() {
    toTopIndex.close();
    refreshIndex.close();
    super.onClose();
  }
}
