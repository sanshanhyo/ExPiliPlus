import 'package:ex_piliplus/common/widgets/view_safe_area.dart';
import 'package:ex_piliplus/pages/hot/mobile_discovery.dart';
import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/flutter/vertical_tabs.dart';
import 'package:ex_piliplus/models/common/rank_type.dart';
import 'package:ex_piliplus/pages/rank/controller.dart';
import 'package:ex_piliplus/pages/rank/zone/view.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class RankPage extends StatefulWidget {
  const RankPage({super.key});

  static Widget standalone(String title) => Scaffold(
    resizeToAvoidBottomInset: false,
    appBar: PlatformUtils.isMobile
        ? LibraryAppBar(title: Text(title))
        : AppBar(title: Text(title)),
    body: const ViewSafeArea(child: RankPage()),
  );

  @override
  State<RankPage> createState() => _RankPageState();
}

class _RankPageState extends State<RankPage>
    with AutomaticKeepAliveClientMixin {
  final RankController _rankController = Get.put(RankController());

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final mobile = PlatformUtils.isMobile;
    return Flex(
      direction: mobile ? Axis.vertical : Axis.horizontal,
      children: [
        if (mobile)
          DiscoveryCategories(
            controller: _rankController.tabController,
            onTap: (index) {
              if (_rankController.tabIndex.value == index &&
                  !_rankController.tabController.indexIsChanging) {
                _rankController.animateToTop();
              }
              _rankController.tabIndex.value = index;
            },
          )
        else
          _buildTab(theme),
        Expanded(
          child: TabBarView(
            physics: const NeverScrollableScrollPhysics(),
            controller: _rankController.tabController,
            children: RankType.values
                .map(
                  (item) => ZonePage(
                    rid: item.rid,
                    seasonType: item.seasonType,
                  ),
                )
                .toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildTab(ThemeData theme) {
    return VerticalTabBar(
      dividerWidth: 0,
      isScrollable: true,
      indicatorWeight: 3,
      indicatorSize: .tab,
      controller: _rankController.tabController,
      padding: .only(bottom: MediaQuery.paddingOf(context).bottom + 105),
      tabs: RankType.values
          .map((e) => VerticalTab(text: e.localizedLabel(context.l10n)))
          .toList(),
      onTap: (index) {
        if (!_rankController.tabController.indexIsChanging) {
          _rankController.animateToTop();
        } else {
          _rankController
            ..tabIndex.value = index
            ..tabController.animateTo(index);
        }
      },
    );
  }
}
