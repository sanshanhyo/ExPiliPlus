import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/button/icon_button.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/select_mask.dart';
import 'package:ex_piliplus/common/widgets/stat/stat.dart';
import 'package:ex_piliplus/http/search.dart';
import 'package:ex_piliplus/models/common/stat_type.dart';
import 'package:ex_piliplus/models_new/later/list.dart';
import 'package:ex_piliplus/pages/later/controller.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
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
            children: <Widget>[
              AspectRatio(
                aspectRatio: Style.aspectRatio,
                child: _cover(theme),
              ),
              const SizedBox(width: 10),
              content(context, theme),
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
    final isPgc = videoItem.isPgc == true && videoItem.bangumi != null;
    Widget stat = StatWidget(
      type: StatType.play,
      value: videoItem.stat?.view,
    );
    return Expanded(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: isPgc
                ? [
                    Text(
                      videoItem.bangumi!.season!.title!,
                      style: TextStyle(
                        fontSize: theme.textTheme.bodyMedium!.fontSize,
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
                          fontSize: theme.textTheme.bodyMedium!.fontSize,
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
