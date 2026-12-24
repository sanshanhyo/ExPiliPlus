import 'package:ex_piliplus/pages/search_result/mobile_filters.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'dart:math';

import 'package:ex_piliplus/models/common/search/article_search_type.dart';
import 'package:ex_piliplus/models/search/result.dart';
import 'package:ex_piliplus/pages/article/view.dart';
import 'package:ex_piliplus/pages/search/widgets/search_text.dart';
import 'package:ex_piliplus/pages/search_panel/controller.dart';
import 'package:get/get.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';

class SearchArticleController
    extends SearchPanelController<SearchArticleData, SearchArticleItemModel> {
  SearchArticleController({
    required super.keyword,
    required super.searchType,
    required super.tag,
  });

  @override
  void onInit() {
    super.onInit();
    articleZoneType = ArticleZoneType.all.obs;
    jump2Article();
  }

  void jump2Article() {
    String? cvid = RegExp(
      r'^cv(id)?(\d+)$',
      caseSensitive: false,
    ).matchAsPrefix(keyword)?.group(2);
    if (cvid != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => ArticlePage.toArticlePage(id: cvid, type: .read),
      );
    }
  }

  Rx<ArticleOrderType> articleOrderType = ArticleOrderType.totalrank.obs;

  void onShowFilterDialog(BuildContext context) {
    if (PlatformUtils.isMobile) {
      showMobileResultFilters(context, this);
      return;
    }
    showGlassSheet(
      kind: SheetKind.actions,
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxWidth: min(640, MediaQuery.shortestSideOf(context)),
      ),
      builder: (context) {
        final theme = Theme.of(context);
        return SingleChildScrollView(
          padding: EdgeInsets.only(
            top: 20,
            left: 16,
            right: 16,
            bottom: 100 + MediaQuery.viewPaddingOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 10),
              Text(
                context.l10n.commonSort,
                style: const TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: ArticleOrderType.values.map(
                  (e) {
                    final isCurr = e == articleOrderType.value;
                    return SearchText(
                      text: e.localizedLabel(context.l10n),
                      onTap: (_) {
                        articleOrderType.value = e;
                        order = e.order;
                        onSortSearch(label: e.localizedLabel(context.l10n));
                      },
                      bgColor: isCurr
                          ? theme.colorScheme.secondaryContainer
                          : null,
                      textColor: isCurr
                          ? theme.colorScheme.onSecondaryContainer
                          : null,
                    );
                  },
                ).toList(),
              ),
              const SizedBox(height: 20),
              Text(
                context.l10n.searchZone,
                style: const TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: ArticleZoneType.values.map(
                  (e) {
                    final isCurr = e == articleZoneType!.value;
                    return SearchText(
                      text: e.localizedLabel(context.l10n),
                      onTap: (_) {
                        articleZoneType!.value = e;
                        onSortSearch(label: e.localizedLabel(context.l10n));
                      },
                      bgColor: isCurr
                          ? theme.colorScheme.secondaryContainer
                          : null,
                      textColor: isCurr
                          ? theme.colorScheme.onSecondaryContainer
                          : null,
                    );
                  },
                ).toList(),
              ),
            ],
          ),
        );
      },
    );
  }
}
