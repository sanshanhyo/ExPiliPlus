import 'package:yuri/pages/common/filtered_page_footer.dart';
import 'package:yuri/common/widgets/media_library.dart';
import 'package:yuri/models_new/fav/fav_folder/list.dart';
import 'package:yuri/pages/fav/video/widgets/library_folder.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/common/widgets/glass_motion.dart';
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/common/widgets/button/icon_button.dart';
import 'package:yuri/common/widgets/desktop_side_panel.dart';
import 'package:yuri/common/widgets/dialog/dialog.dart';
import 'package:yuri/common/widgets/flutter/pop_scope.dart';
import 'package:yuri/common/widgets/flutter/refresh_indicator.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/loading_widget/http_error.dart';
import 'package:yuri/http/fav.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/common/fav_order_type.dart';
import 'package:yuri/models_new/fav/fav_detail/data.dart';
import 'package:yuri/models_new/fav/fav_detail/media.dart';
import 'package:yuri/pages/common/page_order/page_order_btn_mixin.dart';
import 'package:yuri/pages/common/fab_mixin.dart' show NoRightMarginFabLocation;
import 'package:yuri/pages/dynamics_repost/view.dart';
import 'package:yuri/pages/fav_create/view.dart';
import 'package:yuri/pages/fav_detail/controller.dart';
import 'package:yuri/pages/fav_detail/widget/fav_video_card.dart';
import 'package:yuri/pages/fav_search/view.dart';
import 'package:yuri/utils/bili_utils.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/grid.dart';
import 'package:yuri/utils/request_utils.dart';
import 'package:yuri/utils/share_utils.dart';
import 'package:yuri/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class FavDetailPage extends StatefulWidget {
  const FavDetailPage({super.key, this.mediaId, this.heroTag});

  final int? mediaId;
  final String? heroTag;

  @override
  State<FavDetailPage> createState() => _FavDetailPageState();
}

class _FavDetailPageState extends State<FavDetailPage>
    with
        LibraryLayoutMixin<FavDetailPage>,
        GridMixin,
        PageOrderBtnMixin<FavDetailPage, FavDetailData, FavDetailItemModel> {
  @override
  late final FavDetailController controller;
  late String mediaId;
  FavFolderInfo? _initialFolder;

  @override
  String get libraryKey => 'favDetail';

  @override
  void initState() {
    super.initState();
    mediaId = widget.mediaId?.toString() ?? Get.parameters['mediaId']!;
    if (Get.arguments case final FavFolderInfo initial
        when initial.id.toString() == mediaId) {
      _initialFolder = initial;
    }
    controller = Get.put(
      FavDetailController(
        initialMediaId: widget.mediaId,
        initialHeroTag: widget.heroTag,
      ),
      tag: Utils.makeHeroTag(mediaId),
    );
  }

  late EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final panel = DesktopSidePanelScope.maybeOf(context);
    padding = MediaQuery.viewPaddingOf(context);
    return Obx(
      () {
        final enableMultiSelect = controller.enableMultiSelect.value;
        final mobile = PlatformUtils.isMobile && panel == null;
        final l10n = context.l10n;
        final page = popScope(
          canPop: !enableMultiSelect,
          useLocalRoute: panel != null,
          onPopInvokedWithResult: (didPop, result) {
            if (enableMultiSelect) {
              controller.handleSelect();
            }
          },
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            appBar: mobile
                ? LibraryAppBar(
                    title: Text(
                      enableMultiSelect
                          ? l10n.commonSelectedCount(controller.checkedCount)
                          : l10n.favoriteFolderBadge,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    leading: enableMultiSelect
                        ? IconButton(
                            onPressed: controller.handleSelect,
                            tooltip: l10n.commonCancel,
                            icon: const Icon(Icons.close_rounded),
                          )
                        : null,
                    actions: enableMultiSelect
                        ? [
                            TextButton(
                              onPressed: () =>
                                  controller.handleSelect(checked: true),
                              child: Text(l10n.commonSelectAll),
                            ),
                          ]
                        : _actions(theme, panel, mobile: true),
                  )
                : null,
            bottomNavigationBar: mobile && enableMultiSelect
                ? LibraryBottomBar(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        for (final (label, callback)
                            in _selectionCommands().skip(1))
                          Expanded(
                            child: TextButton(
                              onPressed: controller.checkedCount == 0
                                  ? null
                                  : callback,
                              style: label == l10n.commonDelete
                                  ? TextButton.styleFrom(
                                      foregroundColor: theme.colorScheme.error,
                                    )
                                  : null,
                              child: Text(label),
                            ),
                          ),
                      ],
                    ),
                  )
                : null,
            floatingActionButtonLocation: const NoRightMarginFabLocation(),
            floatingActionButton: mobile
                ? null
                : Padding(
                    padding: const EdgeInsets.only(
                      right: kFloatingActionButtonMargin,
                    ),
                    child: Obx(
                      () => controller.folderInfo.value.mediaCount > 0
                          ? AnimatedSlide(
                              offset: controller.isPlayAll.value
                                  ? Offset.zero
                                  : const Offset(0.75, 0),
                              duration: const Duration(milliseconds: 120),
                              child: GestureDetector(
                                onHorizontalDragDown: (details) =>
                                    controller.dx = details.localPosition.dx,
                                onHorizontalDragStart: (details) =>
                                    controller.setIsPlayAll(
                                      details.localPosition.dx < controller.dx,
                                    ),
                                child: FloatingActionButton.extended(
                                  onPressed: () {
                                    if (controller.isPlayAll.value) {
                                      controller.toViewPlayAll();
                                    } else {
                                      controller.setIsPlayAll(true);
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
            body: refreshIndicator(
              onRefresh: mobile && enableMultiSelect
                  ? () async {}
                  : controller.onRefresh,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                controller: controller.scrollController,
                slivers: [
                  if (mobile)
                    SliverToBoxAdapter(
                      child: _mobileIntro(context, enableMultiSelect),
                    )
                  else
                    _buildHeader(enableMultiSelect, theme, panel),
                  SliverPadding(
                    padding: EdgeInsets.only(
                      left: padding.left,
                      right: padding.right,
                      bottom: mobile
                          ? (enableMultiSelect ? 12 : padding.bottom + 16)
                          : padding.bottom + 100,
                    ),
                    sliver: Obx(
                      () => filteredPageFooter(
                        controller,
                        _buildBody(
                          panel,
                          theme,
                          controller.loadingState.value,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        return mobile ? wrapLibrarySearch(page) : page;
      },
    );
  }

  Widget _buildHeader(
    bool enableMultiSelect,
    ThemeData theme,
    DesktopSidePanelScope? panel,
  ) {
    return SliverAppBar.medium(
      leadingWidth: enableMultiSelect ? 125 : null,
      leading: enableMultiSelect
          ? Row(
              mainAxisSize: .min,
              children: [
                IconButton(
                  tooltip: context.l10n.commonCancel,
                  onPressed: controller.handleSelect,
                  icon: const Icon(Icons.close_outlined),
                ),
                Obx(
                  () {
                    return Text(
                      context.l10n.commonSelectedCount(
                        controller.checkedCount,
                      ),
                      style: const TextStyle(fontSize: 15),
                    );
                  },
                ),
              ],
            )
          : panel?.leading(context),
      expandedHeight: kToolbarHeight + 127,
      pinned: true,
      title: enableMultiSelect
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  controller.folderInfo.value.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
                Text(
                  context.l10n.subscriptionVideoCount(
                    controller.folderInfo.value.mediaCount,
                  ),
                  style: theme.textTheme.labelMedium,
                ),
              ],
            ),
      actions: enableMultiSelect
          ? _selectActions(theme, compact: panel != null)
          : _actions(theme, panel),
      flexibleSpace: _flexibleSpace(theme),
    );
  }

  List<Widget> _actions(
    ThemeData theme,
    DesktopSidePanelScope? panel, {
    bool mobile = false,
  }) {
    final l10n = context.l10n;
    return [
      IconButton(
        tooltip: context.l10n.commonSearch,
        onPressed: () {
          final folderInfo = controller.folderInfo.value;
          FavSearchPage.open(
            context,
            (
              type: 0,
              mediaId: controller.mediaId,
              title: folderInfo.title,
              count: folderInfo.mediaCount,
              isOwner: controller.isOwner,
            ),
            showInline: mobile ? showLibrarySearch : null,
          );
        },
        icon: const Icon(Icons.search_outlined),
      ),
      if (mobile) libraryLayoutButton() else ..._browseActions(),
      if (controller.account.isLogin)
        glassPopupButton(
          icon: const Icon(Icons.more_vert),
          itemBuilder: (context) {
            final isOwner = controller.isOwner;
            final folderInfo = controller.folderInfo.value;
            return [
              if (isOwner) ...[
                if (mobile &&
                    controller.loadingState.value.dataOrNull?.isNotEmpty ==
                        true)
                  PopupMenuItem(
                    onTap: () => controller.enableMultiSelect.value = true,
                    child: Text(l10n.commonMultiSelect),
                  ),
                PopupMenuItem(
                  onTap: () => controller.onSort(
                    openPage: panel == null
                        ? null
                        : (page) => panel.push<void>((_) => page),
                  ),
                  child: Text(context.l10n.commonSort),
                ),
                PopupMenuItem(
                  onTap: () =>
                      CreateFavPage.open(
                        this.context,
                        mediaId: mediaId,
                      )?.then((res) {
                        if (mounted && res != null) {
                          controller.folderInfo.value = res;
                        }
                      }),
                  child: Text(context.l10n.favoriteEditInfo),
                ),
              ] else
                PopupMenuItem(
                  onTap: () => controller.onFav(folderInfo.favState == 1),
                  child: Text(
                    folderInfo.favState == 1
                        ? context.l10n.commonRemoveFromFavorites
                        : context.l10n.commonAddToFavorites,
                  ),
                ),
              if (BiliUtils.isPublicFav(folderInfo.attr))
                PopupMenuItem(
                  onTap: () => showGlassSheet(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    enableDrag: !PlatformUtils.isMobile,
                    isDismissible: !PlatformUtils.isMobile,
                    builder: (context) => RepostPanel(
                      rid: controller.mediaId,
                      dynType: 4300,
                      pic: folderInfo.cover,
                      title: folderInfo.title,
                      uname: folderInfo.upper?.name,
                    ),
                  ),
                  child: Text(context.l10n.favoriteShareToPost),
                ),
              if (isOwner) ...<PopupMenuEntry>[
                PopupMenuItem(
                  onTap: controller.cleanFav,
                  child: Text(context.l10n.favoriteClearUnavailable),
                ),
                if (!BiliUtils.isDefaultFav(folderInfo.attr)) ...[
                  const PopupMenuDivider(height: 12),
                  PopupMenuItem(
                    onTap: () => showConfirmDialog(
                      actionType: ConfirmAction.delete,
                      context: context,
                      title: Text(context.l10n.favoriteDeleteFolderConfirm),
                      onConfirm: () =>
                          FavHttp.deleteFolder(mediaIds: mediaId).then((res) {
                            if (res.isSuccess) {
                              SmartDialog.showToast(
                                l10n.commonDeleteSucceeded,
                              );
                              if (!mounted) return;
                              if (panel == null) {
                                Get.back(result: true);
                              } else {
                                panel.back(true);
                              }
                            } else {
                              res.toast();
                            }
                          }),
                    ),
                    child: Text(
                      context.l10n.commonDelete,
                      style: TextStyle(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                ],
              ],
            ];
          },
        ),
      if (!mobile) const SizedBox(width: 10),
    ];
  }

  List<(String, VoidCallback)> _selectionCommands() {
    final l10n = context.l10n;
    return <(String, VoidCallback)>[
      (l10n.commonSelectAll, () => controller.handleSelect(checked: true)),
      (
        l10n.commonCopy,
        () => RequestUtils.onCopyOrMove<FavDetailItemModel>(
          context: context,
          isCopy: true,
          ctr: controller,
          mediaId: controller.mediaId,
          mid: controller.account.mid,
        ),
      ),
      (
        l10n.commonMove,
        () => RequestUtils.onCopyOrMove<FavDetailItemModel>(
          context: context,
          isCopy: false,
          ctr: controller,
          mediaId: controller.mediaId,
          mid: controller.account.mid,
        ),
      ),
      (l10n.commonDelete, controller.onRemove),
    ];
  }

  List<Widget> _selectActions(ThemeData theme, {required bool compact}) {
    final l10n = context.l10n;
    final actions = _selectionCommands();
    if (compact) {
      return [
        glassPopupButton<VoidCallback>(
          onSelected: (action) => action(),
          itemBuilder: (_) => [
            for (final (label, invoke) in actions)
              PopupMenuItem(value: invoke, child: Text(label)),
          ],
        ),
      ];
    }
    final btnStyle = TextButton.styleFrom(visualDensity: .compact);
    return [
      for (final (label, invoke) in actions)
        TextButton(
          style: btnStyle,
          onPressed: invoke,
          child: Text(
            label,
            style: label == l10n.commonSelectAll
                ? null
                : TextStyle(
                    color: label == l10n.commonDelete
                        ? theme.colorScheme.error
                        : theme.colorScheme.onSurfaceVariant,
                  ),
          ),
        ),
      const SizedBox(width: 10),
    ];
  }

  List<Widget> _browseActions() => [
    Obx(() {
      final attr = controller.folderInfo.value.attr;
      return attr == -1 || !BiliUtils.isPublicFav(attr)
          ? const SizedBox.shrink()
          : IconButton(
              iconSize: 22,
              tooltip: context.l10n.commonShare,
              onPressed: () => ShareUtils.shareText(
                'https://www.bilibili.com/medialist/detail/ml${controller.mediaId}',
              ),
              icon: const Icon(Icons.share),
            );
    }),
    pageOrderBtn,
    Obx(
      () {
        return glassPopupButton<FavOrderType>(
          icon: const Icon(Icons.sort),
          initialValue: controller.order.value,
          tooltip: context.l10n.favoriteSortMethod,
          onSelected: (value) => controller
            ..order.value = value
            ..onReload(),
          itemBuilder: (context) => FavOrderType.values
              .map(
                (e) => PopupMenuItem(
                  value: e,
                  child: Text(e.localizedLabel(context.l10n)),
                ),
              )
              .toList(),
        );
      },
    ),
  ];

  Widget _mobileIntro(BuildContext context, bool selecting) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = context.l10n;
    final loaded = controller.folderInfo.value;
    final folder = loaded.id == 0 ? _initialFolder ?? loaded : loaded;
    final owner = folder.upper;
    final ready = controller.loadingState.value.dataOrNull?.isNotEmpty == true;
    return SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    scheme.primary.withValues(alpha: .14),
                    scheme.surfaceContainerLow,
                  ],
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          flex: 4,
                          child: AspectRatio(
                            aspectRatio: 1.55,
                            child: LibraryFolderCover(
                              item: folder,
                              heroTag: controller.heroTag,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 5,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                folder.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (owner?.name != null && owner?.mid != null)
                                InkWell(
                                  onTap: () =>
                                      Get.toNamed('/member?mid=${owner.mid}'),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 5,
                                    ),
                                    child: Text(
                                      owner!.name!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(color: scheme.primary),
                                    ),
                                  ),
                                ),
                              if (folder.attr != -1)
                                Text(
                                  l10n.favoriteFolderSummary(
                                    folder.mediaCount,
                                    BiliUtils.isPublicFav(folder.attr)
                                        ? l10n.favoritePublic
                                        : l10n.favoritePrivate,
                                  ),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (folder.intro?.trim().isNotEmpty == true) ...[
                      const SizedBox(height: 10),
                      Text(
                        folder.intro!,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            AbsorbPointer(
              absorbing: selecting,
              child: Opacity(
                opacity: selecting ? .45 : 1,
                child: Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          onPressed: ready ? controller.toViewPlayAll : null,
                          icon: const Icon(Icons.play_arrow_rounded, size: 20),
                          label: Text(
                            l10n.commonPlayAll,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                    ..._browseActions(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _flexibleSpace(ThemeData theme) {
    final style = TextStyle(
      height: 1,
      fontSize: 12.5,
      color: theme.colorScheme.outline,
    );
    return FlexibleSpaceBar(
      background: Padding(
        padding: EdgeInsets.only(
          top: kToolbarHeight + padding.top + 10,
          left: 12 + padding.left,
          right: 12,
          bottom: 7,
        ),
        child: SizedBox(
          height: 110,
          child: Obx(
            () {
              final folderInfo = controller.folderInfo.value;
              return Row(
                spacing: 12,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Hero(
                        tag: controller.heroTag,
                        child: NetworkImgLayer(
                          width: 176,
                          height: 110,
                          src: folderInfo.cover,
                        ),
                      ),
                      Positioned(
                        right: 6,
                        top: 6,
                        child: Obx(() {
                          if (controller.isOwner ||
                              controller.loadingState.value is! Success) {
                            return const SizedBox.shrink();
                          }
                          bool isFav = folderInfo.favState == 1;
                          return iconButton(
                            size: 28,
                            iconSize: 18,
                            tooltip: isFav
                                ? context.l10n.commonRemoveFromFavorites
                                : context.l10n.commonAddToFavorites,
                            onPressed: () => controller.onFav(isFav),
                            icon: isFav
                                ? const Icon(Icons.favorite)
                                : const Icon(Icons.favorite_border),
                            bgColor: isFav
                                ? theme.colorScheme.secondaryContainer
                                : theme.colorScheme.onInverseSurface,
                            iconColor: isFav
                                ? theme.colorScheme.onSecondaryContainer
                                : theme.colorScheme.onSurfaceVariant,
                          );
                        }),
                      ),
                    ],
                  ),
                  if (folderInfo.title.isNotEmpty)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              folderInfo.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: theme.textTheme.titleMedium!.fontSize,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => Get.toNamed(
                              '/member?mid=${folderInfo.upper!.mid}',
                            ),
                            child: Text(
                              folderInfo.upper!.name!,
                              style: TextStyle(
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (folderInfo.intro?.isNotEmpty == true) ...[
                            Text(
                              folderInfo.intro!,
                              style: style,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                          ],
                          Text(
                            context.l10n.favoriteFolderSummary(
                              folderInfo.mediaCount,
                              BiliUtils.isPublicFav(folderInfo.attr)
                                  ? context.l10n.favoritePublic
                                  : context.l10n.favoritePrivate,
                            ),
                            style: style,
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildBody(
    DesktopSidePanelScope? panel,
    ThemeData theme,
    LoadingState<List<FavDetailItemModel>?> loadingState,
  ) {
    return switch (loadingState) {
      Loading() =>
        panel == null
            ? gridSkeleton
            : gridSkeletonWith(DesktopSidePanelScope.listGridDelegate),
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? PlatformUtils.isMobile && panel == null
                  ? SliverMainAxisGroup(
                      slivers: [
                        LibrarySliver(
                          layout: libraryLayout,
                          itemCount: response.length,
                          itemBuilder: (context, index) {
                            if (index == response.length - 1 &&
                                !controller.isEnd) {
                              controller.onLoadMore();
                            }
                            return FavVideoCardH(
                              item: response[index],
                              index: index,
                              ctr: controller,
                              libraryLayout: libraryLayout,
                            );
                          },
                        ),
                        if (!controller.filteredPagePending)
                          SliverToBoxAdapter(
                            child: SizedBox(
                              height: 56,
                              child: Center(
                                child: controller.isEnd
                                    ? const GlassListEnd()
                                    : const GlassMotion.dots(),
                              ),
                            ),
                          ),
                      ],
                    )
                  : SliverGrid.builder(
                      gridDelegate: panel == null
                          ? gridDelegate
                          : DesktopSidePanelScope.listGridDelegate,
                      itemBuilder: (context, index) {
                        if (index == response.length) {
                          if (controller.filteredPagePending) {
                            return const SizedBox.shrink();
                          }
                          controller.onLoadMore();
                          return Container(
                            height: 60,
                            alignment: Alignment.center,
                            child: controller.isEnd
                                ? const GlassListEnd()
                                : const GlassMotion.dots(),
                          );
                        }
                        FavDetailItemModel item = response[index];
                        return FavVideoCardH(
                          item: item,
                          index: index,
                          ctr: controller,
                        );
                      },
                      itemCount: response.length + 1,
                    )
            : HttpError(
                scene: GlassScene.favorite,
                onReload: controller.onReload,
              ),
      Error(:final errMsg) => HttpError(
        scene: GlassScene.favorite,
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    };
  }
}
