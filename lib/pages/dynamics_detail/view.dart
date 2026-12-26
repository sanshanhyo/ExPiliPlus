import 'package:ex_piliplus/utils/platform_utils.dart';
import 'dart:async';
import 'dart:math';

import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/common/widgets/custom_icon.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/flutter/text_field/controller.dart';
import 'package:ex_piliplus/common/widgets/gesture/horizontal_drag_gesture_recognizer.dart';
import 'package:ex_piliplus/common/widgets/pair.dart';
import 'package:ex_piliplus/common/widgets/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/scroll_behavior.dart'
    show NoOverscrollIndicator;
import 'package:ex_piliplus/common/widgets/scroll_physics.dart'
    show ReloadScrollPhysics, platformAlwaysClampingPhysics;
import 'package:ex_piliplus/common/widgets/sliver/sliver_pinned_header.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/desktop_reply_toolbar.dart';
import 'package:ex_piliplus/common/widgets/sliver/sliver_to_box_adapter.dart';
import 'package:ex_piliplus/common/widgets/tap_region_surface.dart';
import 'package:ex_piliplus/http/constants.dart';
import 'package:ex_piliplus/http/dynamics.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/reply/reply_option_type.dart';
import 'package:ex_piliplus/models/dynamics/result.dart';
import 'package:ex_piliplus/pages/common/dyn/common_dyn_page.dart';
import 'package:ex_piliplus/pages/common/dyn/like_list/controller.dart';
import 'package:ex_piliplus/pages/common/dyn/like_list/view.dart';
import 'package:ex_piliplus/pages/common/dyn/repost_list/controller.dart';
import 'package:ex_piliplus/pages/common/dyn/repost_list/view.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/author_panel.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/dynamic_panel.dart';
import 'package:ex_piliplus/pages/dynamics_create/view.dart';
import 'package:ex_piliplus/pages/dynamics_detail/controller.dart';
import 'package:ex_piliplus/pages/dynamics_repost/view.dart';
import 'package:ex_piliplus/utils/extension/get_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/grid.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/utils/reply_scheme_helper.dart';
import 'package:ex_piliplus/utils/request_utils.dart';
import 'package:ex_piliplus/utils/share_utils.dart';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';

class DynamicDetailPage extends StatefulWidget {
  const DynamicDetailPage({super.key});

  @override
  State<DynamicDetailPage> createState() => _DynamicDetailPageState();
}

class _DynamicDetailPageState extends CommonDynPageMultiState<DynamicDetailPage>
    with DynReplyLocateStateMixin {
  @override
  late final DynamicDetailController controller;
  late final DynRepostController _repostController;
  late final DynLikeController _likeController;

  final _nested = GlobalKey<NestedScrollViewState>();
  final _readingReplies = ValueNotifier(false);

  bool get _mobilePortrait => isPortrait && !desktopReplies;

  late final RxBool _isRefreshing = false.obs;

  void _stopRefresh() {
    if (!mounted) return;
    _isRefreshing.value = false;
  }

  void _onRefresh(Future<void> future) {
    _isRefreshing.value = true;
    future.whenComplete(_stopRefresh);
  }

  @override
  dynamic get arguments => {'item': controller.dynItem};

  @override
  void initState() {
    super.initState();
    final Map args = Get.arguments;
    final item = args['item'] as DynamicItemModel;
    final id = item.idStr.toString();
    if (args['viewComment'] == true || args.containsKey(rootRpIdKey)) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _jumpToComment(null, immediate: true),
      );
    }
    final stat = item.modules.moduleStat;
    controller = Get.putOrFind<DynamicDetailController>(
      () => DynamicDetailController(count: stat?.comment?.count ?? -1),
      tag: id,
    );
    _repostController = Get.putOrFind<DynRepostController>(
      () => DynRepostController(id, count: stat?.forward?.count ?? -1),
      tag: id,
    );
    _likeController = Get.putOrFind<DynLikeController>(
      () => DynLikeController(id, count: stat?.like?.count ?? -1),
      tag: id,
    );
  }

  @override
  void dispose() {
    _readingReplies.dispose();
    _isRefreshing.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SelectionTapRegionSurface(
      isScrolling: () => false,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        appBar: _mobilePortrait ? _mobileBar() : _buildAppBar(),
        body: Padding(
          padding: EdgeInsets.only(left: padding.left, right: padding.right),
          child: isPortrait
              ? refreshIndicator(
                  onRefresh: controller.onRefresh,
                  child: _buildBody(),
                )
              : _buildBody(),
        ),
        bottomNavigationBar: desktopReplies
            ? (controller.showDynActionBar ? _buildBottom() : null)
            : ListenableBuilder(
                listenable: tabController,
                builder: (context, _) {
                  final editingTab = tabController.index == DynType.reply.index;
                  final keyboard = MediaQuery.viewInsetsOf(context).bottom;
                  return Padding(
                    padding: EdgeInsets.only(bottom: keyboard),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (controller.showDynActionBar &&
                            keyboard == 0 &&
                            !editingTab)
                          _buildBottom(),
                        if (editingTab)
                          Flexible(
                            key: const ValueKey('dynamic-mobile-composer'),
                            child: SingleChildScrollView(
                              primary: false,
                              reverse: true,
                              child: desktopReplyComposer(
                                mobile: true,
                                mobileActions: controller.showDynActionBar
                                    ? _buildBottom(compact: true)
                                    : null,
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }

  void _onEdit() {
    final item = controller.dynItem;
    List<RichTextItem>? items;
    final moduleDynamic = item.modules.moduleDynamic;
    final desc = moduleDynamic?.desc;
    final opus = moduleDynamic?.major?.opus;

    Pair<int, String>? topic;
    if (moduleDynamic?.topic case final t?) {
      try {
        topic = Pair(first: t.id!, second: t.name!);
      } catch (_) {
        if (kDebugMode) rethrow;
      }
    }

    final richTextNodes = desc?.richTextNodes ?? opus?.summary?.richTextNodes;
    if (richTextNodes != null && richTextNodes.isNotEmpty) {
      items = <RichTextItem>[];
      final buffer = StringBuffer();
      try {
        for (final e in richTextNodes) {
          if (e.type == 'RICH_TEXT_NODE_TYPE_EMOJI') {
            items.add(
              RichTextItem(
                text: Style.placeHolder,
                rawText: e.origText,
                type: .emoji,
                range: TextRange(
                  start: buffer.length,
                  end: buffer.length + Style.placeHolder.length,
                ),
                emote: Emote(
                  url: e.emoji!.url!,
                  width: 22,
                ),
              ),
            );
            buffer.write(Style.placeHolder);
            continue;
          }
          final range = TextRange(
            start: buffer.length,
            end: buffer.length + e.origText!.length,
          );
          final item = switch (e.type) {
            'RICH_TEXT_NODE_TYPE_AT' => RichTextItem(
              text: e.origText!,
              type: .at,
              range: range,
              id: e.rid,
            ),
            'RICH_TEXT_NODE_TYPE_BV' ||
            'RICH_TEXT_NODE_TYPE_TOPIC' ||
            'RICH_TEXT_NODE_TYPE_LOTTERY' ||
            'RICH_TEXT_NODE_TYPE_VIEW_PICTURE' => RichTextItem(
              text: e.origText!,
              type: .common,
              range: range,
              id: e.rid,
            ),
            'RICH_TEXT_NODE_TYPE_VOTE' => RichTextItem(
              text: e.origText!,
              type: .vote,
              range: range,
              id: e.rid,
            ),
            _ => RichTextItem(
              text: e.origText!,
              range: range,
            ),
          };
          items.add(item);
          buffer.write(e.origText!);
        }

        bool isValid = true;
        int cursor = 0;
        for (final e in items) {
          final range = e.range;
          if (range.start == cursor) {
            cursor = range.end;
          } else {
            isValid = false;
            break;
          }
        }
        assert(isValid);
      } catch (e) {
        if (kDebugMode) rethrow;
      }
    } else {
      final text = desc?.text ?? opus?.summary?.text;
      if (text != null && text.isNotEmpty) {
        items = [
          RichTextItem.fromStart(text),
        ];
      }
    }
    ReplyOptionType? replyOption;
    if (controller.loadingState.value case Error(:final code)) {
      if (code == 12061 || code == 12002) {
        replyOption = .close;
      }
    }
    CreateDynPanel.onCreateDyn(
      context,
      title: opus?.title,
      items: items,
      pics: opus?.pics,
      topic: topic,
      replyOption: replyOption ?? .allow,
      isPrivate: item.modules.moduleAuthor?.badgeText != null,
      editConfig: (
        dynId: item.idStr,
        repostDynId: item.orig?.idStr,
      ),
      onSuccess: () {
        Timer(
          const Duration(milliseconds: 500),
          () async {
            if (!mounted) return;
            final res = await DynamicsHttp.dynamicDetail(id: item.idStr);
            if (res case Success(:final response)) {
              if (mounted) {
                controller.dynItem = response;
                setState(() {});
              }
            }
          },
        );
      },
    );
  }

  void _share() => ShareUtils.shareText(
    '${HttpString.dynamicShareBaseUrl}/${controller.dynItem.idStr}',
  );

  PreferredSizeWidget _mobileBar() {
    final colors = theme.colorScheme;
    return AppBar(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      toolbarHeight: 50,
      leading: const BackButton(),
      flexibleSpace: GlassSurface(
        level: GlassLevel.light,
        radius: 0,
        color: colors.surface,
        child: const SizedBox.expand(),
      ),
      title: ValueListenableBuilder<bool>(
        valueListenable: _readingReplies,
        builder: (context, reading, _) => DynamicSectionTabs(
          readingReplies: reading,
          onBody: () => _scrollToSection(false),
          onReplies: () => _jumpToComment(null),
        ),
      ),
      actions: [
        IconButton(
          tooltip: context.l10n.commonShare,
          icon: const Icon(Icons.ios_share_rounded, size: 22),
          onPressed: _share,
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  void _scrollToSection(bool replies, {bool immediate = false}) {
    final scroll = _nested.currentState?.outerController;
    if (scroll == null || !scroll.hasClients) return;
    final target = replies ? scroll.position.maxScrollExtent : 0.0;
    final duration = VisualEffects.read(context).duration(260);
    if (immediate || duration == Duration.zero) {
      scroll.jumpTo(target);
    } else {
      scroll.animateTo(target, duration: duration, curve: Curves.easeOutCubic);
    }
  }

  PreferredSizeWidget _buildAppBar() => AppBar(
    title: Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Obx(
        () {
          final showTitle = controller.showTitle.value;
          return AnimatedOpacity(
            opacity: showTitle ? 1 : 0,
            duration: const Duration(milliseconds: 300),
            child: IgnorePointer(
              ignoring: !showTitle,
              child: AuthorPanel(
                onSave: DynamicPanel.save,
                item: controller.dynItem,
                isDetail: true,
                onSetPubSetting: controller.onSetPubSetting,
                onEdit: _onEdit,
                onSetReplySubject: controller.onSetReplySubject,
              ),
            ),
          );
        },
      ),
    ),
    actions: isPortrait
        ? null
        : [ratioWidget(maxWidth), const SizedBox(width: 16)],
  );

  Widget _buildTabBar() {
    return SizedBox(
      height: 40,
      child: TabBar(
        padding: .zero,
        // isScrollable: true,
        indicatorSize: .tab,
        tabAlignment: .start,
        controller: tabController,
        labelPadding: const .symmetric(horizontal: 12),
        dividerColor: theme.colorScheme.outline.withValues(alpha: 0.1),
        onTap: (value) {
          if (!tabController.indexIsChanging) {
            final positions = PrimaryScrollController.of(context).positions;
            if (positions.length == 1) {
              final postion = positions.single;
              if (postion.pixels >= postion.maxScrollExtent) {
                postion.jumpTo(postion.pixels);
              }
              switch (value) {
                case 0:
                  _onRefresh(_repostController.onRefresh());
                case 1:
                  _onRefresh(controller.onRefresh());
                case 2:
                  _onRefresh(_likeController.onRefresh());
              }
            } else if (positions.length > 1) {
              positions.elementAt(1).jumpTo(0);
            }
          }
        },
        tabs: DynType.values
            .map(
              (e) => Tab(
                child: Obx(() {
                  final count = switch (e) {
                    .repost => _repostController.count.value,
                    .reply => controller.count.value,
                    .like => _likeController.count.value,
                  };
                  return Text(
                    '${e.localizedLabel(context.l10n)}${count < 0 ? '' : ' ${NumUtils.numFormat(count)}'}',
                  );
                }),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildTabBody([bool isPortrait = true]) {
    Widget reply = CustomScrollView(
      primary: !desktopReplies || isPortrait,
      controller: desktopReplies && !isPortrait
          ? controller.scrollController
          : null,
      key: const PageStorageKey(DynType.reply),
      physics: ReloadScrollPhysics(
        controller: controller,
        parent: isPortrait ? platformAlwaysClampingPhysics : null,
      ),
      slivers: [
        buildReplyHeader(isPortrait),
        Obx(() => replyList(controller.loadingState.value)),
      ],
    );
    if (!isPortrait) {
      reply = refreshIndicator(onRefresh: controller.onRefresh, child: reply);
    }

    final child = TabBarView(
      controller: tabController,
      hitTestBehavior: .translucent,
      physics: const NeverScrollableScrollPhysics(),
      horizontalDragGestureRecognizer:
          CustomHorizontalDragGestureRecognizer.new,
      children: DynType.values
          .map(
            (e) => switch (e) {
              .repost => DynRepostPage(
                isPortrait: isPortrait,
                id: controller.dynItem.idStr,
                controller: _repostController,
              ),
              .reply => withDesktopComposer(reply),
              .like => DynLikePage(
                isPortrait: isPortrait,
                id: controller.dynItem.idStr,
                controller: _likeController,
              ),
            },
          )
          .toList(),
    );
    if (isPortrait) {
      return Stack(
        clipBehavior: .none,
        children: [
          child,
          Positioned(
            left: 0,
            right: 0,
            top: displacement,
            child: RefreshIndicator_(isRefreshing: _isRefreshing),
          ),
        ],
      );
    }
    return child;
  }

  Widget _buildPortrait(double padding) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: padding),
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (_mobilePortrait &&
              notification.depth == 0 &&
              notification.metrics.axis == Axis.vertical) {
            final position = notification.metrics;
            _readingReplies.value = position.extentAfter < 1;
          }
          return false;
        },
        child: NestedScrollView(
          key: _nested,
          scrollBehavior: const NoOverscrollIndicator(),
          headerSliverBuilder: (context, innerBoxIsScrolled) {
            return [
              SliverToBoxWithOffsetAdapter(
                offset: 55,
                onVisibilityChanged: controller.showTitle.call,
                child: DynamicPanel(
                  item: controller.dynItem,
                  isDetail: true,
                  isDetailPortraitW: isPortrait,
                  onSetPubSetting: controller.onSetPubSetting,
                  onEdit: _onEdit,
                  onSetReplySubject: controller.onSetReplySubject,
                ),
              ),
              if (_mobilePortrait) SliverToBoxAdapter(child: _buildTabBar()),
            ];
          },
          body: Column(
            children: [
              if (!_mobilePortrait) _buildTabBar(),
              Expanded(child: _buildTabBody()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHorizontal(double padding) {
    padding = padding / 4;
    final flex = controller.ratio[0].toInt();
    final flex1 = controller.ratio[1].toInt();
    final child = Row(
      children: [
        Expanded(
          flex: flex,
          child: CustomScrollView(
            primary: true,
            slivers: [
              SliverPadding(
                padding: .only(
                  left: padding,
                  bottom: this.padding.bottom + 100,
                ),
                sliver: SliverToBoxWithOffsetAdapter(
                  offset: 55,
                  onVisibilityChanged: controller.showTitle.call,
                  child: DynamicPanel(
                    item: controller.dynItem,
                    isDetail: true,
                    isDetailPortraitW: isPortrait,
                    onSetPubSetting: controller.onSetPubSetting,
                    onEdit: _onEdit,
                    onSetReplySubject: controller.onSetReplySubject,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          flex: flex1,
          child: Padding(
            padding: EdgeInsets.only(right: padding),
            child: Scaffold(
              backgroundColor: Colors.transparent,
              resizeToAvoidBottomInset: false,
              body: Column(
                children: [
                  _buildTabBar(),
                  Expanded(child: _buildTabBody(false)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
    return child;
  }

  Widget _buildBody() {
    double padding = max(maxWidth / 2 - Grid.smallCardWidth, 0);
    Widget child;
    if (isPortrait) {
      child = _buildPortrait(padding);
    } else {
      child = _buildHorizontal(padding);
    }
    return fabAnimWrapper(child: child);
  }

  Widget _buildBottom({bool compact = false}) {
    final primary = theme.colorScheme.primary;
    final outline = theme.colorScheme.outline;
    final btnStyle = TextButton.styleFrom(
      tapTargetSize: .padded,
      padding: const EdgeInsets.symmetric(horizontal: 15),
      foregroundColor: outline,
    );

    Widget textIconButton({
      required IconData icon,
      required String text,
      required DynamicStat? stat,
      required ValueChanged<Color> onPressed,
      IconData? activatedIcon,
    }) {
      final bool status;
      final String count;
      if (stat != null) {
        status = stat.status ?? false;
        count = stat.count != null ? NumUtils.numFormat(stat.count) : text;
      } else {
        status = false;
        count = text;
      }
      final color = status ? primary : outline;
      final child = Icon(
        status ? activatedIcon ?? icon : icon,
        size: 16,
        color: color,
      );
      if (compact) {
        return Semantics(
          label: text,
          button: true,
          selected: status,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => onPressed(color),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                child,
                const SizedBox(height: 2),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      count,
                      maxLines: 1,
                      style: TextStyle(color: color, fontSize: 11, height: 1.2),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }
      return TextButton.icon(
        icon: child,
        style: btnStyle,
        onPressed: () => onPressed(child.color!),
        label: Text(count, style: TextStyle(color: color)),
      );
    }

    final dynItem = controller.dynItem;
    final moduleStat = dynItem.modules.moduleStat;
    final actions = Row(
      children: [
        Expanded(
          child: Builder(
            builder: (btnContext) {
              final forward = moduleStat?.forward;
              return textIconButton(
                icon: FontAwesomeIcons.shareFromSquare,
                text: context.l10n.commonRepost,
                stat: forward,
                onPressed: (_) => showGlassSheet(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  enableDrag: !PlatformUtils.isMobile,
                  isDismissible: !PlatformUtils.isMobile,
                  builder: (context) => RepostPanel(
                    item: dynItem,
                    onSuccess: () {
                      if (forward != null) {
                        int count = forward.count ?? 0;
                        forward.count = count + 1;
                        if (btnContext.mounted) {
                          (btnContext as Element).markNeedsBuild();
                        }
                      }
                    },
                    replyInfo: (
                      oid: controller.oid,
                      replyType: controller.replyType,
                    ),
                    mentionItem: dynItem.modules.moduleAuthor?.mentionItem,
                  ),
                ),
              );
            },
          ),
        ),
        if (!_mobilePortrait)
          Expanded(
            child: textIconButton(
              icon: CustomIcons.share_node,
              text: context.l10n.commonShare,
              stat: null,
              onPressed: (_) => _share(),
            ),
          ),
        Expanded(
          child: textIconButton(
            icon: FontAwesomeIcons.comment,
            text: context.l10n.feedComment,
            stat: moduleStat?.comment,
            onPressed: _jumpToComment,
          ),
        ),
        Expanded(
          child: Builder(
            builder: (context) {
              return textIconButton(
                icon: FontAwesomeIcons.thumbsUp,
                activatedIcon: FontAwesomeIcons.solidThumbsUp,
                text: context.l10n.commonLike,
                stat: moduleStat?.like,
                onPressed: (iconColor) => RequestUtils.onLikeDynamic(
                  dynItem,
                  iconColor == primary,
                  () {
                    if (context.mounted) {
                      (context as Element).markNeedsBuild();
                    }
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
    if (compact) {
      return SizedBox(
        width: _mobilePortrait ? 144 : 192,
        height: 44,
        child: actions,
      );
    }
    return Padding(
      padding: EdgeInsets.only(left: padding.left, right: padding.right),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          border: Border(
            top: BorderSide(color: outline.withValues(alpha: .08)),
          ),
        ),
        padding: EdgeInsets.only(bottom: padding.bottom),
        child: actions,
      ),
    );
  }

  @override
  Widget buildReplyHeader([bool isPortrait = true]) {
    if (desktopReplies) return desktopReplyHeader();
    return SliverPinnedHeader(
      backgroundColor: theme.colorScheme.surface,
      child: Obx(
        () => controller.desktopSubjectReady
            ? DesktopReplyToolbar(controller: controller, mobile: true)
            : const SizedBox.shrink(),
      ),
    );
  }

  void _jumpToComment(Object? _, {bool immediate = false}) {
    if (!mounted) return;
    tabController.animateTo(DynType.reply.index);
    if (!isPortrait) return;
    if (_mobilePortrait) {
      _scrollToSection(true, immediate: immediate);
      return;
    }
    try {
      final position = PrimaryScrollController.of(context).position;
      position.jumpTo(position.maxScrollExtent);
    } catch (_) {}
  }
}

class DynamicSectionTabs extends StatelessWidget {
  const DynamicSectionTabs({
    super.key,
    required this.readingReplies,
    required this.onBody,
    required this.onReplies,
  });

  final bool readingReplies;
  final VoidCallback onBody;
  final VoidCallback onReplies;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final duration = VisualEffects.of(context).duration(180);
    final chinese = Localizations.localeOf(context).languageCode == 'zh';
    Widget tab(String label, bool selected, VoidCallback action) => Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: action,
          child: Center(
            child: AnimatedDefaultTextStyle(
              duration: duration,
              style: TextStyle(
                fontSize: 16,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? colors.onSurface : colors.onSurfaceVariant,
              ),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
            ),
          ),
        ),
      ),
    );
    return SizedBox(
      height: 50,
      width: chinese ? 176 : 224,
      child: Stack(
        children: [
          Row(
            children: [
              tab(chinese ? '正文' : 'Post', !readingReplies, onBody),
              tab(context.l10n.feedComment, readingReplies, onReplies),
            ],
          ),
          PositionedDirectional(
            bottom: 0,
            start: 0,
            end: 0,
            child: AnimatedAlign(
              duration: duration,
              curve: Curves.easeOutCubic,
              alignment: AlignmentDirectional(readingReplies ? 1 : -1, 0),
              child: FractionallySizedBox(
                widthFactor: .5,
                child: Center(
                  child: Container(
                    width: 26,
                    height: 2.5,
                    decoration: BoxDecoration(
                      color: colors.onSurface,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
