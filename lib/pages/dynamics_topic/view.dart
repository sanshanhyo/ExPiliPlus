import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/models_new/dynamic/dyn_topic_feed/all_sort_by.dart';
import 'package:ex_piliplus/pages/dynamics_topic/mobile_topic_hero.dart';
import 'package:ex_piliplus/pages/member/widget/mobile_member_shell.dart';
import 'package:ex_piliplus/router/mobile_page_route.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/assets.dart';
import 'package:ex_piliplus/common/widgets/custom_icon.dart';
import 'package:ex_piliplus/common/widgets/dynamic_sliver_app_bar/dynamic_sliver_app_bar.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/pair.dart';
import 'package:ex_piliplus/common/widgets/selection_text.dart';
import 'package:ex_piliplus/common/widgets/sliver/sliver_pinned_header.dart';
import 'package:ex_piliplus/http/constants.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/image_type.dart';
import 'package:ex_piliplus/models_new/dynamic/dyn_topic_feed/fold_card_item.dart';
import 'package:ex_piliplus/models_new/dynamic/dyn_topic_feed/item.dart';
import 'package:ex_piliplus/models_new/dynamic/dyn_topic_top/top_details.dart';
import 'package:ex_piliplus/pages/common/fab_mixin.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/dynamic_panel.dart';
import 'package:ex_piliplus/pages/dynamics_create/view.dart';
import 'package:ex_piliplus/pages/dynamics_topic/controller.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/num_ext.dart';
import 'package:ex_piliplus/utils/extension/theme_ext.dart';
import 'package:ex_piliplus/utils/global_data.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/share_utils.dart';
import 'package:ex_piliplus/utils/theme_utils.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:ex_piliplus/utils/waterfall.dart';

import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';

class DynTopicPage extends StatefulWidget {
  const DynTopicPage({super.key});

  @override
  State<DynTopicPage> createState() => _DynTopicPageState();
}

class _DynTopicPageState extends State<DynTopicPage>
    with DynMixin, SingleTickerProviderStateMixin, BaseFabMixin, FabMixin {
  late EdgeInsets padding;
  late ColorScheme colorScheme;
  final DynTopicController _controller = Get.put(
    DynTopicController(),
    tag: Utils.generateRandomString(8),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    colorScheme = ColorScheme.of(context);
    padding = MediaQuery.viewPaddingOf(context);
  }

  void _join() {
    if (!_controller.isLogin) {
      SmartDialog.showToast(context.l10n.accountPleaseSignIn);
      return;
    }
    final id = int.tryParse(_controller.topicId);
    if (id == null) return;
    CreateDynPanel.onCreateDyn(
      context,
      topic: Pair(first: id, second: _controller.topicName),
    );
  }

  Widget _mobile() {
    final c = colorScheme;
    final l10n = context.l10n;
    return Scaffold(
      body: fabAnimWrapper(
        child: refreshIndicator(
          onRefresh: _controller.onRefresh,
          child: Obx(() {
            final data = _controller.topState.value.dataOrNull;
            final title = data?.topicItem?.name ?? _controller.topicName;
            final sorts = [
              for (final sort
                  in _controller.topicSortByConf.value?.allSortBy ??
                      const <AllSortBy>[])
                if (sort.sortBy != null && sort.sortName?.isNotEmpty == true)
                  sort,
            ];
            final current = sorts.indexWhere(
              (s) => s.sortBy == _controller.sortBy,
            );
            return DefaultTabController(
              key: ValueKey(sorts.map((s) => s.sortBy).join(',')),
              length: sorts.length,
              initialIndex: current < 0 ? 0 : current,
              animationDuration: MobilePageRoute.tabDuration(context),
              child: MobileMemberShell(
                name: title,
                onShare: () => ShareUtils.shareText(
                  '$title https://m.bilibili.com/topic-detail?topic_id=${_controller.topicId}',
                ),
                menu: glassPopupButton<int>(
                  icon: const Icon(Icons.more_horiz_rounded),
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 0, child: Text(l10n.commonCopyLink)),
                    PopupMenuItem(value: 1, child: Text(l10n.commonReport)),
                  ],
                  onSelected: (action) {
                    if (action == 0) {
                      Utils.copyText(
                        'https://m.bilibili.com/topic-detail?topic_id=${_controller.topicId}',
                      );
                      return;
                    }
                    if (!_controller.isLogin) {
                      SmartDialog.showToast(l10n.accountPleaseSignIn);
                      return;
                    }
                    PageUtils.inAppWebview(
                      '${HttpString.baseUrl}/h5/topic-active/topic-report?topic_id=${_controller.topicId}&topic_name=${Uri.encodeQueryComponent(title)}&${ThemeUtils.themeUrl(c.isDark)}',
                    );
                  },
                ),
                heroBuilder: (_) => Obx(
                  () => MobileTopicHero(
                    name: title,
                    detail: data,
                    liked: _controller.isLike.value,
                    saved: _controller.isFav.value,
                    onLike: _controller.onLike,
                    onFavorite: _controller.onFav,
                    onCreator: (id) => Get.toNamed('/member?mid=$id'),
                  ),
                ),
                tabController: null,
                tabs: [for (final sort in sorts) Tab(text: sort.sortName)],
                onTap: (index) {
                  final value = sorts[index].sortBy!;
                  if (value != _controller.sortBy) _controller.onSort(value);
                },
                content: CustomScrollView(
                  key: ValueKey(_controller.sortBy),
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.only(
                        bottom: padding.bottom + 92,
                        top: 6,
                      ),
                      sliver: buildPage(
                        Obx(() => _buildBody(_controller.loadingState.value)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: SlideTransition(
        position: fabAnimation,
        child: GlassSurface(
          level: GlassLevel.light,
          color: c.primaryContainer,
          radius: 30,
          child: TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: c.onPrimaryContainer,
              minimumSize: const Size(140, 52),
              padding: const EdgeInsets.symmetric(horizontal: 22),
            ),
            onPressed: _join,
            icon: const Icon(Icons.add_rounded),
            label: Text(
              l10n.topicJoin,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (PlatformUtils.isMobile) return _mobile();
    return Material(
      child: Stack(
        clipBehavior: .none,
        children: [
          refreshIndicator(
            onRefresh: _controller.onRefresh,
            child: fabAnimWrapper(
              child: CustomScrollView(
                controller: _controller.scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  Obx(
                    () => _buildAppBar(
                      colorScheme,
                      padding,
                      _controller.topState.value,
                    ),
                  ),
                  Obx(() {
                    final allSortBy =
                        _controller.topicSortByConf.value?.allSortBy;
                    if (allSortBy != null && allSortBy.isNotEmpty) {
                      return SliverPinnedHeader(
                        backgroundColor: colorScheme.surface,
                        child: Padding(
                          padding: EdgeInsets.only(
                            left: 12 + padding.left,
                            top: 6,
                            bottom: 6,
                          ),
                          child: Builder(
                            builder: (context) {
                              return ToggleButtons(
                                fillColor: colorScheme.secondaryContainer,
                                selectedColor: colorScheme.onSecondaryContainer,
                                constraints: const BoxConstraints(
                                  minWidth: 54,
                                  minHeight: 24,
                                ),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                borderRadius: const .all(.circular(25)),
                                onPressed: (index) {
                                  _controller.onSort(allSortBy[index].sortBy!);
                                  (context as Element).markNeedsBuild();
                                },
                                isSelected: allSortBy
                                    .map((e) => e.sortBy == _controller.sortBy)
                                    .toList(),
                                children: allSortBy.map((e) {
                                  return Text(
                                    e.sortName!,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      height: 1,
                                    ),
                                    strutStyle: const StrutStyle(
                                      height: 1,
                                      leading: 0,
                                      fontSize: 13,
                                    ),
                                    textScaler: TextScaler.noScaling,
                                  );
                                }).toList(),
                              );
                            },
                          ),
                        ),
                      );
                    }
                    return const SliverToBoxAdapter();
                  }),
                  SliverPadding(
                    padding: EdgeInsets.only(
                      left: padding.left,
                      right: padding.right,
                      bottom: padding.bottom + 100,
                    ),
                    sliver: buildPage(
                      Obx(() => _buildBody(_controller.loadingState.value)),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            right: padding.right + kFloatingActionButtonMargin,
            bottom: 0,
            child: SlideTransition(
              position: fabAnimation,
              child: Padding(
                padding: .only(
                  bottom: padding.bottom + kFloatingActionButtonMargin,
                ),
                child: FloatingActionButton.extended(
                  onPressed: _join,
                  icon: const Icon(CustomIcons.topic_tag, size: 20),
                  label: Text(context.l10n.topicJoin),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppBar(
    ColorScheme colorScheme,
    EdgeInsets padding,
    LoadingState<TopDetails?> topState,
  ) {
    return switch (topState) {
      Loading() => const SliverAppBar(),
      Success(:final response) when response != null => DynamicSliverAppBar.medium(
        onPerformLayout: (value) => _controller.appbarOffset =
            value.height - kToolbarHeight - padding.top,
        title: IgnorePointer(child: Text(response.topicItem!.name)),
        flexibleSpace: Container(
          decoration: BoxDecoration(
            image: DecorationImage(
              image: ResizeImage(
                width: MediaQuery.widthOf(context).cacheSize(context),
                const AssetImage(Assets.topicHeader),
              ),
              filterQuality: FilterQuality.low,
              fit: BoxFit.cover,
            ),
          ),
          padding: EdgeInsets.only(
            top: padding.top,
            left: 12 + padding.left,
            right: 12 + padding.right,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: kToolbarHeight,
                alignment: Alignment.centerLeft,
                margin: const EdgeInsets.only(left: 45, right: 78),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Get.toNamed(
                    '/member?mid=${response.topicCreator!.uid}',
                  ),
                  child: Row(
                    spacing: 10,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      NetworkImgLayer(
                        width: 28,
                        height: 28,
                        src: response.topicCreator!.face!,
                        type: ImageType.avatar,
                      ),
                      Flexible(
                        child: Text(
                          response.topicCreator!.name!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        context.l10n.topicStarted,
                        style: TextStyle(color: colorScheme.outline),
                      ),
                    ],
                  ),
                ),
              ),
              Text(
                response.topicItem!.name,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              SelectionText(
                response.topicItem!.description!,
                style: TextStyle(color: colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Text(
                    context.l10n.topicStats(
                      NumUtils.numFormat(response.topicItem!.view),
                      NumUtils.numFormat(response.topicItem!.discuss),
                    ),
                    style: TextStyle(
                      fontSize: 13,
                      color: colorScheme.outline,
                    ),
                  ),
                  const Spacer(),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        width: 1,
                        color: colorScheme.outline.withValues(alpha: 0.2),
                      ),
                      foregroundColor: _controller.isLike.value
                          ? null
                          : colorScheme.onSurfaceVariant,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      visualDensity: const VisualDensity(
                        horizontal: -4,
                        vertical: -4,
                      ),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: _controller.onLike,
                    icon: _controller.isLike.value
                        ? const Icon(FontAwesomeIcons.solidThumbsUp, size: 13)
                        : const Icon(FontAwesomeIcons.thumbsUp, size: 13),
                    label: Text(
                      NumUtils.numFormat(response.topicItem!.like),
                      style: const TextStyle(fontSize: 13),
                      textScaler: TextScaler.noScaling,
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        width: 1,
                        color: colorScheme.outline.withValues(alpha: 0.2),
                      ),
                      foregroundColor: _controller.isFav.value
                          ? null
                          : colorScheme.onSurfaceVariant,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      visualDensity: const .new(horizontal: -4, vertical: -4),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: _controller.onFav,
                    icon: _controller.isFav.value
                        ? const Icon(FontAwesomeIcons.solidStar, size: 13)
                        : const Icon(FontAwesomeIcons.star, size: 13),
                    label: Text(
                      NumUtils.numFormat(response.topicItem!.fav),
                      style: const TextStyle(fontSize: 13),
                      textScaler: TextScaler.noScaling,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
        actions: [
          IconButton(
            onPressed: () => ShareUtils.shareText(
              '${_controller.topicName} https://m.bilibili.com/topic-detail?topic_id=${_controller.topicId}',
            ),
            // https://www.bilibili.com/v/topic/detail?topic_id=${_controller.topicId}
            icon: const Icon(MdiIcons.share),
          ),
          glassPopupButton(
            itemBuilder: (context) {
              return [
                PopupMenuItem(
                  onTap: _controller.onFav,
                  child: Text(
                    _controller.isFav.value
                        ? context.l10n.commonRemoveFromFavorites
                        : context.l10n.commonAddToFavorites,
                  ),
                ),
                PopupMenuItem(
                  child: Text(context.l10n.commonReport),
                  onTap: () {
                    if (!_controller.isLogin) {
                      SmartDialog.showToast(context.l10n.accountPleaseSignIn);
                      return;
                    }
                    PageUtils.inAppWebview(
                      '${HttpString.baseUrl}/h5/topic-active/topic-report?topic_id=${_controller.topicId}&topic_name=${_controller.topicName}&${ThemeUtils.themeUrl(colorScheme.isDark)}',
                    );
                  },
                ),
              ];
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      _ => SliverAppBar(
        pinned: true,
        title: Text(_controller.topicName),
      ),
    };
  }

  Widget _buildBody(LoadingState<List<TopicCardItem>?> loadingState) {
    return switch (loadingState) {
      Loading() => dynSkeleton,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? GlobalData().dynamicsWaterfallFlow
                  ? SliverMasonryGrid(
                      crossAxisSpacing: 4,
                      gridDelegate: dynGridDelegate,
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => _itemBuilder(response, index),
                        childCount: response.length,
                      ),
                    )
                  : SliverList.builder(
                      itemBuilder: (context, index) =>
                          _itemBuilder(response, index),
                      itemCount: response.length,
                    )
            : HttpError(onReload: _controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _controller.onReload,
      ),
    };
  }

  Widget _itemBuilder(List<TopicCardItem> list, int index) {
    if (index == list.length - 1) {
      _controller.onLoadMore();
    }

    final item = list[index];

    if (item.dynamicCardItem case final dynamicCardItem?) {
      return DynamicPanel(
        item: dynamicCardItem,
        mobileWaterfall: PlatformUtils.isMobile
            ? GlobalData().dynamicsWaterfallFlow
            : null,
      );
    }

    if (item.foldCardItem case final foldCardItem?) {
      return _buildFoldItem(foldCardItem);
    }

    return Text(item.topicType ?? 'err');
  }

  Widget _buildFoldItem(FoldCardItem item) {
    return Padding(
      padding: const .only(top: 12),
      child: Material(
        color: colorScheme.outline.withValues(alpha: .05),
        child: InkWell(
          onTap: _controller.topicFold,
          child: Padding(
            padding: const .symmetric(vertical: 10),
            child: Row(
              mainAxisSize: .min,
              mainAxisAlignment: .center,
              children: [
                Text(item.foldDesc!),
                const Icon(Icons.keyboard_arrow_right, size: 22),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
