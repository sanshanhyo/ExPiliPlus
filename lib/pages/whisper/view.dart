import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/skeleton/whisper_item.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/grpc/bilibili/app/im/v1.pb.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/pages/msg_feed_top/at_me/view.dart';
import 'package:ex_piliplus/pages/msg_feed_top/like_me/view.dart';
import 'package:ex_piliplus/pages/msg_feed_top/reply_me/view.dart';
import 'package:ex_piliplus/pages/msg_feed_top/sys_msg/view.dart';
import 'package:ex_piliplus/pages/whisper/controller.dart';
import 'package:ex_piliplus/pages/whisper/widgets/item.dart';
import 'package:ex_piliplus/pages/whisper/widgets/mobile_inbox.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/extension/theme_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/three_dot_ext.dart';
import 'package:ex_piliplus/utils/theme_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class WhisperPage extends StatefulWidget {
  const WhisperPage({super.key});

  @override
  State<WhisperPage> createState() => _WhisperPageState();
}

class _WhisperPageState extends State<WhisperPage> {
  final _controller = Get.put(WhisperController());

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final padding = MediaQuery.viewPaddingOf(context);
    final panel = DesktopSidePanelScope.maybeOf(context);
    if (panel == null && PlatformUtils.isMobile) {
      return MobileInbox(
        controller: _controller,
        openFeed: (route) => _openFeed(route, null),
        runAction: _runAction,
      );
    }
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        automaticallyImplyLeading: panel == null,
        title: DesktopPanelTitle(
          '/whisper',
          child: Text(context.l10n.messagesTitle),
        ),
        actions: [
          IconButton(
            tooltip: context.l10n.messagesNewFollowers,
            onPressed: () => Get.toNamed(
              '/webview',
              parameters: {
                'url':
                    'https://www.bilibili.com/h5/follow/newFans?navhide=1&${ThemeUtils.themeUrl(theme.isDark)}',
              },
            ),
            icon: const Icon(Icons.account_circle_outlined),
          ),
          if (panel == null)
            Obx(() {
              final items = _controller.outsideItem.value;
              if (items == null || items.isEmpty) {
                return const SizedBox.shrink();
              }
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final item in items)
                    IconButton(
                      tooltip: item.hasTitle() ? item.title : null,
                      onPressed: () => _runAction(item),
                      icon: item.type.icon,
                    ),
                ],
              );
            })
          else
            IconButton(
              tooltip: context.l10n.commonRefresh,
              onPressed: _controller.onRefresh,
              icon: const Icon(Icons.refresh),
            ),
          Obx(() {
            final items = <ThreeDotItem>[
              ...?_controller.threeDotItems.value,
            ];
            if (panel != null) {
              final outsideItems = _controller.outsideItem.value ?? const [];
              items.insertAll(
                0,
                outsideItems.where((item) => !items.contains(item)).toList(),
              );
            }
            if (items.isEmpty) return const SizedBox.shrink();
            return glassPopupButton(
              itemBuilder: (_) => [
                for (final item in items)
                  PopupMenuItem(
                    onTap: () => _runAction(item),
                    child: Row(
                      children: [
                        item.type.icon,
                        if (panel == null)
                          Text('  ${item.type.localizedTitle(context, item)}')
                        else ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              item.type.localizedTitle(context, item),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            );
          }),
          if (panel != null) panel.leading(context),
          const SizedBox(width: 5),
        ],
      ),
      body: refreshIndicator(
        onRefresh: _controller.onRefresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            _buildTopItems(theme, padding, panel),
            SliverPadding(
              padding: EdgeInsets.only(
                bottom: padding.bottom + (panel != null ? 12 : 100),
              ),
              sliver: Obx(() => _buildBody(_controller.loadingState.value)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(LoadingState<List<Session>?> loadingState) {
    late final divider = Divider(
      indent: 72,
      endIndent: 20,
      height: 1,
      color: Colors.grey.withValues(alpha: 0.1),
    );
    return switch (loadingState) {
      Loading() => SliverList.builder(
        itemCount: 12,
        itemBuilder: (context, index) => const WhisperItemSkeleton(),
      ),
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverList.separated(
                itemCount: response.length,
                itemBuilder: (context, index) {
                  if (index == response.length - 1) {
                    _controller.onLoadMore();
                  }
                  final item = response[index];
                  return WhisperSessionItem(
                    item: item,
                    onSetTop: (isTop, id) =>
                        _controller.onSetTop(item, index, isTop, id),
                    onSetMute: (isMuted, talkerUid) =>
                        _controller.onSetMute(item, isMuted, talkerUid),
                    onRemove: (talkerId) =>
                        _controller.onRemove(index, talkerId),
                  );
                },
                separatorBuilder: (context, index) => divider,
              )
            : HttpError(onReload: _controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _controller.onReload,
      ),
    };
  }

  void _runAction(ThreeDotItem item) {
    item.type.action(context: context, controller: _controller, item: item);
  }

  Widget _buildTopItems(
    ThemeData theme,
    EdgeInsets padding,
    DesktopSidePanelScope? panel,
  ) {
    return SliverPadding(
      padding: EdgeInsets.only(left: padding.left, right: padding.right),
      sliver: SliverToBoxAdapter(
        child: Row(
          crossAxisAlignment: panel != null
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: List.generate(_controller.msgFeedTopItems.length, (index) {
            final item = _controller.msgFeedTopItems[index];
            void open() {
              if (!item.enabled) {
                SmartDialog.showToast(context.l10n.commonDisabled);
                return;
              }
              _controller.unreadCounts[index] = 0;
              _openFeed(item.route, panel);
            }

            final content = Padding(
              padding: panel == null
                  ? const EdgeInsets.all(10)
                  : const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Obx(() {
                    final count = _controller.unreadCounts[index];
                    return Badge(
                      isLabelVisible: count > 0,
                      label: Text(' $count '),
                      alignment: Alignment.topRight,
                      child: CircleAvatar(
                        radius: panel != null ? 18 : 22,
                        backgroundColor: theme.colorScheme.onInverseSurface,
                        child: Icon(
                          item.icon,
                          size: 20,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 6),
                  Text(
                    item.name,
                    maxLines: panel != null ? 2 : null,
                    overflow: panel != null ? TextOverflow.ellipsis : null,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13),
                  ),
                ],
              ),
            );
            if (panel == null) {
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: open,
                child: content,
              );
            }
            return Expanded(
              child: Tooltip(
                message: item.name,
                excludeFromSemantics: true,
                child: InkWell(onTap: open, child: content),
              ),
            );
          }),
        ),
      ),
    );
  }

  void _openFeed(String route, DesktopSidePanelScope? panel) {
    final page = switch (route) {
      '/replyMe' => const ReplyMePage(),
      '/atMe' => const AtMePage(),
      '/likeMe' => const LikeMePage(),
      '/sysMsg' => const SysMsgPage(),
      _ => null,
    };
    if (panel == null || page == null) {
      Get.toNamed(route);
    } else {
      panel.push<void>((_) => page, name: '/whisperPanel$route');
    }
  }
}
