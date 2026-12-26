import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/pages/dynamics_select_topic/recent_topics.dart';
import 'package:ex_piliplus/pages/dynamics_select_topic/widgets/mobile_topic_row.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';

import 'dart:async';
import 'dart:math';

import 'package:ex_piliplus/common/widgets/flutter/draggable_scrollable_sheet.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/loading_widget.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/dynamic/dyn_topic_top/topic_item.dart';
import 'package:ex_piliplus/pages/dynamics_select_topic/controller.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/pages/dynamics_select_topic/widgets/item.dart';
import 'package:ex_piliplus/pages/search/controller.dart'
    show DebounceStreamState;
import 'package:ex_piliplus/utils/extension/scroll_controller_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class SelectTopicPanel extends StatefulWidget {
  const SelectTopicPanel({
    super.key,
    this.scrollController,
    this.onCachePos,
  });

  final ScrollController? scrollController;
  final ValueChanged<double>? onCachePos;

  static Future<TopicItem?> onSelectTopic(
    BuildContext context, {
    double offset = 0,
    ValueChanged<double>? onCachePos,
  }) {
    return showGlassSheet<TopicItem?>(
      kind: SheetKind.immersive,
      context: Get.context!,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxWidth: min(600, MediaQuery.shortestSideOf(context)),
      ),
      builder: (context) => TopicDraggableScrollableSheet(
        expand: false,
        snap: true,
        minChildSize: 0,
        maxChildSize: 1,
        initialChildSize: offset == 0 ? 0.65 : 1,
        initialScrollOffset: offset,
        snapSizes: const [0.65],
        builder: (context, scrollController) => SelectTopicPanel(
          scrollController: scrollController,
          onCachePos: onCachePos,
        ),
      ),
    );
  }

  @override
  State<SelectTopicPanel> createState() => _SelectTopicPanelState();
}

class _SelectTopicPanelState
    extends DebounceStreamState<SelectTopicPanel, String> {
  final _controller = Get.put(SelectTopicController());
  @override
  Duration get duration => const Duration(milliseconds: 300);

  @override
  void initState() {
    super.initState();
    if (_controller.loadingState.value is Error ||
        _controller.query.value != _controller.controller.text.trim()) {
      _controller.query.value = _controller.controller.text.trim();
      _controller.onReload();
    }
  }

  @override
  void onValueChanged(String value) => _controller
    ..query.value = value.trim()
    ..enableClear.value = value.isNotEmpty
    ..onRefresh().whenComplete(
      () => WidgetsBinding.instance.addPostFrameCallback(
        (_) {
          if (mounted) widget.scrollController?.jumpToTop();
        },
      ),
    );

  void _choose(TopicItem item) {
    unawaited(RecentTopics.remember(item).catchError((Object _) {}));
    Navigator.of(context).pop(item);
  }

  Widget _mobilePicker() {
    final l10n = context.l10n;
    final colors = ColorScheme.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final height = MediaQuery.sizeOf(context).height;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Grow the viewport with the keyboard without covering the search row
        // when the sheet is still at its initial snap point.
        final bottom = keyboard.clamp(
          0.0,
          max(0.0, constraints.maxHeight - 150),
        );
        final tiny = constraints.maxHeight - bottom < 210 || height < 450;
        final extent = max(150.0, constraints.maxHeight);
        return ClipRect(
          child: OverflowBox(
            alignment: Alignment.topCenter,
            minHeight: extent,
            maxHeight: extent,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottom.toDouble()),
              child: Column(
                children: [
                  if (!tiny) ...[
                    Container(
                      margin: const EdgeInsets.only(top: 9, bottom: 4),
                      width: 34,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colors.outline.withValues(alpha: .45),
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                    SizedBox(
                      height: 48,
                      child: NavigationToolbar(
                        centerMiddle: true,
                        leading: const Padding(
                          padding: EdgeInsets.only(left: 8),
                          child: CloseButton(),
                        ),
                        middle: Text(
                          l10n.feedSelectTopic,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 17,
                          ),
                        ),
                      ),
                    ),
                  ],
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                    child: Row(
                      children: [
                        if (tiny) const CloseButton(),
                        Expanded(
                          child: ValueListenableBuilder(
                            valueListenable: _controller.controller,
                            builder: (context, value, _) => TextField(
                              controller: _controller.controller,
                              focusNode: _controller.focusNode,
                              onChanged: ctr!.add,
                              textInputAction: TextInputAction.search,
                              decoration: glassInput(
                                context,
                                InputDecoration(
                                  hintText: l10n.topicSearchHint,
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  prefixIcon: const Icon(
                                    Icons.search_rounded,
                                    size: 22,
                                  ),
                                  suffixIcon: value.text.isEmpty
                                      ? null
                                      : IconButton(
                                          tooltip: l10n.commonClear,
                                          icon: const Icon(
                                            Icons.cancel_rounded,
                                            size: 18,
                                          ),
                                          onPressed: () {
                                            _controller.controller.clear();
                                            ctr!.add('');
                                          },
                                        ),
                                ),
                                radius: 26,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: NotificationListener<ScrollEndNotification>(
                      onNotification: (n) {
                        if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
                          widget.onCachePos?.call(n.metrics.pixels);
                        }
                        return false;
                      },
                      child: Obx(() {
                        final state = _controller.loadingState.value;
                        final items = state.dataOrNull;
                        final query = _controller.query.value;
                        final recent = query.isEmpty
                            ? RecentTopics.read()
                            : const <TopicItem>[];
                        return CustomScrollView(
                          controller: widget.scrollController,
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          physics: const AlwaysScrollableScrollPhysics(),
                          slivers: [
                            if (recent.isNotEmpty)
                              SliverPadding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                ),
                                sliver: SliverToBoxAdapter(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              l10n.topicRecent,
                                              style: const TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                          IconButton(
                                            icon: const Icon(
                                              Icons.delete_outline_rounded,
                                              size: 19,
                                            ),
                                            tooltip: l10n.commonClear,
                                            onPressed: () async {
                                              if (!await showConfirmDialog(
                                                context: context,
                                                title: Text(
                                                  '${l10n.commonClear} ${l10n.topicRecent}',
                                                ),
                                                actionType:
                                                    ConfirmAction.delete,
                                              )) {
                                                return;
                                              }
                                              await RecentTopics.clear();
                                              if (mounted) setState(() {});
                                            },
                                          ),
                                        ],
                                      ),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 7,
                                        children: [
                                          for (final topic in recent)
                                            ActionChip(
                                              avatar: const Icon(
                                                Icons.tag_rounded,
                                                size: 16,
                                              ),
                                              label: Text(
                                                topic.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              onPressed: () => _choose(topic),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                    ],
                                  ),
                                ),
                              ),
                            if (query.isEmpty && items?.isNotEmpty == true)
                              SliverToBoxAdapter(
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    18,
                                    8,
                                    18,
                                    2,
                                  ),
                                  child: Text(
                                    l10n.topicRecommended,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            if (state is Loading)
                              linearLoading
                            else if (items != null && items.isNotEmpty)
                              SliverList.builder(
                                itemCount: items.length,
                                itemBuilder: (context, index) {
                                  if (index == items.length - 1) {
                                    _controller.onLoadMore();
                                  }
                                  final topic = items[index];
                                  return MobileTopicRow(
                                    topic: topic,
                                    keyword: query,
                                    onTap: () => _choose(topic),
                                  );
                                },
                              )
                            else
                              HttpError(
                                scene: GlassScene.search,
                                errMsg: state is Error ? state.errMsg : null,
                                onReload: _controller.onReload,
                              ),
                            SliverToBoxAdapter(
                              child: SizedBox(
                                height:
                                    MediaQuery.viewPaddingOf(context).bottom +
                                    16,
                              ),
                            ),
                          ],
                        );
                      }),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (PlatformUtils.isMobile) return _mobilePicker();
    final theme = Theme.of(context);
    return Column(
      children: [
        SizedBox(
          height: 35,
          child: Center(
            child: Container(
              width: 32,
              height: 3,
              decoration: BoxDecoration(
                color: theme.colorScheme.outline,
                borderRadius: const BorderRadius.all(Radius.circular(3)),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 16, right: 16, bottom: 5),
          child: TextField(
            focusNode: _controller.focusNode,
            controller: _controller.controller,
            onChanged: ctr!.add,
            decoration: InputDecoration(
              visualDensity: .standard,
              border: const OutlineInputBorder(
                gapPadding: 0,
                borderSide: BorderSide.none,
                borderRadius: BorderRadius.all(Radius.circular(25)),
              ),
              isDense: true,
              filled: true,
              fillColor: theme.colorScheme.onInverseSurface,
              hintText: context.l10n.topicSearchHint,
              hintStyle: const TextStyle(fontSize: 14),
              prefixIcon: const Padding(
                padding: EdgeInsets.only(left: 12, right: 4),
                child: Icon(Icons.search, size: 20),
              ),
              prefixIconConstraints: const BoxConstraints(
                minHeight: 0,
                minWidth: 0,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 6,
              ),
              suffixIcon: Obx(
                () => _controller.enableClear.value
                    ? Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: GestureDetector(
                          child: Container(
                            padding: const EdgeInsetsDirectional.all(2),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: theme.colorScheme.secondaryContainer,
                            ),
                            child: Icon(
                              Icons.clear,
                              size: 16,
                              color: theme.colorScheme.onSecondaryContainer,
                            ),
                          ),
                          onTap: () => _controller
                            ..enableClear.value = false
                            ..controller.clear()
                            ..query.value = ''
                            ..onRefresh().whenComplete(
                              () =>
                                  WidgetsBinding.instance.addPostFrameCallback(
                                    (_) {
                                      if (mounted) {
                                        widget.scrollController?.jumpToTop();
                                      }
                                    },
                                  ),
                            ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              suffixIconConstraints: const BoxConstraints(
                minHeight: 0,
                minWidth: 0,
              ),
            ),
          ),
        ),
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification is UserScrollNotification) {
                if (_controller.focusNode.hasFocus) {
                  _controller.focusNode.unfocus();
                }
              } else if (notification is ScrollEndNotification) {
                widget.onCachePos?.call(notification.metrics.pixels);
              }
              return false;
            },
            child: Obx(() => _buildBody(theme, _controller.loadingState.value)),
          ),
        ),
      ],
    );
  }

  Widget _buildBody(
    ThemeData theme,
    LoadingState<List<TopicItem>?> loadingState,
  ) {
    return switch (loadingState) {
      Loading() => m3eLoading,
      Success<List<TopicItem>?>(:final response) =>
        response != null && response.isNotEmpty
            ? ListView.builder(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
                ),
                controller: widget.scrollController,
                itemBuilder: (context, index) {
                  if (index == response.length - 1) {
                    _controller.onLoadMore();
                  }
                  return DynTopicItem(
                    item: response[index],
                    onTap: (item) => Get.back(result: item),
                  );
                },
                itemCount: response.length,
              )
            : _errWidget(),
      Error(:final errMsg) => _errWidget(errMsg),
    };
  }

  Widget _errWidget([String? errMsg]) => scrollErrorWidget(
    errMsg: errMsg,
    controller: widget.scrollController,
    onReload: _controller.onReload,
  );
}
