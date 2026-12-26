import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/pages/follow/mobile_relations.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart';
import 'package:ex_piliplus/common/widgets/view_safe_area.dart';
import 'package:ex_piliplus/models/common/member/search_type.dart';
import 'package:ex_piliplus/pages/member_search/child/view.dart';
import 'package:ex_piliplus/pages/member_search/controller.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class MemberSearchPage extends StatefulWidget {
  const MemberSearchPage({super.key});

  @override
  State<MemberSearchPage> createState() => _MemberSearchPageState();
}

class _MemberSearchPageState extends State<MemberSearchPage> {
  final _controller = Get.put(
    MemberSearchController(),
    tag: Utils.generateRandomString(8),
  );

  @override
  Widget build(BuildContext context) {
    if (PlatformUtils.isMobile) return _mobile(context);
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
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
          decoration: InputDecoration(
            hintText: context.l10n.commonSearch,
            visualDensity: .standard,
            border: InputBorder.none,
            suffixIcon: IconButton(
              tooltip: context.l10n.commonClear,
              icon: const Icon(Icons.clear, size: 22),
              onPressed: _controller.onClear,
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
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Obx(() {
              return Opacity(
                opacity: _controller.hasData.value ? 1 : 0,
                child: Column(
                  children: [
                    TabBar(
                      controller: _controller.tabController,
                      tabs: [
                        Obx(
                          () => Tab(
                            text: context.l10n.searchTabCount(
                              context.l10n.favoriteTabVideos,
                              _controller.counts[0] != -1
                                  ? _controller.counts[0].toString()
                                  : '',
                            ),
                          ),
                        ),
                        Obx(
                          () => Tab(
                            text: context.l10n.searchTabCount(
                              context.l10n.minePosts,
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
                            _controller.arcCtr.animateToTop();
                          } else {
                            _controller.dynCtr.animateToTop();
                          }
                        }
                      },
                    ),
                    Expanded(child: _results()),
                  ],
                ),
              );
            }),
            Obx(
              () => _controller.hasData.value
                  ? const SizedBox.shrink()
                  : Align(
                      alignment: const Alignment(0, -0.5),
                      child: Text(
                        context.l10n.memberSearchHint(
                          _controller.uname ?? '',
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _results() => tabBarView(
    controller: _controller.tabController,
    children: [
      MemberSearchChildPage(
        controller: _controller.arcCtr,
        searchType: MemberSearchType.archive,
      ),
      MemberSearchChildPage(
        controller: _controller.dynCtr,
        searchType: MemberSearchType.dynamic,
      ),
    ],
  );

  Widget _mobile(BuildContext context) {
    final l = context.l10n;
    final name = _controller.uname;
    return Scaffold(
      appBar: LibraryAppBar(
        title: TextField(
          controller: _controller.editingController,
          focusNode: _controller.focusNode,
          textInputAction: TextInputAction.search,
          autofocus: true,
          onSubmitted: (_) => _controller.submit(),
          onChanged: (value) {
            if (value.trim().isEmpty) _controller.hasData.value = false;
          },
          decoration: glassInput(
            context,
            InputDecoration(
              hintText: name == null || name.isEmpty
                  ? l.commonSearch
                  : l.memberSearchHint(name),
              hintMaxLines: 1,
              isDense: true,
              contentPadding: const EdgeInsetsDirectional.only(
                start: 16,
                top: 11,
                bottom: 11,
              ),
              suffixIconConstraints: const BoxConstraints.tightFor(
                width: 42,
                height: 42,
              ),
              suffixIcon: ValueListenableBuilder(
                valueListenable: _controller.editingController,
                builder: (_, value, _) => value.text.isEmpty
                    ? const SizedBox.shrink()
                    : IconButton(
                        tooltip: l.commonClear,
                        onPressed: _controller.onClear,
                        icon: const Icon(Icons.cancel_rounded, size: 18),
                      ),
              ),
            ),
            radius: 24,
          ),
        ),
        actions: [
          IconButton(
            tooltip: l.commonSearch,
            icon: const Icon(Icons.search_rounded),
            onPressed: _controller.submit,
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Obx(() {
          if (!_controller.hasData.value) return const SizedBox.shrink();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Obx(() {
                  final counts = _controller.counts;
                  return MobileRelationTabs(
                    controller: _controller.tabController,
                    firstLabel: l.favoriteTabVideos,
                    secondLabel: l.minePosts,
                    following: counts[0] >= 0 ? counts[0] : null,
                    followers: counts[1] >= 0 ? counts[1] : null,
                  );
                }),
              ),
              Expanded(child: _results()),
            ],
          );
        }),
      ),
    );
  }
}
