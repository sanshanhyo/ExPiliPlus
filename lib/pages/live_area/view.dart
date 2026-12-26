import 'package:ex_piliplus/pages/live/widgets/mobile_live_discovery.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/button/icon_button.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/keep_alive_wrapper.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/loading_widget.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/image_type.dart';
import 'package:ex_piliplus/models_new/live/live_area_list/area_item.dart';
import 'package:ex_piliplus/models_new/live/live_area_list/area_list.dart';
import 'package:ex_piliplus/pages/live_area/controller.dart';
import 'package:ex_piliplus/pages/live_area_detail/view.dart';
import 'package:ex_piliplus/pages/search/widgets/search_text.dart';
import 'package:ex_piliplus/utils/extension/iterable_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_sortable_wrap/sortable_wrap.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

class LiveAreaPage extends StatefulWidget {
  const LiveAreaPage({super.key});

  @override
  State<LiveAreaPage> createState() => _LiveAreaPageState();
}

class _LiveAreaPageState extends State<LiveAreaPage> {
  final _controller = Get.put(LiveAreaController());

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final padding = MediaQuery.viewPaddingOf(context);
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: liveBrowseBar(
        title: Text(context.l10n.liveAllTags),
        actions: _controller.isLogin
            ? [
                TextButton(
                  onPressed: _controller.onEdit,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Obx(
                    () => Text(
                      _controller.isEditing.value
                          ? context.l10n.commonDone
                          : context.l10n.commonEdit,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
              ]
            : null,
      ),
      body: Padding(
        padding: EdgeInsets.only(left: padding.left, right: padding.right),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_controller.isLogin)
              Obx(() => _buildFavWidget(theme, _controller.favState.value)),
            Expanded(
              child: Obx(
                () => _buildBody(
                  theme,
                  padding.bottom,
                  _controller.loadingState.value,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    ThemeData theme,
    double bottom,
    LoadingState<List<AreaList>?> loadingState,
  ) {
    return switch (loadingState) {
      Loading() => const SizedBox.shrink(),
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  liveCategories(
                    context,
                    controller: _controller.tabController,
                    tabs: response.map((e) => Tab(text: e.name)).toList(),
                  ),
                  Expanded(
                    child: tabBarView(
                      controller: _controller.tabController,
                      children: response
                          .map(
                            (e) => KeepAliveWrapper(
                              child: e.areaList.isNullOrEmpty
                                  ? const SizedBox.shrink()
                                  : GridView.builder(
                                      padding: EdgeInsets.only(
                                        left: PlatformUtils.isMobile ? 12 : 0,
                                        right: PlatformUtils.isMobile ? 12 : 0,
                                        top: 12,
                                        bottom: bottom + 100,
                                      ),
                                      gridDelegate:
                                          const SliverGridDelegateWithMaxCrossAxisExtent(
                                            maxCrossAxisExtent: 100,
                                            mainAxisSpacing: 10,
                                            crossAxisSpacing: 10,
                                            mainAxisExtent: 80,
                                          ),
                                      itemCount: e.areaList!.length,
                                      itemBuilder: (context, index) {
                                        final item = e.areaList![index];
                                        return _tagItem(
                                          theme: theme,
                                          item: item,
                                          onPressed: () {
                                            // success
                                            bool? isFav =
                                                _controller.favInfo[item.id];
                                            if (isFav == true) {
                                              _controller.favInfo[item.id] =
                                                  false;
                                              _controller.favState
                                                ..value.data.remove(item)
                                                ..refresh();
                                              (context as Element)
                                                  .markNeedsBuild();
                                            } else {
                                              // check
                                              if (_controller
                                                  .favState
                                                  .value
                                                  .isSuccess) {
                                                _controller.favInfo[item.id] =
                                                    true;
                                                _controller.favState
                                                  ..value.data.add(item)
                                                  ..refresh();
                                                (context as Element)
                                                    .markNeedsBuild();
                                              }
                                            }
                                          },
                                        );
                                      },
                                    ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ],
              )
            : scrollErrorWidget(onReload: _controller.onReload),
      Error(:final errMsg) => scrollErrorWidget(
        errMsg: errMsg,
        onReload: _controller.onReload,
      ),
    };
  }

  Widget _buildFavWidget(
    ThemeData theme,
    LoadingState<List<AreaItem>?> loadingState,
  ) {
    if (loadingState case Success(:final response)) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '${context.l10n.liveFavoriteTags}  '),
                  if (!PlatformUtils.isMobile)
                    TextSpan(
                      text: context.l10n.liveTapTagHint,
                      style: TextStyle(
                        fontSize: 13,
                        color: theme.colorScheme.outline,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (response != null && response.isNotEmpty) ...[
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .25,
                ),
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 5, right: 6),
                    child: SortableWrap(
                      onSortStart: (index) =>
                          _controller.isEditing.value = true,
                      onSorted: (int oldIndex, int newIndex) {
                        response.insert(newIndex, response.removeAt(oldIndex));
                      },
                      spacing: 12,
                      runSpacing: 8,
                      children: response
                          .map(
                            (item) => _favTagItem(
                              theme: theme,
                              item: item,
                              onPressed: () {
                                response.remove(item);
                                _controller
                                  ..favInfo[item.id] = false
                                  ..favState.refresh();
                              },
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
            ],
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _tagItem({
    required ThemeData theme,
    required AreaItem item,
    required VoidCallback onPressed,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (_controller.isEditing.value) {
          if (item.id != 0) {
            onPressed();
          }
          return;
        }

        Get.to(
          LiveAreaDetailPage(
            areaId: item.id,
            parentAreaId: item.parentId,
            parentName: item.parentName ?? '',
          ),
        );
      },
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          if (PlatformUtils.isMobile)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: theme.colorScheme.outlineVariant.withValues(
                      alpha: .22,
                    ),
                    width: .6,
                  ),
                ),
              ),
            ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NetworkImgLayer(
                width: 45,
                height: 45,
                src: item.pic,
                type: ImageType.emote,
              ),
              const SizedBox(height: 4),
              Flexible(
                child: Text(
                  item.name!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
          if (item.id != 0)
            Positioned(
              top: 0,
              right: 16,
              child: Obx(() {
                if (_controller.isEditing.value) {
                  if (_controller.favState.value case Success(
                    :final response,
                  )) {
                    bool? isFav = _controller.favInfo[item.id];
                    if (isFav == null) {
                      isFav = response.contains(item);
                      _controller.favInfo[item.id] = isFav;
                    }
                    return iconButton(
                      size: 17,
                      iconSize: 13,
                      icon: isFav
                          ? const Icon(MdiIcons.check)
                          : const Icon(MdiIcons.plus),
                      bgColor: isFav
                          ? theme.colorScheme.onInverseSurface
                          : theme.colorScheme.secondaryContainer,
                      iconColor: isFav
                          ? theme.colorScheme.outline
                          : theme.colorScheme.onSecondaryContainer,
                      onPressed: onPressed,
                    );
                  }
                }
                return const SizedBox.shrink();
              }),
            ),
        ],
      ),
    );
  }

  Widget _favTagItem({
    required ThemeData theme,
    required AreaItem item,
    required VoidCallback onPressed,
  }) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(
              color: PlatformUtils.isMobile
                  ? theme.colorScheme.primary.withValues(alpha: .18)
                  : theme.colorScheme.outline,
            ),
            color: PlatformUtils.isMobile
                ? theme.colorScheme.primary.withValues(alpha: .08)
                : theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(
              PlatformUtils.isMobile ? 22 : 4,
            ),
          ),
          child: SearchText(
            text: item.name!,
            fontSize: 14,
            bgColor: Colors.transparent,
            padding: .symmetric(
              horizontal: 12,
              vertical: PlatformUtils.isMobile ? 8 : 4,
            ),
            onTap: (value) {
              if (_controller.isEditing.value) {
                onPressed();
                return;
              }

              Get.to(
                LiveAreaDetailPage(
                  areaId: item.id,
                  parentAreaId: item.parentId,
                  parentName: item.parentName ?? '',
                ),
              );
            },
          ),
        ),
        Positioned(
          right: -4,
          top: -4,
          child: Obx(() {
            if (_controller.isEditing.value) {
              final isDark = theme.brightness == Brightness.dark;
              return iconButton(
                size: 16,
                iconSize: 12,
                icon: const Icon(Icons.horizontal_rule),
                bgColor: isDark
                    ? theme.colorScheme.error
                    : theme.colorScheme.errorContainer,
                iconColor: isDark
                    ? theme.colorScheme.onError
                    : theme.colorScheme.onErrorContainer,
                onPressed: onPressed,
              );
            }
            return const SizedBox.shrink();
          }),
        ),
      ],
    );
  }
}
