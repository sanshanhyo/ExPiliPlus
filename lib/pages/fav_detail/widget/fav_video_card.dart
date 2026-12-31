import 'package:yuri/services/lua/lua_video_hooks.dart' show LuaContentOverlay;
import 'package:yuri/common/widgets/video_card/studio_video_template.dart';
import 'package:yuri/common/widgets/media_library.dart';
import 'package:yuri/common/widgets/dialog/dialog.dart';
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/badge.dart';
import 'package:yuri/common/widgets/button/icon_button.dart';
import 'package:yuri/common/widgets/image/image_save.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/select_mask.dart';
import 'package:yuri/common/widgets/stat/stat.dart';
import 'package:yuri/grpc/bilibili/app/listener/v1.pbenum.dart'
    show PlaylistSource;
import 'package:yuri/models/common/badge_type.dart';
import 'package:yuri/models/common/stat_type.dart';
import 'package:yuri/models_new/fav/fav_detail/media.dart';
import 'package:yuri/pages/audio/view.dart';
import 'package:yuri/pages/fav_detail/controller.dart';
import 'package:yuri/utils/date_utils.dart';
import 'package:yuri/utils/duration_utils.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

// 收藏视频卡片 - 水平布局
class FavVideoCardH extends StatelessWidget {
  final FavDetailItemModel item;
  final int? index;
  final BaseFavController? ctr;
  final LibraryLayout? libraryLayout;

  const FavVideoCardH({
    super.key,
    required this.item,
    this.index,
    this.ctr,
    this.libraryLayout,
  }) : assert(ctr == null || index != null);

  bool get isSort => ctr == null;

  void _onTap() {
    // 0/4/16/...: 正常；9: up自己删除；1: 其他原因删除
    if (const [1, 9].contains(item.attr)) {
      Get.toNamed('/member?mid=${item.upper?.mid}');
      return;
    }

    switch (item.type) {
      case 12:
        AudioPage.toAudioPage(
          oid: item.id!,
          itemType: 3,
          from: PlaylistSource.AUDIO_CARD,
        );
        break;
      case 24:
        PageUtils.viewPgc(
          seasonId: item.ogv!.seasonId,
          epId: item.id,
        );
        break;
      default:
        ctr!.onViewFav(item, index);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final template = StudioVideoTemplate.of(context);
    final isOwner = !isSort && ctr!.isOwner;
    late final enableMultiSelect = ctr?.enableMultiSelect.value ?? false;
    final colorScheme = ColorScheme.of(context);

    final onLongPress = isSort || enableMultiSelect
        ? null
        : isOwner && !enableMultiSelect
        ? () {
            ctr!
              ..enableMultiSelect.value = true
              ..onSelect(item);
          }
        : () => imageSaveDialog(
            title: item.title,
            cover: item.cover,
            bvid: item.bvid,
          );

    if (libraryLayout case final layout?) {
      return LibraryItem(
        video: LibraryVideoFields(
          author: item.upper?.name,
          date: item.favTime == null
              ? null
              : DateFormatUtils.dateFormat(item.favTime),
        ),
        layout: layout,
        onTap: enableMultiSelect ? () => ctr!.onSelect(item) : _onTap,
        onLongPress: onLongPress,
        title: Text(
          item.title ?? '',
          maxLines: layout == LibraryLayout.compact ? 1 : 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          [
            if (item.upper?.name?.isNotEmpty == true) item.upper!.name!,
            if (item.favTime != null) DateFormatUtils.dateFormat(item.favTime),
          ].join(' '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        detail: layout != LibraryLayout.list
            ? null
            : item.type == 24
            ? Text(
                item.intro ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              )
            : FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    StatWidget(type: StatType.play, value: item.cntInfo?.play),
                    StatWidget(
                      type: StatType.danmaku,
                      value: item.cntInfo?.danmaku,
                    ),
                  ],
                ),
              ),
        cover: LayoutBuilder(
          builder: (context, box) => Stack(
            fit: StackFit.expand,
            children: [
              NetworkImgLayer(
                src: item.cover,
                width: box.maxWidth,
                height: box.maxHeight,
              ),
              LuaContentOverlay(item: item, trailing: 32),
              PBadge(
                text: DurationUtils.formatDuration(item.duration),
                right: 5,
                bottom: 5,
                type: PBadgeType.gray,
              ),
              PBadge(
                text: item.type == 12
                    ? context.l10n.favoriteAudio
                    : item.ogv?.typeName,
                top: 5,
                right: 5,
              ),
              if (enableMultiSelect)
                Positioned.fill(
                  child: ColoredBox(
                    color: item.checked ? Colors.black38 : Colors.transparent,
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: Checkbox(
                        value: item.checked,
                        onChanged: (_) => ctr!.onSelect(item),
                        fillColor: WidgetStateProperty.resolveWith(
                          (states) => states.contains(WidgetState.selected)
                              ? colorScheme.primary
                              : Colors.white70,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        trailing: !isOwner || enableMultiSelect
            ? null
            : glassPopupButton<VoidCallback>(
                icon: const Icon(Icons.more_horiz_rounded),
                onSelected: (run) => run(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: onLongPress,
                    child: Text(context.l10n.commonMultiSelect),
                  ),
                  PopupMenuItem(
                    value: () => showConfirmDialog(
                      context: context,
                      title: Text(context.l10n.favoriteRemoveConfirm),
                      actionType: ConfirmAction.delete,
                      onConfirm: () =>
                          ctr!.onCancelFav(index!, item.id!, item.type!),
                    ),
                    child: Text(
                      context.l10n.commonRemoveFromFavorites,
                      style: TextStyle(color: colorScheme.error),
                    ),
                  ),
                ],
              ),
      );
    }

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: isSort
            ? null
            : enableMultiSelect
            ? () => ctr!.onSelect(item)
            : _onTap,
        onLongPress: onLongPress,
        onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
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
                  child: LayoutBuilder(
                    builder: (context, boxConstraints) {
                      double maxWidth = boxConstraints.maxWidth;
                      double maxHeight = boxConstraints.maxHeight;
                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          NetworkImgLayer(
                            src: item.cover,
                            width: maxWidth,
                            height: maxHeight,
                          ),
                          LuaContentOverlay(item: item, trailing: 32),
                          PBadge(
                            text: DurationUtils.formatDuration(item.duration),
                            right: 6.0,
                            bottom: 6.0,
                            type: PBadgeType.gray,
                          ),
                          if (item.type == 12)
                            PBadge(
                              text: context.l10n.favoriteAudio,
                              top: 6.0,
                              right: 6.0,
                              type: PBadgeType.gray,
                            )
                          else
                            PBadge(
                              text: item.ogv?.typeName,
                              top: 6.0,
                              right: 6.0,
                              bottom: null,
                              left: null,
                            ),
                          if (!isSort)
                            Positioned.fill(
                              child: selectMask(
                                colorScheme,
                                item.checked,
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
                content(context, colorScheme, isOwner),
                gap: const SizedBox(width: 10),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget content(BuildContext context, ColorScheme colorScheme, bool isOwner) {
    final template = StudioVideoTemplate.of(context);
    return Expanded(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (template.reordered)
            template.metadata(
              context,
              title: Text(item.title ?? ''),
              author: item.upper?.name,
              date: item.favTime == null
                  ? null
                  : DateFormatUtils.dateFormat(item.favTime),
              stats: item.type == 24
                  ? null
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 8,
                      children: [
                        StatWidget(type: .play, value: item.cntInfo?.play),
                        StatWidget(
                          type: .danmaku,
                          value: item.cntInfo?.danmaku,
                        ),
                      ],
                    ),
              extra: item.type == 24 && item.intro?.isNotEmpty == true
                  ? Text(item.intro!)
                  : null,
              right: isOwner ? 32 : 0,
            )
          else
            Column(
              spacing: 3,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title!,
                  textAlign: TextAlign.start,
                  style: TextStyle(
                    fontSize: template.titleSize,
                    letterSpacing: 0.3,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (item.type == 24 && item.intro?.isNotEmpty == true)
                  Text(
                    item.intro!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: colorScheme.outline,
                    ),
                  ),
                const Spacer(),
                Text(
                  '${DateFormatUtils.dateFormat(item.favTime)} ${item.upper?.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    height: 1,
                    fontSize: 12,
                    color: colorScheme.outline,
                  ),
                ),
                if (item.type != 24)
                  Row(
                    spacing: 8,
                    children: [
                      StatWidget(
                        type: StatType.play,
                        value: item.cntInfo?.play,
                      ),
                      StatWidget(
                        type: StatType.danmaku,
                        value: item.cntInfo?.danmaku,
                      ),
                    ],
                  ),
              ],
            ),
          if (isOwner)
            Positioned(
              right: 0,
              bottom: -8,
              child: iconButton(
                icon: const Icon(Icons.clear),
                tooltip: context.l10n.commonRemoveFromFavorites,
                iconColor: colorScheme.outline,
                onPressed: () => showGlassDialog(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: Text(context.l10n.commonNotice),
                    content: Text(context.l10n.favoriteRemoveConfirm),
                    actions: [
                      TextButton(
                        onPressed: Get.back,
                        child: Text(
                          context.l10n.commonCancel,
                          style: TextStyle(color: colorScheme.outline),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          Get.back();
                          ctr!.onCancelFav(index!, item.id!, item.type!);
                        },
                        child: Text(context.l10n.favoriteConfirmRemove),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
