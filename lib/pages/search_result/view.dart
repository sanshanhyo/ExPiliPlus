import 'package:ex_piliplus/models/common/search/search_type.dart';
import 'package:ex_piliplus/pages/search/controller.dart';
import 'package:ex_piliplus/pages/search_result/desktop_view.dart';
import 'package:ex_piliplus/pages/search_result/mobile_results.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class SearchResultPage extends StatelessWidget {
  const SearchResultPage({super.key});

  @override
  Widget build(BuildContext context) {
    final arguments = Get.arguments;
    final index = arguments is Map ? arguments['initIndex'] : null;
    const categories = SearchType.actives;
    final initialCategory =
        index is int && index >= 0 && index < categories.length
        ? categories[index]
        : SearchType.all;
    final tag = Get.parameters['tag'];
    final fromSearch = arguments is Map && arguments['fromSearch'] == true;
    if (!PlatformUtils.isDesktop) {
      return MobileSearchResults(
        keyword: Get.parameters['keyword'] ?? '',
        initialCategory: initialCategory,
        source: fromSearch && Get.isRegistered<SSearchController>(tag: tag)
            ? Get.find<SSearchController>(tag: tag)
            : null,
      );
    }
    return DesktopSearchResultPage(
      keyword: Get.parameters['keyword'] ?? '',
      initialCategory: initialCategory,
      onCategoryChanged: fromSearch
          ? (category) {
              final nextIndex = categories.indexOf(category);
              if (nextIndex >= 0 &&
                  Get.isRegistered<SSearchController>(tag: tag)) {
                Get.find<SSearchController>(tag: tag).initIndex = nextIndex;
              }
            }
          : null,
    );
  }
}
