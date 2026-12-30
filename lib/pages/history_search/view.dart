import 'package:yuri/common/widgets/desktop_side_panel.dart';
import 'package:yuri/models_new/history/data.dart';
import 'package:yuri/models_new/history/list.dart';
import 'package:yuri/pages/common/search/common_search_page.dart';
import 'package:yuri/pages/history/widgets/item.dart';
import 'package:yuri/pages/history_search/controller.dart';
import 'package:yuri/utils/grid.dart';
import 'package:yuri/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

class HistorySearchPage extends StatefulWidget {
  const HistorySearchPage({super.key});

  @override
  State<HistorySearchPage> createState() => _HistorySearchPageState();
}

class _HistorySearchPageState
    extends
        CommonSearchPageState<HistorySearchPage, HistoryData, HistoryItemModel>
    with GridMixin {
  @override
  late final HistorySearchController controller = ownSearch(
    HistorySearchController(),
    tag: Utils.generateRandomString(8),
  );

  @override
  Widget buildList(List<HistoryItemModel> list) {
    final inPanel = DesktopSidePanelScope.maybeOf(context) != null;
    Widget itemBuilder(BuildContext context, int index) {
      if (index == list.length - 1) {
        controller.onLoadMore();
      }
      return HistoryItem(
        item: list[index],
        ctr: controller,
        compact: inPanel,
        onDelete: (kid, business) =>
            controller.onDelHistory(index, kid, business),
      );
    }

    if (inPanel) {
      return SliverList.builder(
        itemBuilder: itemBuilder,
        itemCount: list.length,
      );
    }
    return SliverGrid.builder(
      gridDelegate: gridDelegate,
      itemBuilder: itemBuilder,
      itemCount: list.length,
    );
  }
}
