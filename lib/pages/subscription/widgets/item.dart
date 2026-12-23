import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/badge.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/common/widgets/image/image_save.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/models_new/sub/sub/list.dart';
import 'package:ex_piliplus/pages/fav_detail/view.dart';
import 'package:ex_piliplus/pages/subscription_detail/view.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class SubItem extends StatelessWidget {
  final SubItemModel item;
  final VoidCallback cancelSub;
  final LibraryLayout? layout;
  const SubItem({
    super.key,
    required this.item,
    this.layout,
    required this.cancelSub,
  });

  void onLongPress() => imageSaveDialog(title: item.title, cover: item.cover);

  @override
  Widget build(BuildContext context) {
    String heroTag = Utils.makeHeroTag(item.id);
    final type = switch (item.type) {
      11 => context.l10n.subscriptionFolder,
      21 => context.l10n.subscriptionCollection,
      _ => context.l10n.subscriptionOtherType('${item.type}'),
    };
    void onLongPress() => imageSaveDialog(
      title: item.title,
      cover: item.cover,
    );
    if (layout case final mode?) {
      return LibraryItem(
        layout: mode,
        cover: LayoutBuilder(
          builder: (_, box) => Stack(
            fit: StackFit.expand,
            children: [
              Hero(
                tag: heroTag,
                child: NetworkImgLayer(
                  src: item.cover,
                  width: box.maxWidth,
                  height: box.maxHeight,
                ),
              ),
              PBadge(right: 5, bottom: 5, text: type),
            ],
          ),
        ),
        title: Text(item.title ?? ''),
        subtitle: Text(item.upper?.name ?? ''),
        detail: Text(
          context.l10n.subscriptionVideoCount(
            NumUtils.numFormat(item.mediaCount),
          ),
        ),
        trailing: IconButton(
          tooltip: context.l10n.commonRemove,
          onPressed: item.id != null && item.type != null ? cancelSub : null,
          icon: const Icon(Icons.bookmark_remove_outlined, size: 20),
        ),
        onTap: () => onPushSub(type, heroTag, item),
        onLongPress: onLongPress,
      );
    }
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => onPushSub(
          type,
          heroTag,
          item,
          panel: DesktopSidePanelScope.maybeOf(context),
        ),
        onLongPress: onLongPress,
        onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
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
                        Hero(
                          tag: heroTag,
                          child: NetworkImgLayer(
                            src: item.cover,
                            width: maxWidth,
                            height: maxHeight,
                          ),
                        ),
                        PBadge(
                          right: 6,
                          top: 6,
                          text: type,
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(width: 10),
              content(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget content(BuildContext context) {
    final theme = Theme.of(context);
    final style = TextStyle(
      fontSize: 13,
      color: theme.colorScheme.outline,
    );
    return Expanded(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  item.title ?? '',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.start,
                  style: const TextStyle(
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              Text(
                context.l10n.subscriptionUploader(item.upper?.name ?? ''),
                textAlign: TextAlign.start,
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                context.l10n.subscriptionVideoCount(
                  NumUtils.numFormat(item.mediaCount),
                ),
                textAlign: TextAlign.start,
                style: style,
              ),
            ],
          ),
          Positioned(
            bottom: 0,
            right: 0,
            height: 35,
            width: 35,
            child: IconButton(
              onPressed: item.id != null && item.type != null
                  ? cancelSub
                  : null,
              tooltip: context.l10n.commonRemove,
              style: TextButton.styleFrom(
                foregroundColor: theme.colorScheme.outline,
                padding: EdgeInsets.zero,
              ),
              icon: const Icon(Icons.delete_outline, size: 18),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void>? onPushSub(
  String label,
  String heroTag,
  SubItemModel item, {
  DesktopSidePanelScope? panel,
}) {
  final id = item.id;
  if (item.state == 1 || id == null) {
    SmartDialog.showToast(Get.context!.l10n.subscriptionUnavailable(label));
    return null;
  }
  if (item.type == 11) {
    if (panel != null) {
      return panel.push<void>(
        (_) => FavDetailPage(mediaId: id, heroTag: heroTag),
      );
    }
    return Get.toNamed(
      '/favDetail',
      parameters: {
        'mediaId': id.toString(),
        'heroTag': heroTag,
      },
    );
  } else if (panel != null) {
    return panel.push<void>(
      (_) => SubDetailPage(initialItem: item, heroTag: heroTag),
    );
  }
  return SubDetailPage.toSubDetailPage(id, heroTag: heroTag, subInfo: item);
}
