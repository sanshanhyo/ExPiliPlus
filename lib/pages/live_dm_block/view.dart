import 'package:ex_piliplus/pages/danmaku_block/mobile_rules.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/pages/live_room/controller.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/common/widgets/keep_alive_wrapper.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/loading_widget.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart' show tabBarView;
import 'package:ex_piliplus/models_new/live/live_info_by_user/shield_user_list.dart';
import 'package:ex_piliplus/common/widgets/scroll_behavior.dart'
    show NoOverscrollIndicator;
import 'package:ex_piliplus/common/widgets/scroll_physics.dart';
import 'package:ex_piliplus/common/widgets/sliver/sliver_pinned_header.dart';
import 'package:ex_piliplus/models/common/live/live_dm_silent_type.dart';
import 'package:ex_piliplus/pages/live_dm_block/controller.dart';
import 'package:ex_piliplus/pages/search/widgets/search_text.dart';
import 'package:ex_piliplus/utils/extension/size_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:collection/collection.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:get/get.dart';

class LiveDmBlockPage extends StatefulWidget {
  const LiveDmBlockPage({super.key, this.room});

  final LiveRoomController? room;

  static void open(BuildContext context, LiveRoomController room) {
    if (PlatformUtils.isDesktop) {
      showDesktopSidePanel(
        context,
        routeName: '/liveDmBlockPanel',
        builder: (_) => LiveDmBlockPage(room: room),
      );
      return;
    }
    Get.toNamed(
      '/liveDmBlockPage',
      parameters: {'roomId': room.roomId.toString()},
      arguments: room,
    );
  }

  @override
  State<LiveDmBlockPage> createState() => _LiveDmBlockPageState();
}

class _LiveDmBlockPageState extends State<LiveDmBlockPage> {
  late final _controller = Get.put(
    LiveDmBlockController(widget.room),
    tag: Utils.generateRandomString(8),
  );
  late bool isPortrait;
  late EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final panel = DesktopSidePanelScope.maybeOf(context);
    isPortrait = panel != null || MediaQuery.sizeOf(context).isPortrait;
    padding = MediaQuery.viewPaddingOf(context);
    final theme = Theme.of(context);
    if (PlatformUtils.isMobile) {
      final l = context.l10n;
      return Obx(
        () => MobileRules(
          tabs: _controller.tabController,
          add: _addShieldKeyword,
          settings: () => showGlassSheet<void>(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            builder: (ctx) => SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.liveDanmakuGlobalBlock,
                      style: theme.textTheme.titleLarge,
                    ),
                    ..._buildHeader(theme),
                  ],
                ),
              ),
            ),
          ),
          groups: [
            MobileRuleGroup(l.danmakuBlockKeyword, Icons.text_fields_rounded, [
              for (final word in _controller.keywordList.toList())
                MobileBlockRule(
                  word,
                  word,
                  () => _controller.removeItem(word),
                  edit: () => _editKeyword(word),
                ),
            ]),
            MobileRuleGroup(l.danmakuBlockUser, Icons.person_outline_rounded, [
              for (final user in _controller.shieldUserList.toList())
                MobileBlockRule(
                  user.uid,
                  user.uname,
                  () => _controller.removeItem(user),
                  extra: 'UID ${user.uid}',
                ),
            ]),
          ],
        ),
      );
    }
    Widget tabBar = TabBar(
      controller: _controller.tabController,
      tabs: [
        Tab(text: context.l10n.danmakuBlockKeyword),
        Tab(text: context.l10n.danmakuBlockUser),
      ],
    );

    Widget view = tabBarView(
      controller: _controller.tabController,
      children: [
        KeepAliveWrapper(
          child: Obx(() => _buildKeyword(_controller.keywordList)),
        ),
        KeepAliveWrapper(
          child: Obx(() => _buildKeyword(_controller.shieldUserList)),
        ),
      ],
    );

    Widget title = Padding(
      padding: EdgeInsets.only(
        top: isPortrait ? 18 : 0,
        left: isPortrait ? 0 : 12,
        bottom: 12,
      ),
      child: Text(
        context.l10n.liveDanmakuKeywordBlock,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
      ),
    );

    Widget left = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.liveDanmakuGlobalBlock,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          ..._buildHeader(theme),
          if (isPortrait) title,
        ],
      ),
    );

    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        automaticallyImplyLeading: panel == null,
        title: DesktopPanelTitle(
          '/liveDmBlockPage',
          arguments: () => widget.room,
          child: Text(context.l10n.danmakuBlockTitle),
        ),
        actions: [if (panel != null) panel.leading(context)],
      ),
      body: Padding(
        padding: EdgeInsets.only(left: padding.left, right: padding.right),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            isPortrait
                ? ExtendedNestedScrollView(
                    onlyOneScrollInBody: true,
                    scrollBehavior: const NoOverscrollIndicator(),
                    headerSliverBuilder: (context, innerBoxIsScrolled) {
                      return [
                        SliverToBoxAdapter(child: left),
                        SliverOverlapAbsorber(
                          handle:
                              ExtendedNestedScrollView.sliverOverlapAbsorberHandleFor(
                                context,
                              ),
                          sliver: SliverPinnedHeader(child: tabBar),
                        ),
                      ];
                    },
                    body: LayoutBuilder(
                      builder: (context, _) {
                        return Padding(
                          padding: EdgeInsets.only(
                            top:
                                ExtendedNestedScrollView.sliverOverlapAbsorberHandleFor(
                                  context,
                                ).layoutExtent ??
                                0,
                          ),
                          child: view,
                        );
                      },
                    ),
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: left),
                      VerticalDivider(
                        width: 1,
                        color: theme.colorScheme.outline.withValues(alpha: 0.1),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            title,
                            tabBar,
                            Expanded(child: view),
                          ],
                        ),
                      ),
                    ],
                  ),
            Positioned(
              right: kFloatingActionButtonMargin,
              bottom: kFloatingActionButtonMargin + padding.bottom,
              child: FloatingActionButton(
                tooltip: context.l10n.commonAdd,
                onPressed: _addShieldKeyword,
                child: const Icon(Icons.add),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKeyword(List list) {
    if (list.isEmpty) {
      return scrollableError;
    }
    return SingleChildScrollView(
      padding: EdgeInsets.only(
        top: 12,
        left: 12,
        right: 12,
        bottom: padding.bottom + 100,
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: list.mapIndexed(
          (i, e) {
            return SearchText(
              text: e is ShieldUserList ? e.uname : e as String,
              onTap: (value) => showConfirmDialog(
                actionType: ConfirmAction.delete,
                context: context,
                title: Text(context.l10n.danmakuDeleteRuleConfirm),
                onConfirm: () => _controller.onRemove(i, e),
              ),
            );
          },
        ).toList(),
      ),
    );
  }

  List<Widget> _buildHeader(ThemeData theme) {
    return [
      const SizedBox(height: 6),
      Obx(
        () {
          final isEnable = _controller.isEnable.value;
          return Row(
            spacing: 10,
            children: [
              Text(
                isEnable
                    ? context.l10n.liveDanmakuBlockEnabled
                    : context.l10n.liveDanmakuBlockDisabled,
              ),
              Transform.scale(
                scale: .8,
                child: Switch(
                  value: isEnable,
                  onChanged: _controller.setEnable,
                ),
              ),
            ],
          );
        },
      ),
      const SizedBox(height: 6),
      Obx(
        () {
          final level = _controller.level.value;
          return Row(
            children: [
              Text(context.l10n.liveDanmakuUserLevel),
              Expanded(
                child: Slider(
                  min: 0,
                  max: 60,
                  // ignore: deprecated_member_use
                  year2023: true,
                  inactiveColor: theme.colorScheme.onInverseSurface,
                  padding: const EdgeInsets.only(left: 20, right: 25),
                  value: level.toDouble(),
                  onChangeStart: (value) => _controller.oldLevel = level,
                  onChanged: (value) =>
                      _controller.level.value = value.round().clamp(0, 60),
                  onChangeEnd: (value) {
                    if (_controller.oldLevel != level) {
                      _controller.setSilent(
                        LiveDmSilentType.level,
                        level,
                        onError: () =>
                            _controller.level.value = _controller.oldLevel ?? 0,
                      );
                    }
                  },
                ),
              ),
              Text(context.l10n.liveDanmakuBelowLevel(level)),
            ],
          );
        },
      ),
      const SizedBox(height: 20),
      Wrap(
        spacing: 16,
        runSpacing: 12,
        children: [
          Obx(() {
            final isEnable = _controller.rank.value == 1;
            return _headerBtn(
              theme,
              isEnable,
              Icons.live_tv,
              context.l10n.liveDanmakuUnofficialUser,
              () => _controller.setSilent(
                LiveDmSilentType.rank,
                isEnable ? 0 : 1,
              ),
            );
          }),
          Obx(() {
            final isEnable = _controller.verify.value == 1;
            return _headerBtn(
              theme,
              isEnable,
              Icons.smartphone,
              context.l10n.liveDanmakuUnverifiedPhone,
              () => _controller.setSilent(
                LiveDmSilentType.verify,
                isEnable ? 0 : 1,
              ),
            );
          }),
        ],
      ),
    ];
  }

  Widget _headerBtn(
    ThemeData theme,
    bool isEnable,
    IconData icon,
    String name,
    VoidCallback onTap,
  ) {
    final color = isEnable
        ? theme.colorScheme.primary
        : theme.colorScheme.outline;

    Widget top = Container(
      width: 42,
      height: 42,
      alignment: Alignment.center,
      decoration: isEnable
          ? BoxDecoration(
              border: Border.all(color: color),
              borderRadius: const BorderRadius.all(Radius.circular(4)),
            )
          : null,
      child: Icon(icon, color: color),
    );

    if (isEnable) {
      top = Stack(
        clipBehavior: Clip.none,
        children: [
          top,
          Positioned(
            right: -6,
            top: -6,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: theme.colorScheme.error,
                shape: BoxShape.circle,
              ),
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Icon(
                  size: 14,
                  Icons.horizontal_rule,
                  color: theme.colorScheme.onError,
                ),
              ),
            ),
          ),
        ],
      );
    }

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        spacing: 5,
        children: [
          top,
          Text(
            name,
            style: TextStyle(color: color),
          ),
        ],
      ),
    );
  }

  Future<void> _editKeyword(String old) async {
    var value = old;
    final l = context.l10n;
    final yes = await showConfirmDialog(
      context: context,
      title: Text(
        l.danmakuRuleDialogTitle(l.commonEdit, l.danmakuBlockKeyword),
      ),
      content: TextFormField(
        initialValue: old,
        autofocus: true,
        onChanged: (v) => value = v.trim(),
      ),
    );
    if (yes && mounted && value.isNotEmpty && value != old) {
      await _controller.replaceKeyword(old, value);
    }
  }

  void _addShieldKeyword() {
    bool isKeyword = _controller.tabController.index == 0;
    String value = '';
    showConfirmDialog(
      context: context,
      title: Text(
        isKeyword
            ? context.l10n.liveDanmakuKeywordBlock
            : context.l10n.danmakuRuleDialogTitle(
                context.l10n.commonBlock,
                context.l10n.danmakuBlockUser,
              ),
      ),
      content: TextFormField(
        autofocus: true,
        initialValue: value,
        onChanged: (val) => value = val,
        decoration: isKeyword ? null : const InputDecoration(hintText: 'UID'),
        keyboardType: isKeyword ? null : TextInputType.number,
        inputFormatters: isKeyword
            ? null
            : [FilteringTextInputFormatter.digitsOnly],
      ),
      onConfirm: () {
        if (value.isNotEmpty) {
          _controller.addShieldKeyword(isKeyword, value);
        }
      },
    );
  }
}
