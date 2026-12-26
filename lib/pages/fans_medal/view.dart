import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/loading_widget.dart';
import 'package:ex_piliplus/common/widgets/view_sliver_safe_area.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/live/live_fans_medal/item.dart';
import 'package:ex_piliplus/pages/fans_medal/controller.dart';
import 'package:ex_piliplus/pages/fans_medal/medal_setting_mixin.dart';
import 'package:ex_piliplus/pages/member/widget/medal_widget.dart';
import 'package:ex_piliplus/utils/bili_colors.dart';
import 'package:ex_piliplus/utils/extension/get_ext.dart';
import 'package:ex_piliplus/utils/extension/theme_ext.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

const _kMedalAlign = Alignment(-0.7, 0);
const _kBtnBorderRadius = BorderRadius.all(.circular(4));
const _kBtnPadding = EdgeInsets.symmetric(horizontal: 3, vertical: 2);

class FansMedalPage extends StatefulWidget {
  const FansMedalPage({super.key});

  @override
  State<FansMedalPage> createState() => _FansMedalPageState();
}

class _FansMedalPageState extends State<FansMedalPage> with MedalSettingMixin {
  late final FansMedalController _controller;
  @override
  FansMedalController get medalController => _controller;
  late ColorScheme colorScheme;

  @override
  void initState() {
    super.initState();
    _controller = Get.putOrFind(FansMedalController.new);
    if (_controller.loadingState.value is Loading) {
      _controller.queryData();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    colorScheme = .of(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PlatformUtils.isMobile
          ? LibraryAppBar(
              title: Obx(() {
                final count = _controller.count.value;
                return Text(
                  [
                    context.l10n.userMedals,
                    if (count != null) '$count',
                  ].join(' '),
                );
              }),
              actions: [
                IconButton(
                  tooltip: context.l10n.userMedalDisplay,
                  onPressed: showMedalSettingDialog,
                  icon: const Icon(Icons.tune_rounded),
                ),
                const SizedBox(width: 8),
              ],
            )
          : AppBar(
              title: Obx(() {
                final count = _controller.count.value;
                return Text('粉丝勋章${count != null ? '($count)' : ''}');
              }),
              actions: [
                IconButton(
                  tooltip: '展示设置',
                  onPressed: showMedalSettingDialog,
                  icon: const Icon(Icons.settings),
                ),
                const SizedBox(width: 16),
              ],
            ),
      body: refreshIndicator(
        onRefresh: _controller.onRefresh,
        child: CustomScrollView(
          slivers: [
            ViewSliverSafeArea(
              bottom: PlatformUtils.isMobile ? 12 : 100,
              sliver: Obx(() => _buildBody(_controller.loadingState.value)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(LoadingState<List<FansMedalItem>?> state) {
    return switch (state) {
      Loading() => linearLoading,
      Success(:final response)
          when PlatformUtils.isMobile &&
              response != null &&
              response.isNotEmpty =>
        MobileMedalShelf(
          items: response,
          onLoadMore: _controller.onLoadMore,
          onManage: _manage,
          onWear: _toggleWear,
          onOpen: _open,
        ),
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverList.builder(
                itemCount: response.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return _header();
                  }

                  if (index == response.length) {
                    _controller.onLoadMore();
                  }

                  final item = response[index - 1];
                  return _buildItem(index, item);
                },
              )
            : HttpError(onReload: _controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _controller.onReload,
      ),
    };
  }

  bool _updating = false;
  Future<void> _toggleWear(FansMedalItem item) async {
    if (_updating || item.uinfoMedal.id == null) return;
    _updating = true;
    try {
      if (item.medal.wearingStatus == 1) {
        await _controller.onTakeOff(item);
      } else {
        await _controller.onWear(item);
      }
    } finally {
      _updating = false;
    }
  }

  void _open(FansMedalItem item) {
    final id = item.uinfoMedal.ruid;
    if (id != null && id > 0) Get.toNamed('/member?mid=$id');
  }

  Future<void> _manage(FansMedalItem item) async {
    final wearing = item.medal.wearingStatus == 1;
    final l = context.l10n;
    final action = await showGlassSheet<VoidCallback>(
      context: context,
      kind: SheetKind.actions,
      builder: (ctx) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (item.uinfoMedal.id != null)
              ListTile(
                leading: Icon(
                  wearing
                      ? Icons.remove_circle_outline_rounded
                      : Icons.workspace_premium_outlined,
                ),
                title: Text(wearing ? l.userMedalTakeOff : l.userMedalWear),
                onTap: () =>
                    Navigator.pop<VoidCallback>(ctx, () => _toggleWear(item)),
              ),
            if ((item.uinfoMedal.ruid ?? 0) > 0)
              ListTile(
                leading: const Icon(Icons.person_outline_rounded),
                title: Text(l.liveGoToUserProfile),
                onTap: () =>
                    Navigator.pop<VoidCallback>(ctx, () => _open(item)),
              ),
            // The existing deletion API only supports local debug removal.
            if (kDebugMode && !wearing && item.uinfoMedal.id != null)
              ListTile(
                textColor: colorScheme.error,
                iconColor: colorScheme.error,
                leading: const Icon(Icons.delete_outline_rounded),
                title: Text(l.commonDelete),
                onTap: () => Navigator.pop<VoidCallback>(
                  ctx,
                  () => _onDel(item, _badge(item)),
                ),
              ),
          ],
        ),
      ),
    );
    if (mounted &&
        _controller.loadingState.value.dataOrNull?.contains(item) == true) {
      action?.call();
    }
  }

  Widget _buildItem(int index, FansMedalItem item) {
    final medal = item.medal;
    final isWearing = medal.wearingStatus == 1;
    final medalWidget = MedalWidget.fromMedalInfo(
      medal: item.uinfoMedal,
      padding: const .symmetric(horizontal: 6, vertical: 4),
    );
    const strutStyle = StrutStyle(leading: 0, height: 1, fontSize: 12);
    final child = Padding(
      padding: const .symmetric(horizontal: 12),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Align(alignment: _kMedalAlign, child: medalWidget),
          ),
          Expanded(
            flex: 6,
            child: GestureDetector(
              behavior: .translucent,
              onTap: () => Get.toNamed(
                '/member?mid=${item.uinfoMedal.ruid}',
              ),
              child: Padding(
                padding: const .symmetric(vertical: 12),
                child: Text(
                  item.anchorInfo.nickName,
                  maxLines: 1,
                  overflow: .ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              '${medal.intimacy}/${NumUtils.numFormat(medal.nextIntimacy)}',
              style: TextStyle(fontSize: 13, color: colorScheme.outline),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              '${medal.todayFeed}/${NumUtils.numFormat(medal.dayLimit)}',
              style: TextStyle(fontSize: 13, color: colorScheme.outline),
            ),
          ),
          Expanded(
            flex: 5,
            child: isWearing
                ? Align(
                    alignment: .centerLeft,
                    child: GestureDetector(
                      onTap: () => _controller.onTakeOff(item),
                      behavior: .translucent,
                      child: Container(
                        padding: _kBtnPadding,
                        decoration: BoxDecoration(
                          borderRadius: _kBtnBorderRadius,
                          border: .all(
                            color: BiliColors.linkBlue.withValues(alpha: 0.6),
                          ),
                        ),
                        child: const Text(
                          '取消佩戴',
                          style: TextStyle(
                            height: 1,
                            fontSize: 12,
                            color: BiliColors.linkBlue,
                          ),
                          strutStyle: strutStyle,
                        ),
                      ),
                    ),
                  )
                : Row(
                    spacing: 8,
                    mainAxisSize: .min,
                    children: [
                      GestureDetector(
                        onTap: () => _controller.onWear(item),
                        behavior: .translucent,
                        child: Container(
                          padding: _kBtnPadding,
                          decoration: BoxDecoration(
                            borderRadius: _kBtnBorderRadius,
                            border: .all(
                              color: BiliColors.linkPurple.withValues(
                                alpha: 0.6,
                              ),
                            ),
                          ),
                          child: const Text(
                            '佩戴',
                            style: TextStyle(
                              height: 1,
                              fontSize: 12,
                              color: BiliColors.linkPurple,
                            ),
                            strutStyle: strutStyle,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => _onDel(item, medalWidget),
                        behavior: .translucent,
                        child: Container(
                          padding: _kBtnPadding,
                          decoration: BoxDecoration(
                            borderRadius: _kBtnBorderRadius,
                            border: .all(
                              color: BiliColors.linkOrange.withValues(
                                alpha: 0.6,
                              ),
                            ),
                          ),
                          child: const Text(
                            '删除',
                            style: TextStyle(
                              height: 1,
                              fontSize: 12,
                              color: BiliColors.linkOrange,
                            ),
                            strutStyle: strutStyle,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
    if (index.isOdd) {
      return ColoredBox(
        color: colorScheme.isDark
            ? colorScheme.surfaceContainerHigh
            : colorScheme.surfaceContainer,
        child: child,
      );
    }
    return child;
  }

  Widget _header() {
    return DefaultTextStyle(
      style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
      child: const Padding(
        padding: .fromLTRB(12, 0, 12, 10),
        child: Row(
          children: [
            Expanded(
              flex: 5,
              child: Align(alignment: _kMedalAlign, child: Text('勋章')),
            ),
            Expanded(flex: 6, child: Text('主播呢称')),
            Expanded(flex: 3, child: Text('累计')),
            Expanded(flex: 3, child: Text('获得')),
            Expanded(flex: 5, child: Text('操作')),
          ],
        ),
      ),
    );
  }

  void _onDel(FansMedalItem item, MedalWidget medalWidget) {
    bool checked = false;
    showGlassDialog(
      context: context,
      builder: (context) {
        final colorScheme = ColorScheme.of(context);
        final descStyle = TextStyle(
          fontSize: 13,
          color: colorScheme.onSurfaceVariant,
        );
        final color = checked ? colorScheme.primary : colorScheme.outline;
        return AlertDialog(
          scrollable: true,
          title: const Text('删除粉丝勋章须知'),
          content: Column(
            spacing: 10,
            mainAxisSize: .min,
            crossAxisAlignment: .start,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('粉丝勋章:  ', style: descStyle),
                  medalWidget,
                  const SizedBox(width: 12),
                  Text('主播:  ', style: descStyle),
                  Text(
                    item.anchorInfo.nickName,
                    style: const TextStyle(
                      fontWeight: .bold,
                    ),
                  ),
                ],
              ),
              Text(
                '确认删除后，该粉丝勋章将从「我的勋章」中删除，该粉丝勋章的所有升级进度将会清零，同时将失去该粉丝勋章目前相关的所有权益，包括特权礼物、榜单排行等，删除后不可恢复。请勾选须知，阅读10秒，谨慎操作。',
                style: descStyle,
              ),
              GestureDetector(
                behavior: .translucent,
                onTap: () {
                  checked = !checked;
                  (context as Element).markNeedsBuild();
                },
                child: Row(
                  spacing: 4,
                  mainAxisSize: .min,
                  children: [
                    Icon(
                      size: 20,
                      color: color,
                      checked ? Icons.check_box : Icons.check_box_outline_blank,
                    ),
                    Text('已知晓', style: TextStyle(color: color)),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: Get.back,
              child: Text('取消', style: TextStyle(color: colorScheme.outline)),
            ),
            TextButton(
              onPressed: checked
                  ? () => {Get.back(), _showDelSnackbar(item)}
                  : null,
              child: const Text('确认删除'),
            ),
          ],
        );
      },
    );
  }

  void _showDelSnackbar(FansMedalItem item) {
    bool cancelled = false;
    final state = ScaffoldMessenger.of(context);
    final ctr = state.showSnackBar(
      SnackBar(
        persist: false,
        showCloseIcon: true,
        content: const Text('即将删除'),
        backgroundColor: colorScheme.onInverseSurface,
        action: SnackBarAction(
          label: '取消删除',
          textColor: colorScheme.onSecondaryContainer,
          backgroundColor: colorScheme.secondaryContainer,
          onPressed: () {
            cancelled = true;
            state.hideCurrentSnackBar();
          },
        ),
      ),
    );
    ctr.completer.future.whenComplete(() {
      if (cancelled) return;
      _controller.onDel(item);
    });
  }
}

MedalWidget _badge(FansMedalItem item, {bool featured = false}) {
  final data = item.uinfoMedal;
  final size = featured ? 17.0 : 13.0;
  final padding = EdgeInsets.symmetric(
    horizontal: featured ? 14 : 9,
    vertical: featured ? 9 : 6,
  );
  final style = StrutStyle(fontSize: size, height: 1, leading: 0);
  if (data.name != null &&
      data.level != null &&
      RegExp(r'^#[0-9a-fA-F]{8}$').hasMatch(data.v2MedalColorStart ?? '') &&
      RegExp(r'^#[0-9a-fA-F]{6,8}$').hasMatch(data.v2MedalColorText ?? '')) {
    return MedalWidget.fromMedalInfo(
      medal: data,
      fontSize: size,
      strutStyle: style,
      padding: padding,
    );
  }
  return MedalWidget(
    medalName: data.name ?? item.anchorInfo.nickName,
    level: data.level ?? 0,
    backgroundColor: const Color(0xff44536d),
    nameColor: Colors.white,
    padding: padding,
    fontSize: size,
    strutStyle: style,
  );
}

class MobileMedalShelf extends StatelessWidget {
  const MobileMedalShelf({
    super.key,
    required this.items,
    required this.onLoadMore,
    required this.onWear,
    required this.onManage,
    required this.onOpen,
  });
  final List<FansMedalItem> items;
  final VoidCallback onLoadMore;
  final ValueChanged<FansMedalItem> onWear, onManage, onOpen;

  @override
  Widget build(BuildContext context) {
    final selected = items.indexWhere((item) => item.medal.wearingStatus == 1);
    final length = items.length - (selected < 0 ? 0 : 1);
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      sliver: SliverMainAxisGroup(
        slivers: [
          if (selected >= 0)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _tile(context, items[selected], featured: true),
              ),
            ),
          SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              mainAxisExtent: 144 + (textScale - 1).clamp(0, 1.5) * 54,
            ),
            itemCount: length,
            itemBuilder: (context, i) {
              if (i == length - 1) onLoadMore();
              return _tile(
                context,
                items[selected < 0 || i < selected ? i : i + 1],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    FansMedalItem item, {
    bool featured = false,
  }) {
    final colors = ColorScheme.of(context);
    final l = context.l10n;
    final badge = _badge(item, featured: featured);
    final medal = item.medal;
    final accent = badge.backgroundColor.withValues(alpha: 1);
    final intensity = featured ? .25 : .12;
    final corner = BorderRadius.circular(featured ? 26 : 21);
    final canOpen = (item.uinfoMedal.ruid ?? 0) > 0;
    final title = item.anchorInfo.nickName;
    return Material(
      color: colors.surfaceContainer,
      clipBehavior: Clip.antiAlias,
      borderRadius: corner,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: corner,
          border: Border.all(
            width: .7,
            color: accent.withValues(alpha: featured ? .46 : .23),
          ),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              accent.withValues(alpha: intensity),
              accent.withValues(alpha: .02),
            ],
          ),
        ),
        child: InkWell(
          onTap: item.uinfoMedal.id == null ? null : () => onWear(item),
          onLongPress: () => onManage(item),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 10,
              vertical: featured ? 16 : 10,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (featured)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      l.memberMedalWearing,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                if (featured)
                  FittedBox(fit: BoxFit.scaleDown, child: badge)
                else
                  Flexible(
                    child: FittedBox(fit: BoxFit.scaleDown, child: badge),
                  ),
                InkWell(
                  onTap: canOpen ? () => onOpen(item) : null,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: featured ? 16 : 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                if (featured)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: _stats(
                      context,
                      medal.intimacy,
                      medal.nextIntimacy,
                      medal.todayFeed,
                      medal.dayLimit,
                    ),
                  )
                else
                  Flexible(
                    flex: 2,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox(
                        width: 145,
                        child: _stats(
                          context,
                          medal.intimacy,
                          medal.nextIntimacy,
                          medal.todayFeed,
                          medal.dayLimit,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _stats(
    BuildContext context,
    int total,
    int next,
    int today,
    int limit,
  ) {
    final text = context.l10n;
    final theme = Theme.of(context);
    Widget metric(String label, int value, int max) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '$value/${NumUtils.numFormat(max, locale: Localizations.localeOf(context))}',
            style: theme.textTheme.labelMedium,
          ),
        ),
      ],
    );
    return Row(
      spacing: 6,
      children: [
        Expanded(child: metric(text.userMedalTotal, total, next)),
        Expanded(child: metric(text.userMedalToday, today, limit)),
      ],
    );
  }
}
