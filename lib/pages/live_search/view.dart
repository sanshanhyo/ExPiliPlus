import 'package:ex_piliplus/pages/live/widgets/mobile_live_discovery.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart';
import 'package:ex_piliplus/common/widgets/view_safe_area.dart';
import 'package:ex_piliplus/models/common/live/live_search_type.dart';
import 'package:ex_piliplus/pages/live_search/child/view.dart';
import 'package:ex_piliplus/pages/live_search/controller.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class LiveSearchPage extends StatefulWidget {
  const LiveSearchPage({super.key});

  @override
  State<LiveSearchPage> createState() => _LiveSearchPageState();
}

class _LiveSearchPageState extends State<LiveSearchPage> {
  final _controller = Get.put(
    LiveSearchController(),
    tag: Utils.generateRandomString(8),
  );

  InputDecoration _decoration(BuildContext context, InputDecoration input) =>
      PlatformUtils.isMobile
      ? glassInput(
          context,
          input.copyWith(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
            suffixIconConstraints: const BoxConstraints(
              maxHeight: 44,
              maxWidth: 44,
            ),
          ),
          radius: 26,
        )
      : input;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: PlatformUtils.isMobile,
      appBar: liveBrowseBar(
        actions: [
          IconButton(
            tooltip: context.l10n.commonSearch,
            onPressed: _controller.submit,
            icon: const Icon(Icons.search, size: 22),
          ),
          const SizedBox(width: 10),
        ],
        title: TextField(
          autofocus: true,
          focusNode: _controller.focusNode,
          controller: _controller.editingController,
          textInputAction: TextInputAction.search,
          textAlignVertical: TextAlignVertical.center,
          decoration: _decoration(
            context,
            InputDecoration(
              hintText: context.l10n.liveSearchHint,
              visualDensity: .standard,
              border: InputBorder.none,
              suffixIcon: IconButton(
                tooltip: context.l10n.commonClear,
                icon: const Icon(Icons.clear, size: 22),
                onPressed: _controller.onClear,
              ),
            ),
          ),
          onSubmitted: (value) => _controller.submit(),
          onChanged: (value) {
            if (value.isEmpty) {
              _controller.hasData.value = false;
            }
          },
        ),
      ),
      body: ViewSafeArea(
        child: Obx(() {
          if (!_controller.hasData.value) return const SizedBox.shrink();
          return Column(
            children: [
              liveCategories(
                context,
                scroll: false,
                controller: _controller.tabController,
                tabs: [
                  Obx(
                    () => Tab(
                      text: context.l10n.liveSearchRooms(
                        _controller.counts[0] != -1
                            ? _controller.counts[0].toString()
                            : '',
                      ),
                    ),
                  ),
                  Obx(
                    () => Tab(
                      text: context.l10n.liveSearchUploaders(
                        _controller.counts[1] != -1
                            ? _controller.counts[1].toString()
                            : '',
                      ),
                    ),
                  ),
                ],
                onTap: (index) {
                  if (!_controller.tabController.indexIsChanging) {
                    if (index == 0) {
                      _controller.roomCtr.animateToTop();
                    } else {
                      _controller.userCtr.animateToTop();
                    }
                  }
                },
              ),
              Expanded(
                child: tabBarView(
                  controller: _controller.tabController,
                  children: [
                    LiveSearchChildPage(
                      controller: _controller.roomCtr,
                      searchType: LiveSearchType.room,
                    ),
                    LiveSearchChildPage(
                      controller: _controller.userCtr,
                      searchType: LiveSearchType.user,
                    ),
                  ],
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}
