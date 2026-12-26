import 'package:ex_piliplus/pages/dynamics_select_topic/widgets/mobile_topic_row.dart';
import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/loading_widget.dart';
import 'package:ex_piliplus/common/widgets/view_sliver_safe_area.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/dynamic/dyn_topic_top/topic_item.dart';
import 'package:ex_piliplus/pages/dynamics_select_topic/widgets/item.dart';
import 'package:ex_piliplus/pages/dynamics_topic_rcmd/controller.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class DynTopicRcmdPage extends StatefulWidget {
  const DynTopicRcmdPage({super.key});

  @override
  State<DynTopicRcmdPage> createState() => _DynTopicRcmdPageState();
}

class _DynTopicRcmdPageState extends State<DynTopicRcmdPage> {
  final DynTopicRcmdController _controller = Get.put(DynTopicRcmdController());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: PlatformUtils.isMobile
          ? LibraryAppBar(
              title: Text(context.l10n.topicRecommended),
              actions: [
                IconButton(
                  tooltip: context.l10n.commonRefresh,
                  onPressed: _controller.onRefresh,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            )
          : AppBar(title: Text(context.l10n.feedTopics)),
      body: refreshIndicator(
        onRefresh: _controller.onRefresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            ViewSliverSafeArea(
              sliver: Obx(() => _buildBody(_controller.loadingState.value)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(LoadingState<List<TopicItem>?> loadingState) {
    return switch (loadingState) {
      Loading() => linearLoading,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverList.builder(
                itemCount: response.length,
                itemBuilder: (context, index) {
                  final item = response[index];
                  void open() => Get.toNamed(
                    '/dynTopic',
                    parameters: {
                      'id': item.id.toString(),
                      'name': item.name,
                    },
                  );
                  if (PlatformUtils.isMobile) {
                    return MobileTopicRow(
                      topic: item,
                      rank: index + 1,
                      onTap: open,
                    );
                  }
                  return DynTopicItem(item: item, onTap: (_) => open());
                },
              )
            : HttpError(onReload: _controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _controller.onReload,
      ),
    };
  }
}
