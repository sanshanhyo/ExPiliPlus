import 'package:yuri/services/lua/lua_video_hooks.dart' show LuaContentBadge;
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/common/widgets/avatars.dart';
import 'package:yuri/common/widgets/desktop_motion_surface.dart';
import 'package:yuri/common/widgets/image/image_save.dart';
import 'package:yuri/http/constants.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/dynamics/result.dart';
import 'package:yuri/pages/dynamics/widgets/action_panel.dart';
import 'package:yuri/pages/dynamics/widgets/author_panel.dart';
import 'package:yuri/pages/dynamics/widgets/dyn_content.dart';
import 'package:yuri/pages/dynamics/widgets/interaction.dart';
import 'package:yuri/pages/save_panel/view.dart';
import 'package:yuri/utils/extension/theme_ext.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

enum _DynamicMenuAction { copyLink, cover, more }

typedef _DynamicCover = ({String? title, String? cover, String? bvid});

class DynamicPanel extends StatelessWidget {
  static void save(DynamicItemModel item) => SavePanel.show(
    item: item,
    content: DynamicPanel(item: item, isDetail: true, isSave: true),
  );

  final DynamicItemModel item;
  final bool isDetail;
  final bool desktopFeed;
  // Only the main feed selects a layout. Other hosts keep their existing style.
  final bool? mobileWaterfall;
  final ValueChanged<Object>? onRemove;
  final bool isSave;
  final void Function(bool isTop, Object dynId)? onSetTop;
  final VoidCallback? onBlock;
  final VoidCallback? onUnfold;
  final bool isDetailPortraitW;
  final Future<LoadingState> Function(bool isPrivate, Object dynId)?
  onSetPubSetting;
  final VoidCallback? onEdit;
  final ValueChanged<int>? onSetReplySubject;

  const DynamicPanel({
    super.key,
    required this.item,
    this.isDetail = false,
    this.desktopFeed = false,
    this.mobileWaterfall,
    this.onRemove,
    this.isSave = false,
    this.onSetTop,
    this.onBlock,
    this.onUnfold,
    this.isDetailPortraitW = true,
    this.onSetPubSetting,
    this.onEdit,
    this.onSetReplySubject,
  });

  @override
  Widget build(BuildContext context) {
    if (item.visible == false) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final mobile = PlatformUtils.isMobile && !isSave && !desktopFeed;
    final timeline = mobile && !isDetail && mobileWaterfall == false;
    final authorWidget = AuthorPanel(
      onSave: save,
      item: item,
      compact: desktopFeed,
      narrow: mobileWaterfall == true,
      timeline: timeline,
      isDetail: isDetail,
      onRemove: onRemove,
      isSave: isSave,
      onSetTop: onSetTop,
      onBlock: onBlock,
      onSetPubSetting: onSetPubSetting,
      onEdit: onEdit,
      onSetReplySubject: onSetReplySubject,
    );

    void showMore() => _imageSaveDialog(context, authorWidget.morePanel);
    final desktopMenu = desktopFeed && !isSave;

    final child = Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap:
            isDetail &&
                !const {
                  'DYNAMIC_TYPE_AV',
                  'DYNAMIC_TYPE_UGC_SEASON',
                  'DYNAMIC_TYPE_PGC_UNION',
                  'DYNAMIC_TYPE_PGC',
                  'DYNAMIC_TYPE_LIVE',
                  'DYNAMIC_TYPE_LIVE_RCMD',
                  'DYNAMIC_TYPE_MEDIALIST',
                  'DYNAMIC_TYPE_COURSES_SEASON',
                }.contains(item.type)
            ? null
            : () => PageUtils.pushDynDetail(item),
        onLongPress: showMore,
        onSecondaryTap: PlatformUtils.isMobile || desktopMenu ? null : showMore,
        onSecondaryTapUp: desktopMenu
            ? (details) => _showDesktopMenu(
                context,
                details.globalPosition,
                authorWidget.morePanel,
              )
            : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: mobile
                  ? (mobileWaterfall == true
                        ? const EdgeInsets.fromLTRB(10, 8, 6, 6)
                        : timeline
                        ? const EdgeInsets.fromLTRB(12, 10, 8, 5)
                        : const EdgeInsets.fromLTRB(12, 14, 8, 8))
                  : const EdgeInsets.fromLTRB(12, 12, 12, 6),
              child: authorWidget,
            ),
            if (!isSave && !isDetail) LuaContentBadge(item: item),
            if (item.modules.moduleDispute case final moduleDispute?)
              _buildDispute(theme, moduleDispute),
            ...dynContent(
              context,
              theme: theme,
              isSave: isSave,
              isDetail: isDetail,
              item: item,
              floor: 1,
              timeline: timeline,
              desktopFeed: desktopFeed,
            ),
            const SizedBox(height: 2),
            if (!isDetail) ...[
              if (item.modules.moduleInteraction case ModuleInteraction(
                :final items,
              ))
                if (items != null && items.isNotEmpty)
                  dynInteraction(
                    theme: theme,
                    items: items,
                  ),
              ActionPanel(item: item, timeline: timeline),
              if (item.modules.moduleFold case final moduleFold?) ...[
                Divider(
                  height: 1,
                  color: theme.dividerColor.withValues(alpha: 0.1),
                ),
                _buildFoldItem(context, theme, moduleFold),
              ],
            ] else if (!isSave)
              const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (isSave || (isDetail && !isDetailPortraitW)) {
      return child;
    }
    if (mobile) {
      if (mobileWaterfall == true) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(2, 2, 2, 6),
          child: Material(
            color: theme.colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: theme.colorScheme.outlineVariant.withValues(alpha: .32),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: child,
          ),
        );
      }
      return DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: theme.colorScheme.outlineVariant.withValues(alpha: .5),
              width: .5,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 3),
          child: child,
        ),
      );
    }
    if (desktopFeed) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLow.withValues(
              alpha: 0.45,
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.24),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: child,
          ),
        ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            width: 8,
            color: theme.dividerColor.withValues(alpha: 0.05),
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: child,
      ),
    );
  }

  Future<void> _showDesktopMenu(
    BuildContext context,
    Offset position,
    ValueChanged<BuildContext> showMore,
  ) async {
    final cover = _getCover();
    final action = await showGlassMenu<_DynamicMenuAction>(
      context: context,
      popUpAnimationStyle: desktopPopupAnimationStyle(context),
      position: PageUtils.menuPosition(position),
      items: [
        PopupMenuItem(
          value: _DynamicMenuAction.copyLink,
          child: Text(context.l10n.commonCopyLink),
        ),
        if (cover?.cover?.isNotEmpty == true)
          PopupMenuItem(
            value: _DynamicMenuAction.cover,
            child: Text(context.l10n.videoSaveCover),
          ),
        PopupMenuItem(
          value: _DynamicMenuAction.more,
          child: Text(context.l10n.feedMoreActions),
        ),
      ],
    );
    if (!context.mounted) return;
    switch (action) {
      case .copyLink:
        await Utils.copyText('${HttpString.dynamicShareBaseUrl}/${item.idStr}');
      case .cover:
        imageSaveDialog(
          title: cover?.title,
          cover: cover?.cover,
          bvid: cover?.bvid,
        );
      case .more:
        showMore(context);
      case null:
        break;
    }
  }

  void _imageSaveDialog(
    BuildContext context,
    Function(BuildContext) morePanel,
  ) {
    final cover = _getCover();
    if (cover == null) {
      morePanel(context);
    } else {
      imageSaveDialog(title: cover.title, cover: cover.cover, bvid: cover.bvid);
    }
  }

  _DynamicCover? _getCover() {
    String? title;
    String? cover;
    String? bvid;
    late final major = item.modules.moduleDynamic?.major;
    switch (item.type) {
      case 'DYNAMIC_TYPE_AV':
        if (major?.archive case final archive?) {
          title = archive.title;
          cover = archive.cover;
          bvid = archive.bvid;
        }
        break;
      case 'DYNAMIC_TYPE_UGC_SEASON':
        if (major?.ugcSeason case final ugcSeason?) {
          title = ugcSeason.title;
          cover = ugcSeason.cover;
          bvid = ugcSeason.bvid;
        }
        break;
      case 'DYNAMIC_TYPE_PGC' || 'DYNAMIC_TYPE_PGC_UNION':
        if (major?.pgc case final pgc?) {
          title = pgc.title;
          cover = pgc.cover;
        }
        break;
      case 'DYNAMIC_TYPE_LIVE_RCMD':
        if (major?.liveRcmd case final liveRcmd?) {
          title = liveRcmd.title;
          cover = liveRcmd.cover;
        }
        break;
      case 'DYNAMIC_TYPE_LIVE':
        if (major?.live case final live?) {
          title = live.title;
          cover = live.cover;
        }
        break;
      case 'DYNAMIC_TYPE_COURSES_SEASON':
        if (major?.courses case final courses?) {
          title = courses.title;
          cover = courses.cover;
        }
        break;
      case 'DYNAMIC_TYPE_SUBSCRIPTION_NEW':
        if (major?.subscriptionNew?.liveRcmd?.content?.livePlayInfo
            case final livePlayInfo?) {
          title = livePlayInfo.title;
          cover = livePlayInfo.cover;
        }
        break;
      default:
        return null;
    }
    return (title: title, cover: cover, bvid: bvid);
  }

  Widget _buildFoldItem(
    BuildContext context,
    ThemeData theme,
    ModuleFold moduleFold,
  ) {
    Widget child = Text.rich(
      textAlign: TextAlign.center,
      style: TextStyle(
        height: 1,
        fontSize: 13,
        color: theme.colorScheme.outline,
      ),
      strutStyle: const StrutStyle(
        height: 1,
        leading: 0,
        fontSize: 13,
      ),
      TextSpan(
        children: [
          TextSpan(text: moduleFold.statement ?? context.l10n.feedExpand),
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Icon(
              size: 19,
              Icons.keyboard_arrow_down,
              color: theme.colorScheme.outline,
            ),
          ),
        ],
      ),
    );
    final users = moduleFold.users;
    if (users != null && users.isNotEmpty) {
      child = Row(
        spacing: 5,
        mainAxisAlignment: .center,
        children: [
          avatars(colorScheme: theme.colorScheme, users: users),
          child,
        ],
      );
    }
    return InkWell(
      onTap: onUnfold,
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: child,
      ),
    );
  }

  Widget _buildDispute(ThemeData theme, ModuleDispute moduleDispute) {
    final child = Container(
      width: .infinity,
      margin: const .fromLTRB(12, 2, 12, 6),
      padding: const .symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(
          alpha: theme.isLight ? 0.5 : 0.7,
        ),
        borderRadius: const BorderRadius.all(Radius.circular(6)),
      ),
      child: Text.rich(
        style: TextStyle(
          height: 1,
          fontSize: 13,
          color: theme.colorScheme.onSecondaryContainer,
        ),
        strutStyle: const StrutStyle(
          leading: 0,
          height: 1,
          fontSize: 13,
        ),
        TextSpan(
          children: [
            WidgetSpan(
              alignment: .middle,
              child: Padding(
                padding: const .only(right: 4),
                child: Icon(
                  size: 15,
                  Icons.warning_rounded,
                  color: theme.colorScheme.onSecondaryContainer,
                ),
              ),
            ),
            TextSpan(text: moduleDispute.title),
          ],
        ),
      ),
    );
    if (moduleDispute.jumpUrl?.isNotEmpty == true) {
      return GestureDetector(
        onTap: () => PageUtils.handleWebview(moduleDispute.jumpUrl!),
        child: child,
      );
    }
    return child;
  }
}
