import 'package:yuri/services/lua/lua_video_hooks.dart' show LuaContentOverlay;
import 'package:yuri/common/widgets/video_card/studio_video_template.dart';
import 'package:yuri/common/widgets/media_library.dart';
import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/button/icon_button.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/select_mask.dart';
import 'package:yuri/common/widgets/stat/stat.dart';
import 'package:yuri/http/search.dart';
import 'package:yuri/models/common/stat_type.dart';
import 'package:yuri/models_new/later/list.dart';
import 'package:yuri/pages/later/controller.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

// 视频卡片 - 水平布局
class VideoCardHLater extends StatelessWidget {
  const VideoCardHLater({
    super.key,
    required this.ctr,
    required this.index,
    required this.videoItem,
    required this.onViewLater,
    this.libraryLayout,
  });
  final int index;
  final LibraryLayout? libraryLayout;
  final BaseLaterController ctr;
  final LaterItemModel videoItem;
  final ValueChanged<int> onViewLater;

  @override
  Widget build(BuildContext context) {
    final template = StudioVideoTemplate.of(context);
    final theme = Theme.of(context);
    final enableMultiSelect = ctr.enableMultiSelect.value;

    final onLongPress = enableMultiSelect
        ? null
        : () => ctr
            ..enableMultiSelect.value = true
            ..onSelect(videoItem);

    if (libraryLayout case final layout?) {
      final pgc = videoItem.isPgc == true && videoItem.bangumi != null;
      return LibraryItem(
        video: LibraryVideoFields(
          author: pgc ? null : videoItem.owner?.name,
          extra: pgc && videoItem.subtitle != null
              ? Text(videoItem.subtitle!)
              : null,
        ),
        layout: layout,
        cover: _cover(theme),
        title: Text(
          (pgc ? videoItem.bangumi?.season?.title : null) ??
              videoItem.title ??
              '',
        ),
        subtitle: Text(
          (pgc ? videoItem.subtitle : videoItem.owner?.name) ?? '',
        ),
        detail: videoItem.stat == null
            ? null
            : Align(
                alignment: AlignmentDirectional.centerStart,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 10,
                    children: [
                      StatWidget(
                        type: StatType.play,
                        value: videoItem.stat?.view,
                      ),
                      StatWidget(
                        type: StatType.danmaku,
                        value: videoItem.stat?.danmaku,
                      ),
                    ],
                  ),
                ),
              ),
        trailing: enableMultiSelect
            ? Checkbox(
                value: videoItem.checked,
                onChanged: (_) => ctr.onSelect(videoItem),
              )
            : IconButton(
                tooltip: context.l10n.commonRemove,
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: videoItem.aid == null
                    ? null
                    : () => ctr.toViewDel(context, index, videoItem.aid!),
              ),
        onLongPress: onLongPress,
        onTap: enableMultiSelect
            ? () => ctr.onSelect(videoItem)
            : () => onPushLater(videoItem, onViewLater: onViewLater),
      );
    }

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onLongPress: onLongPress,
        onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
        onTap: enableMultiSelect
            ? () => ctr.onSelect(videoItem)
            : () => onPushLater(videoItem, onViewLater: onViewLater),
        child: Padding(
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
      ),
    );
  }

  Widget _cover(ThemeData theme) => LayoutBuilder(
    builder: (context, boxConstraints) {
      final double maxWidth = boxConstraints.maxWidth;
      final double maxHeight = boxConstraints.maxHeight;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          NetworkImgLayer(
            src: videoItem.pic,
            width: maxWidth,
            height: maxHeight,
            cacheWidth: videoItem.dimension?.cacheWidth,
          ),
          videoItem.label,
          LuaContentOverlay(item: videoItem, trailing: 32),
          if ((videoItem.duration ?? 0) > 0)
            ...videoItem.progressIndicator(theme.colorScheme),
          Positioned.fill(
            child: selectMask(
              theme.colorScheme,
              videoItem.checked,
            ),
          ),
        ],
      );
    },
  );

  Widget content(BuildContext context, ThemeData theme) {
    final template = StudioVideoTemplate.of(context);
    final isPgc = videoItem.isPgc == true && videoItem.bangumi != null;
    Widget stat = StatWidget(
      type: StatType.play,
      value: videoItem.stat?.view,
    );
    return Expanded(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (template.reordered)
            template.metadata(
              context,
              title: Text(
                (isPgc ? videoItem.bangumi?.season?.title : null) ??
                    videoItem.title ??
                    '',
              ),
              author: videoItem.owner?.name,
              extra: isPgc ? Text(videoItem.subtitle ?? '') : null,
              stats: stat,
              right: 32,
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: isPgc
                  ? [
                      Text(
                        videoItem.bangumi!.season!.title!,
                        style: TextStyle(
                          fontSize:
                              template.titleSize ??
                              theme.textTheme.bodyMedium!.fontSize,
                          height: 1.42,
                          letterSpacing: 0.3,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        videoItem.subtitle!,
                        textAlign: TextAlign.start,
                        style: TextStyle(
                          fontSize: 13,
                          color: theme.colorScheme.outline,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const Spacer(),
                      stat,
                    ]
                  : [
                      Expanded(
                        child: Text(
                          videoItem.title!,
                          style: TextStyle(
                            fontSize:
                                template.titleSize ??
                                theme.textTheme.bodyMedium!.fontSize,
                            height: 1.42,
                            letterSpacing: 0.3,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        videoItem.owner!.name!,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1,
                          color: theme.colorScheme.outline,
                          overflow: TextOverflow.clip,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        spacing: 8,
                        children: [
                          stat,
                          StatWidget(
                            type: StatType.danmaku,
                            value: videoItem.stat?.danmaku,
                          ),
                        ],
                      ),
                    ],
            ),
          Positioned(
            right: 0,
            bottom: -8,
            child: iconButton(
              tooltip: context.l10n.commonRemove,
              onPressed: () => ctr.toViewDel(context, index, videoItem.aid!),
              icon: const Icon(Icons.clear),
              iconColor: theme.colorScheme.outline,
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> onPushLater(
  LaterItemModel item, {
  ValueChanged<int>? onViewLater,
}) async {
  if (item.isPugv ?? false) {
    PageUtils.viewPugv(seasonId: item.aid);
    return;
  }
  if (item.isPgc ?? false) {
    if (item.bangumi?.epId != null) {
      PageUtils.viewPgc(epId: item.bangumi!.epId, viewLater: true);
    } else if (item.redirectUrl?.isNotEmpty == true) {
      PageUtils.viewPgcFromUri(item.redirectUrl!, viewLater: true);
    }
    return;
  }
  try {
    final cid =
        item.cid ??
        await SearchHttp.ab2c(
          aid: item.aid,
          bvid: item.bvid,
        );
    if (cid != null) {
      if (onViewLater != null) {
        onViewLater(cid);
      } else {
        await PageUtils.toVideoPage(
          bvid: item.bvid,
          cid: cid,
          cover: item.pic,
          title: item.title,
          dimension: item.dimension,
          extraArguments: const {'viewLater': true},
        );
      }
    }
  } catch (err) {
    SmartDialog.showToast(err.toString());
  }
}
