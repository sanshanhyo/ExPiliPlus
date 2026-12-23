import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/view_sliver_safe_area.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/sub/sub/list.dart';
import 'package:ex_piliplus/pages/subscription/controller.dart';
import 'package:ex_piliplus/pages/subscription/widgets/item.dart';
import 'package:ex_piliplus/utils/grid.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class SubPage extends StatefulWidget {
  const SubPage({super.key});

  @override
  State<SubPage> createState() => _SubPageState();
}

class _SubPageState extends State<SubPage>
    with GridMixin, LibraryLayoutMixin<SubPage> {
  final SubController _subController = Get.put(SubController());

  @override
  String get libraryKey => 'subscription';
  @override
  LibraryLayout get defaultLibraryLayout => LibraryLayout.grid;
  @override
  Widget build(BuildContext context) {
    final panel = DesktopSidePanelScope.maybeOf(context);
    final mobile = PlatformUtils.isMobile && panel == null;
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: mobile
          ? LibraryAppBar(
              title: Text(context.l10n.mineSubscriptions),
              actions: [libraryLayoutButton()],
            )
          : AppBar(
              title: DesktopPanelTitle(
                '/subscription',
                child: Text(context.l10n.mineSubscriptions),
              ),
              automaticallyImplyLeading: panel == null,
              actions: panel == null
                  ? null
                  : [
                      IconButton(
                        tooltip: context.l10n.commonRefresh,
                        onPressed: _subController.onRefresh,
                        icon: const Icon(Icons.refresh),
                      ),
                      panel.leading(context),
                    ],
            ),
      body: refreshIndicator(
        onRefresh: _subController.onRefresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            ViewSliverSafeArea(
              sliver: Obx(
                () => _buildBody(_subController.loadingState.value, panel),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    LoadingState<List<SubItemModel>?> loadingState,
    DesktopSidePanelScope? panel,
  ) {
    return switch (loadingState) {
      Loading() =>
        panel == null
            ? gridSkeleton
            : gridSkeletonWith(DesktopSidePanelScope.listGridDelegate),
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? PlatformUtils.isMobile && panel == null
                  ? LibrarySliver(
                      layout: libraryLayout,
                      itemCount: response.length,
                      itemBuilder: (context, index) {
                        if (index == response.length - 1) {
                          _subController.onLoadMore();
                        }
                        final item = response[index];
                        return SubItem(
                          item: item,
                          layout: libraryLayout,
                          cancelSub: () => _subController.cancelSub(item),
                        );
                      },
                    )
                  : SliverGrid.builder(
                      gridDelegate: panel == null
                          ? gridDelegate
                          : DesktopSidePanelScope.listGridDelegate,
                      itemBuilder: (context, index) {
                        if (index == response.length - 1) {
                          _subController.onLoadMore();
                        }
                        final item = response[index];
                        return SubItem(
                          item: item,
                          cancelSub: () => _subController.cancelSub(item),
                        );
                      },
                      itemCount: response.length,
                    )
            : HttpError(onReload: _subController.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _subController.onReload,
      ),
    };
  }
}
