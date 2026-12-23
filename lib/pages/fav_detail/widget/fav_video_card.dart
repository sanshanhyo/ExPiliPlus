import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/badge.dart';
import 'package:ex_piliplus/common/widgets/button/icon_button.dart';
import 'package:ex_piliplus/common/widgets/image/image_save.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/select_mask.dart';
import 'package:ex_piliplus/common/widgets/stat/stat.dart';
import 'package:ex_piliplus/grpc/bilibili/app/listener/v1.pbenum.dart'
    show PlaylistSource;
import 'package:ex_piliplus/models/common/badge_type.dart';
import 'package:ex_piliplus/models/common/stat_type.dart';
import 'package:ex_piliplus/models_new/fav/fav_detail/media.dart';
import 'package:ex_piliplus/pages/audio/view.dart';
import 'package:ex_piliplus/pages/fav_detail/controller.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/duration_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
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
          ].join(' · '),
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
              const SizedBox(width: 10),
              content(context, colorScheme, isOwner),
            ],
          ),
        ),
      ),
    );
  }

  Widget content(BuildContext context, ColorScheme colorScheme, bool isOwner) {
    return Expanded(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Column(
            spacing: 3,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.title!,
                textAlign: TextAlign.start,
                style: const TextStyle(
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
