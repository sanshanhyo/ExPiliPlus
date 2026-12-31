import 'package:yuri/services/lua/lua_video_hooks.dart' show LuaContentOverlay;
import 'package:yuri/common/widgets/video_card/studio_video_template.dart';
import 'package:yuri/common/widgets/media_library.dart';
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:yuri/http/search.dart';
import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/select_mask.dart';
import 'package:yuri/http/user.dart';
import 'package:yuri/models_new/history/list.dart';
import 'package:yuri/models_new/video/video_detail/dimension.dart';
import 'package:yuri/pages/article/view.dart';
import 'package:yuri/pages/common/multi_select/base.dart';
import 'package:yuri/pages/history/open_item.dart';
import 'package:yuri/utils/date_utils.dart';
import 'package:yuri/utils/id_utils.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/extension/localized_server_text.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

class HistoryItem extends StatelessWidget {
  final HistoryItemModel item;
  final MultiSelectBase ctr;
  final bool compact;
  final LibraryLayout? libraryLayout;
  final void Function(int kid, String business) onDelete;

  const HistoryItem({
    super.key,
    required this.item,
    required this.ctr,
    required this.onDelete,
    this.compact = false,
    this.libraryLayout,
  });

  @override
  Widget build(BuildContext context) {
    final template = StudioVideoTemplate.of(context);
    final theme = Theme.of(context);
    final business = item.history.business;
    final enableMultiSelect = ctr.enableMultiSelect.value;

    final onLongPress = enableMultiSelect
        ? null
        : () => ctr
            ..enableMultiSelect.value = true
            ..onSelect(item);

    if (libraryLayout case final layout?) {
      final watched = item.viewAt;
      final episode = item.showTitle;
      final date = watched == null || watched <= 0
          ? null
          : DateTime.fromMillisecondsSinceEpoch(watched * 1000);
      final clock = date == null
          ? null
          : MaterialLocalizations.of(context).formatTimeOfDay(
              TimeOfDay.fromDateTime(date),
              alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(
                context,
              ),
            );
      final now = DateTime.now();
      final time =
          date != null &&
              clock != null &&
              date.isBefore(DateTime(now.year, now.month, now.day - 1))
          ? '${DateFormatUtils.shortFormat.format(date)} $clock'
          : clock;
      final metadata = [
        if (item.authorName?.isNotEmpty == true) item.authorName!,
        if (episode != null && episode.isNotEmpty)
          context.l10n.localizedEpisodeTitle(episode),
      ].join(' ');
      return LibraryItem(
        video: business == 'archive' || business == 'pgc'
            ? LibraryVideoFields(
                author: item.authorName,
                date: time,
                extra: episode != null && episode.isNotEmpty
                    ? Text(context.l10n.localizedEpisodeTitle(episode))
                    : null,
              )
            : null,
        layout: layout,
        cover: _cover(theme),
        title: Text(item.title ?? ''),
        subtitle: Text(
          [
            ?time,
            if (metadata.isNotEmpty) metadata,
          ].join(' '),
        ),
        trailing: enableMultiSelect
            ? Checkbox(
                value: item.checked,
                onChanged: (_) => ctr.onSelect(item),
              )
            : _actions(context, theme, business),
        onTap: enableMultiSelect
            ? () => ctr.onSelect(item)
            : () => HistoryItemNavigation.open(context, item),
        onLongPress: onLongPress,
      );
    }

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: enableMultiSelect
            ? () => ctr.onSelect(item)
            : () => HistoryItemNavigation.open(context, item),
        onLongPress: onLongPress,
        onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
        child: compact
            ? Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(
                  children: [
                    ...template.pair(
                      SizedBox(
                        width: 88,
                        height: 49.5,
                        child: _cover(theme),
                      ),
                      content(context, theme),
                      gap: const SizedBox(width: 10),
                    ),
                    SizedBox(
                      width: 38,
                      height: 38,
                      child: _actions(context, theme, business),
                    ),
                  ],
                ),
              )
            : Stack(
                clipBehavior: Clip.none,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Style.safeSpace,
                      vertical: 5,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ...template.pair(
                          AspectRatio(
                            aspectRatio: Style.aspectRatio,
                            child: _cover(theme),
                          ),
                          content(context, theme),
                          gap: const SizedBox(width: 10),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    right: 12,
                    bottom: 0,
                    width: 29,
                    height: 29,
                    child: _actions(context, theme, business),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _cover(ThemeData theme) => LayoutBuilder(
    builder: (context, constraints) => Stack(
      clipBehavior: Clip.none,
      children: [
        NetworkImgLayer(
          src: item.cover?.isNotEmpty == true
              ? item.cover
              : item.covers?.firstOrNull ?? '',
          width: constraints.maxWidth,
          height: constraints.maxHeight,
        ),
        item.label,
        LuaContentOverlay(item: item, trailing: 32),
        if (item.hasDuration) ...item.progressIndicator(theme.colorScheme),
        Positioned.fill(child: selectMask(theme.colorScheme, item.checked)),
      ],
    ),
  );

  Widget _actions(BuildContext context, ThemeData theme, String? business) =>
      glassPopupButton(
        padding: EdgeInsets.zero,
        tooltip: context.l10n.commonActionsMenu,
        icon: Icon(
          Icons.more_vert_outlined,
          color: theme.colorScheme.outline,
          size: 18,
        ),
        position: PopupMenuPosition.under,
        itemBuilder: (_) => [
          if (item.authorMid != null && item.authorName?.isNotEmpty == true)
            PopupMenuItem(
              onTap: () => Get.toNamed('/member?mid=${item.authorMid}'),
              height: 38,
              child: Row(
                children: [
                  const Icon(MdiIcons.accountCircleOutline, size: 16),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      context.l10n.videoVisitUploader(item.authorName!),
                      style: const TextStyle(fontSize: 13),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          if (business != 'pgc' &&
              item.badge != '番剧' &&
              item.tagName?.contains('动画') != true &&
              business != 'live' &&
              business?.contains('article') != true)
            PopupMenuItem(
              onTap: () => UserHttp.toViewLater(bvid: item.history.bvid),
              height: 38,
              child: Row(
                children: [
                  const Icon(Icons.watch_later_outlined, size: 16),
                  const SizedBox(width: 6),
                  Text(
                    context.l10n.mineWatchLater,
                    style: const TextStyle(fontSize: 13),
                  ),
                ],
              ),
            ),
          PopupMenuItem(
            onTap: () => onDelete(item.kid!, business!),
            height: 38,
            child: Row(
              children: [
                const Icon(Icons.close_outlined, size: 16),
                const SizedBox(width: 6),
                Text(
                  context.l10n.historyDeleteRecord,
                  style: const TextStyle(fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      );

  Widget content(BuildContext context, ThemeData theme) {
    final template = StudioVideoTemplate.of(context);
    if (template.reordered) {
      return Expanded(
        child: template.metadata(
          context,
          title: Text(item.title ?? ''),
          author: item.authorName,
          date: item.viewAt == null
              ? null
              : DateFormatUtils.chatFormat(item.viewAt!, isHistory: true),
          extra:
              item.history.business == 'pgc' &&
                  item.showTitle?.isNotEmpty == true
              ? Text(context.l10n.localizedEpisodeTitle(item.showTitle!))
              : null,
          right: compact ? 0 : 24,
        ),
      );
    }
    return Expanded(
      child: Column(
        spacing: 2,
        mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.title!,
            style: TextStyle(
              fontSize:
                  template.titleSize ?? theme.textTheme.bodyMedium!.fontSize,
              height: 1.42,
              letterSpacing: 0.3,
            ),
            maxLines: item.videos! > 1 ? 1 : 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (item.history.business == 'pgc' &&
              item.showTitle?.isNotEmpty == true)
            Text(
              context.l10n.localizedEpisodeTitle(item.showTitle!),
              style: TextStyle(
                fontSize: 13,
                color: theme.colorScheme.outline,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          if (!compact) const Spacer(),
          if (item.authorName?.isNotEmpty == true)
            Text(
              item.authorName!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: theme.textTheme.labelMedium!.fontSize,
                color: theme.colorScheme.outline,
              ),
            ),
          Text(
            DateFormatUtils.chatFormat(item.viewAt!, isHistory: true),
            style: TextStyle(
              fontSize: theme.textTheme.labelMedium!.fontSize,
              color: theme.colorScheme.outline,
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> onPushHistory(HistoryItemModel item) async {
  final business = item.history.business;
  if (business?.contains('article') == true) {
    ArticlePage.toArticlePage(
      id: (business == 'article-list' ? item.history.cid : item.history.oid)
          .toString(),
      type: .read,
    );
  } else if (business == 'live') {
    if (item.liveStatus == 1) {
      PageUtils.toLiveRoom(item.history.oid);
    } else {
      SmartDialog.showToast(Get.context!.l10n.liveNotStarted);
    }
  } else if (business == 'pgc') {
    PageUtils.viewPgc(
      epId: item.history.epid,
      progress: item.playbackProgress,
    );
  } else if (business == 'cheese') {
    if (item.uri?.isNotEmpty == true) {
      PageUtils.viewPgcFromUri(
        item.uri!,
        isPgc: false,
        aid: item.history.oid,
        progress: item.playbackProgress,
      );
    }
  } else {
    final aid = item.history.oid!;
    final bvid = item.history.bvid ?? IdUtils.av2bv(aid);
    int? cid = item.history.cid;
    Dimension? dimension;
    if (cid == null) {
      if (await SearchHttp.ab2cWithDimension(
            aid: aid,
            bvid: bvid,
            part: item.history.page,
          )
          case final res?) {
        cid = res.cid;
        dimension = res.dimension;
      }
    }
    if (cid != null) {
      // TODO: dimension
      PageUtils.toVideoPage(
        aid: aid,
        bvid: bvid,
        cid: cid,
        cover: item.cover,
        title: item.title,
        dimension: dimension,
        progress: item.playbackProgress,
      );
    }
  }
}
