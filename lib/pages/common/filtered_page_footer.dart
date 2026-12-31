import 'package:material_ui/material_ui.dart';
import 'package:yuri/pages/common/common_list_controller.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';

/// For a completely masked page, replace the usual empty-state retry (which
/// would request the same page) with an explicit, bounded continuation.
Widget filteredPageFooter(
  CommonListController controller,
  Widget body, {
  bool keepHeader = false,
}) {
  if (!controller.filteredPagePending ||
      !controller.loadingState.value.isSuccess) {
    return body;
  }
  return SliverMainAxisGroup(
    slivers: [
      if (keepHeader ||
          controller.loadingState.value.dataOrNull?.isNotEmpty == true)
        body,
      SliverToBoxAdapter(
        child: Center(
          child: Builder(
            builder: (context) => TextButton(
              onPressed: controller.resumeFilteredPage,
              child: Text(context.l10n.desktopDynamicsLoadMore),
            ),
          ),
        ),
      ),
    ],
  );
}
