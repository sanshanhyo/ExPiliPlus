import 'package:yuri/common/widgets/desktop_side_panel.dart';
import 'package:yuri/models_new/follow/data.dart';
import 'package:yuri/models_new/follow/list.dart';
import 'package:yuri/pages/common/search/common_search_page.dart';
import 'package:yuri/pages/follow/widgets/follow_item.dart';
import 'package:yuri/pages/follow_search/controller.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class FollowSearchPage extends StatefulWidget {
  const FollowSearchPage({
    super.key,
    this.mid,
    this.isFromSelect = false,
  });

  final int? mid;
  final bool isFromSelect;

  @override
  State<FollowSearchPage> createState() => _FollowSearchPageState();
}

class _FollowSearchPageState
    extends
        CommonSearchPageState<FollowSearchPage, FollowData, FollowItemModel> {
  @override
  late final FollowSearchController controller;

  @override
  void initState() {
    super.initState();
    controller = Get.put(
      FollowSearchController(widget.mid ?? Get.arguments['mid']),
      tag: Utils.generateRandomString(8),
    );
  }

  @override
  Widget buildList(List<FollowItemModel> list) {
    final canModify =
        DesktopSidePanelScope.maybeOf(context) != null &&
        Accounts.main.mid == widget.mid;
    return SliverList.builder(
      itemCount: list.length,
      itemBuilder: ((context, index) {
        if (index == list.length - 1) {
          controller.onLoadMore();
        }
        final item = list[index];
        return FollowItem(
          item: item,
          isOwner: canModify,
          afterMod: canModify
              ? (attr) {
                  if (!mounted) return;
                  item.attribute = attr == 0 ? -1 : 0;
                  controller.loadingState.refresh();
                }
              : null,
          onSelect: widget.mid != null && widget.isFromSelect
              ? (userModel) => Get.back(result: userModel)
              : null,
        );
      }),
    );
  }
}
