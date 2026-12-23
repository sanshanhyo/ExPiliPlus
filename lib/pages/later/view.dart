import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/pages/later/child_view.dart';
import 'package:ex_piliplus/pages/later_search/view.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/appbar/appbar.dart';
import 'package:ex_piliplus/common/widgets/flutter/page/tabs.dart';
import 'package:ex_piliplus/common/widgets/flutter/pop_scope.dart';
import 'package:ex_piliplus/common/widgets/gesture/horizontal_drag_gesture_recognizer.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart';
import 'package:ex_piliplus/common/widgets/view_safe_area.dart';
import 'package:ex_piliplus/models/common/later_view_type.dart';
import 'package:ex_piliplus/models_new/later/list.dart';
import 'package:ex_piliplus/pages/common/fab_mixin.dart'
    show NoRightMarginFabLocation;
import 'package:ex_piliplus/pages/later/base_controller.dart';
import 'package:ex_piliplus/pages/later/controller.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/get_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/scroll_controller_ext.dart';
import 'package:ex_piliplus/utils/request_utils.dart';
import 'package:material_ui/material_ui.dart' hide TabBarView;
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

class LaterPage extends StatefulWidget {
  const LaterPage({super.key});

  @override
  State<LaterPage> createState() => _LaterPageState();
}

class _LaterPageState extends State<LaterPage>
    with SingleTickerProviderStateMixin, LibraryLayoutMixin<LaterPage> {
  @override
  String get libraryKey => 'later';

  final LaterBaseController _baseCtr = Get.put(LaterBaseController());
  late final TabController _tabController;

  LaterController currCtr([int? index]) {
    final type = LaterViewType.values[index ?? _tabController.index];
    return Get.putOrFind(
      () => LaterController(type),
      tag: type.type.toString(),
    );
  }

  final _sortKey = GlobalKey();
  void listener() {
    (_sortKey.currentContext as Element?)?.markNeedsBuild();
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: LaterViewType.values.length,
      vsync: this,
    )..addListener(listener);
  }

  @override
  void dispose() {
    _tabController
      ..removeListener(listener)
      ..dispose();
    Get.delete<LaterBaseController>();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(
      () {
        final enableMultiSelect = _baseCtr.enableMultiSelect.value;
        return popScope(
          canPop: !enableMultiSelect,
          onPopInvokedWithResult: (didPop, result) {
            if (enableMultiSelect) {
              currCtr().handleSelect();
            }
          },
          child: wrapLibrarySearch(
            Scaffold(
              resizeToAvoidBottomInset: false,
              appBar: PlatformUtils.isMobile
                  ? _libraryBar(enableMultiSelect)
                  : _buildAppbar(enableMultiSelect),
              bottomNavigationBar: PlatformUtils.isMobile && enableMultiSelect
                  ? _selectionTools()
                  : null,
              floatingActionButtonLocation: const NoRightMarginFabLocation(),
              floatingActionButton: PlatformUtils.isMobile
                  ? null
                  : Padding(
                      padding: const .only(right: kFloatingActionButtonMargin),
                      child: Obx(
                        () => currCtr().loadingState.value.isSuccess
                            ? AnimatedSlide(
                                offset: _baseCtr.isPlayAll.value
                                    ? Offset.zero
                                    : const Offset(0.75, 0),
                                duration: const Duration(milliseconds: 120),
                                child: GestureDetector(
                                  onHorizontalDragDown: (details) =>
                                      _baseCtr.dx = details.localPosition.dx,
                                  onHorizontalDragStart: (details) =>
                                      _baseCtr.setIsPlayAll(
                                        details.localPosition.dx < _baseCtr.dx,
                                      ),
                                  child: FloatingActionButton.extended(
                                    onPressed: () {
                                      if (_baseCtr.isPlayAll.value) {
                                        currCtr().toViewPlayAll();
                                      } else {
                                        _baseCtr.setIsPlayAll(true);
                                      }
                                    },
                                    label: Text(context.l10n.commonPlayAll),
                                    icon: const Icon(Icons.playlist_play),
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
              body: ViewSafeArea(
                child: Column(
                  children: [
                    TabBar(
                      // isScrollable: true,
                      // tabAlignment: TabAlignment.start,
                      controller: _tabController,
                      tabs: LaterViewType.values.map((item) {
                        final count = _baseCtr.counts[item.index];
                        return Tab(
                          text:
                              '${item.localizedTitle(context.l10n)}${count != -1 ? '($count)' : ''}',
                        );
                      }).toList(),
                      onTap: (_) {
                        if (!_tabController.indexIsChanging) {
                          currCtr().scrollController.animToTop();
                        } else if (enableMultiSelect) {
                          currCtr(_tabController.previousIndex).handleSelect();
                        }
                      },
                    ),
                    Expanded(
                      child: TabBarView<CustomHorizontalDragGestureRecognizer>(
                        physics: enableMultiSelect
                            ? const NeverScrollableScrollPhysics()
                            : clampingScrollPhysics,
                        controller: _tabController,
                        horizontalDragGestureRecognizer:
                            CustomHorizontalDragGestureRecognizer.new,
                        children: LaterViewType.values
                            .map(
                              (item) => PlatformUtils.isMobile
                                  ? LaterViewChildPage(
                                      laterViewType: item,
                                      layout: libraryLayout,
                                    )
                                  : item.page,
                            )
                            .toList(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _search() {
    final mid = Accounts.main.mid;
    if (PlatformUtils.isMobile) {
      showLibrarySearch(
        LaterSearchPage(
          query: (mid: mid, count: _baseCtr.counts[LaterViewType.all.index]),
        ),
      );
      return;
    }
    Get.toNamed(
      '/laterSearch',
      arguments: {
        'type': 0,
        'mediaId': mid,
        'mid': mid,
        'title': context.l10n.mineWatchLater,
        'count': _baseCtr.counts[LaterViewType.all.index],
      },
    );
  }

  List<PopupMenuEntry<void>> _clearActions() => [
    PopupMenuItem(
      onTap: () => currCtr().toViewClear(context, 1),
      child: Text(context.l10n.laterClearInvalid),
    ),
    PopupMenuItem(
      onTap: () => currCtr().toViewClear(context, 2),
      child: Text(context.l10n.laterClearWatched),
    ),
    PopupMenuItem(
      onTap: () => currCtr().toViewClear(context),
      child: Text(context.l10n.laterClearAll),
    ),
  ];

  PreferredSizeWidget _libraryBar(bool selecting) {
    final l10n = context.l10n;
    if (selecting) {
      return LibraryAppBar(
        leading: IconButton(
          onPressed: () => currCtr().handleSelect(),
          tooltip: l10n.commonCancel,
          icon: const Icon(Icons.close),
        ),
        title: Obx(
          () => Text(l10n.commonSelectedCount(_baseCtr.checkedCount.value)),
        ),
        actions: [
          TextButton(
            onPressed: () => currCtr().handleSelect(checked: true),
            child: Text(l10n.commonSelectAll),
          ),
        ],
      );
    }
    return LibraryAppBar(
      title: Text(l10n.mineWatchLater),
      actions: [
        IconButton(
          tooltip: l10n.commonSearch,
          onPressed: _search,
          icon: const Icon(Icons.search_rounded),
        ),
        libraryLayoutButton(),
        glassPopupButton<void>(
          tooltip: l10n.commonActionsMenu,
          itemBuilder: (context) => [
            PopupMenuItem(
              enabled:
                  currCtr().loadingState.value.dataOrNull?.isNotEmpty == true,
              onTap: () {
                final ctr = currCtr();
                ctr.enableMultiSelect.value = true;
                ctr.handleSelect(disableSelect: false);
              },
              child: Text(l10n.commonMultiSelect),
            ),
            CheckedPopupMenuItem(
              checked: _baseCtr.isPlayAll.value,
              onTap: () => _baseCtr.setIsPlayAll(!_baseCtr.isPlayAll.value),
              child: Text(
                Localizations.localeOf(context).languageCode == 'en'
                    ? 'Continue with playlist'
                    : '连续播放列表',
              ),
            ),
            const PopupMenuDivider(),
            ..._clearActions(),
          ],
        ),
      ],
    );
  }

  Widget _selectionTools() {
    final l10n = context.l10n;
    return LibraryBottomBar(
      child: Obx(() {
        final ctr = currCtr();
        final enabled = ctr.checkedCount > 0;
        void copyOrMove(bool copy) {
          RequestUtils.onCopyOrMove<LaterItemModel>(
            context: context,
            isCopy: copy,
            ctr: ctr,
            mediaId: null,
            mid: ctr.mid,
          );
        }

        return Row(
          children: [
            Expanded(
              child: TextButton(
                onPressed: enabled ? () => copyOrMove(true) : null,
                child: Text(l10n.commonCopy),
              ),
            ),
            Expanded(
              child: TextButton(
                onPressed: enabled ? () => copyOrMove(false) : null,
                child: Text(l10n.commonMove),
              ),
            ),
            Expanded(
              child: TextButton(
                onPressed: enabled ? ctr.onRemove : null,
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                child: Text(l10n.commonRemove),
              ),
            ),
          ],
        );
      }),
    );
  }

  PreferredSizeWidget _buildAppbar(bool enableMultiSelect) {
    final theme = Theme.of(context);
    Color color = theme.colorScheme.secondary;
    final btnStyle = TextButton.styleFrom(visualDensity: .compact);
    final textStyle = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    return MultiSelectAppBarWidget(
      visible: enableMultiSelect,
      ctr: currCtr(),
      actions: [
        TextButton(
          style: btnStyle,
          onPressed: () {
            final ctr = currCtr();
            RequestUtils.onCopyOrMove<LaterItemModel>(
              context: context,
              isCopy: true,
              ctr: ctr,
              mediaId: null,
              mid: ctr.mid,
            );
          },
          child: Text(context.l10n.commonCopy, style: textStyle),
        ),
        TextButton(
          style: btnStyle,
          onPressed: () {
            final ctr = currCtr();
            RequestUtils.onCopyOrMove<LaterItemModel>(
              context: context,
              isCopy: false,
              ctr: ctr,
              mediaId: null,
              mid: ctr.mid,
            );
          },
          child: Text(context.l10n.commonMove, style: textStyle),
        ),
      ],
      child: AppBar(
        title: Text(context.l10n.mineWatchLater),
        actions: [
          IconButton(
            tooltip: context.l10n.commonSearch,
            onPressed: _search,
            icon: const Icon(Icons.search),
          ),
          Builder(
            key: _sortKey,
            builder: (context) {
              final value = currCtr().asc.value;
              return glassPopupButton(
                initialValue: value,
                tooltip: context.l10n.commonSort,
                onSelected: (value) => currCtr()
                  ..asc.value = value
                  ..onReload(),
                borderRadius: const .all(.circular(20)),
                child: Padding(
                  padding: const .symmetric(horizontal: 12, vertical: 6),
                  child: Text.rich(
                    style: TextStyle(fontSize: 14, height: 1, color: color),
                    strutStyle: const StrutStyle(
                      leading: 0,
                      height: 1,
                      fontSize: 14,
                    ),
                    TextSpan(
                      children: [
                        TextSpan(
                          text: value
                              ? context.l10n.laterEarliestAdded
                              : context.l10n.laterRecentlyAdded,
                        ),
                        WidgetSpan(
                          alignment: .middle,
                          child: Icon(
                            size: 14,
                            MdiIcons.unfoldMoreHorizontal,
                            color: color,
                          ),
                        ),
                      ],
                      style: TextStyle(color: color),
                    ),
                  ),
                ),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: false,
                    child: Text(context.l10n.laterRecentlyAdded),
                  ),
                  PopupMenuItem(
                    value: true,
                    child: Text(context.l10n.laterEarliestAdded),
                  ),
                ],
              );
            },
          ),
          glassPopupButton(
            tooltip: context.l10n.commonClear,
            borderRadius: const .all(.circular(20)),
            child: Padding(
              padding: const .symmetric(horizontal: 12, vertical: 6),
              child: Text.rich(
                style: TextStyle(fontSize: 14, height: 1, color: color),
                strutStyle: const StrutStyle(
                  leading: 0,
                  height: 1,
                  fontSize: 14,
                ),
                TextSpan(
                  children: [
                    TextSpan(text: context.l10n.commonClear),
                    WidgetSpan(
                      alignment: .middle,
                      child: Icon(
                        size: 14,
                        MdiIcons.unfoldMoreHorizontal,
                        color: color,
                      ),
                    ),
                  ],
                  style: TextStyle(color: color),
                ),
              ),
            ),
            itemBuilder: (_) => _clearActions(),
          ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }
}
