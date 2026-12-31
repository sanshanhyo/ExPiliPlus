import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/common/widgets/media_library.dart';
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/pages/fav/video/view.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/common/widgets/desktop_side_panel.dart';
import 'package:yuri/common/widgets/scroll_physics.dart';
import 'package:yuri/common/widgets/view_safe_area.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/common/fav_type.dart';
import 'package:yuri/pages/fav/article/controller.dart';
import 'package:yuri/pages/fav/cheese/controller.dart';
import 'package:yuri/pages/fav/topic/controller.dart';
import 'package:yuri/pages/fav/video/controller.dart';
import 'package:yuri/pages/fav_folder_sort/view.dart';
import 'package:yuri/pages/fav_create/view.dart';
import 'package:yuri/pages/fav_search/view.dart';
import 'package:yuri/utils/extension/scroll_controller_ext.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class FavPage extends StatefulWidget {
  const FavPage({super.key});

  @override
  State<FavPage> createState() => _FavPageState();
}

class _FavPageState extends State<FavPage>
    with SingleTickerProviderStateMixin, LibraryLayoutMixin<FavPage> {
  @override
  String get libraryKey => 'fav';
  @override
  LibraryLayout get defaultLibraryLayout => LibraryLayout.grid;

  late final TabController _tabController;
  final FavController _favController = Get.put(FavController());
  late final RxBool _showVideoFavMenu;

  void listener() {
    _showVideoFavMenu.value = _tabController.index == 0;
  }

  @override
  void initState() {
    super.initState();
    final tab = Get.arguments;
    final initialIndex = tab is int && tab >= 0 && tab < FavTabType.values.length
        ? tab
        : 0;
    _showVideoFavMenu = (initialIndex == 0).obs;
    _tabController = AppTabController(
      length: FavTabType.values.length,
      vsync: this,
      initialIndex: initialIndex,
    );
    _tabController.addListener(listener);
  }

  @override
  void dispose() {
    _tabController
      ..removeListener(listener)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final panel = DesktopSidePanelScope.maybeOf(context);
    final mobile = PlatformUtils.isMobile && panel == null;
    final tabs = TabBar(
      controller: _tabController,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      tabs: FavTabType.values
          .map((item) => Tab(text: item.localizedTitle(l10n)))
          .toList(),
      onTap: (index) {
        try {
          if (!_tabController.indexIsChanging) {
            switch (FavTabType.values[index]) {
              case FavTabType.video:
                _favController.scrollController.animToTop();
              case FavTabType.article:
                Get.find<FavArticleController>().scrollController.animToTop();
              case FavTabType.topic:
                Get.find<FavTopicController>().scrollController.animToTop();
              case FavTabType.cheese:
                Get.find<FavCheeseController>().scrollController.animToTop();
              default:
            }
          }
        } catch (_) {}
      },
    );
    void createFolder() => CreateFavPage.open(context)?.then(
      (data) {
        if (mounted && data != null) {
          final list = _favController.loadingState.value.dataOrNull;
          if (list != null && list.isNotEmpty) {
            list.insert(1, data);
            _favController.loadingState.refresh();
          } else {
            _favController.loadingState.value = Success([data]);
          }
        }
      },
    );
    void sortFolders() {
      if (_favController.loadingState.value.isSuccess) {
        if (!_favController.isEnd) {
          SmartDialog.showToast(
            l10n.favoriteLoadAllBeforeSorting,
          );
          return;
        }
        final page = FavFolderSortPage(
          favController: _favController,
        );
        if (panel == null) {
          MobilePageRoute.open<void>(page);
        } else {
          panel.push<void>((_) => page);
        }
      }
    }

    void searchFolders() {
      if (_favController.loadingState.value case Success(
        :final response,
      )) {
        if (response?.firstOrNull case final item?) {
          FavSearchPage.open(
            context,
            (
              type: 1,
              mediaId: item.id,
              title: item.title,
              count: item.mediaCount,
              isOwner: true,
            ),
            showInline: mobile ? showLibrarySearch : null,
          );
        }
      }
    }

    Widget videoAction(Widget Function() build) => Obx(
      () => _showVideoFavMenu.value ? build() : const SizedBox.shrink(),
    );
    final actions = <Widget>[
      if (!mobile) ...[
        videoAction(
          () => IconButton(
            onPressed: createFolder,
            icon: const Icon(Icons.add),
            tooltip: l10n.favoriteNewFolder,
          ),
        ),
        videoAction(
          () => IconButton(
            onPressed: sortFolders,
            icon: const Icon(Icons.sort),
            tooltip: l10n.favoriteFolderSort,
          ),
        ),
      ],
      videoAction(
        () => IconButton(
          onPressed: searchFolders,
          icon: const Icon(Icons.search_outlined),
          tooltip: l10n.commonSearch,
        ),
      ),
      if (!mobile)
        if (panel == null) const SizedBox(width: 6) else panel.leading(context),
    ];
    return wrapLibrarySearch(
      Scaffold(
        resizeToAvoidBottomInset: false,
        appBar: mobile
            ? LibraryAppBar(
                title: AnimatedBuilder(
                  animation: _tabController,
                  builder: (context, _) => glassPopupButton<FavTabType>(
                    tooltip: l10n.favoriteTitle,
                    position: PopupMenuPosition.under,
                    padding: EdgeInsets.zero,
                    onSelected: (tab) => _tabController.animateTo(tab.index),
                    itemBuilder: (context) => [
                      for (final tab in FavTabType.values)
                        PopupMenuItem(
                          value: tab,
                          child: Row(
                            children: [
                              Expanded(child: Text(tab.localizedTitle(l10n))),
                              if (tab.index == _tabController.index)
                                Icon(
                                  Icons.check_rounded,
                                  size: 19,
                                  color: ColorScheme.of(context).primary,
                                ),
                            ],
                          ),
                        ),
                    ],
                    child: SizedBox(
                      height: 44,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              FavTabType.values[_tabController.index]
                                  .localizedTitle(l10n),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                actions: [
                  ...actions,
                  Obx(
                    () => _showVideoFavMenu.value
                        ? libraryLayoutButton()
                        : const SizedBox.shrink(),
                  ),
                  Obx(
                    () => _showVideoFavMenu.value
                        ? glassPopupButton<VoidCallback>(
                            icon: const Icon(Icons.more_horiz_rounded),
                            onSelected: (run) => run(),
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: createFolder,
                                child: Text(l10n.favoriteNewFolder),
                              ),
                              PopupMenuItem(
                                value: sortFolders,
                                child: Text(l10n.favoriteFolderSort),
                              ),
                            ],
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              )
            : AppBar(
                title: DesktopPanelTitle(
                  '/fav',
                  arguments: () => _tabController.index,
                  child: Text(l10n.favoriteTitle),
                ),
                automaticallyImplyLeading: panel == null,
                actions: actions,
                bottom: tabs,
              ),
        body: ViewSafeArea(
          child: tabBarView(
            controller: _tabController,
            children: FavTabType.values
                .map(
                  (item) => mobile && item == FavTabType.video
                      ? FavVideoPage(layout: libraryLayout)
                      : item.page,
                )
                .toList(),
          ),
        ),
      ),
    );
  }
}
