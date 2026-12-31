import 'package:yuri/services/lua/lua_video_hooks.dart' show LuaContentOverlay;
import 'package:yuri/pages/live/widgets/mobile_live_discovery.dart';
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/image/image_save.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/http/live.dart';
import 'package:yuri/models_new/live/live_feed_index/card_data_list_item.dart';
import 'package:yuri/models_new/live/live_feed_index/feedback.dart';
import 'package:yuri/pages/search/widgets/search_text.dart';
import 'package:yuri/utils/extension/iterable_ext.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

// 视频卡片 - 垂直布局
class LiveCardVApp extends StatelessWidget {
  final CardLiveItem item;
  final bool showFirstFrame;

  const LiveCardVApp({
    super.key,
    required this.item,
    this.showFirstFrame = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    void onLongPress() => imageSaveDialog(
      title: item.title,
      cover: showFirstFrame ? item.systemCover : item.cover,
    );
    if (PlatformUtils.isMobile) {
      return MobileLiveTile(
        badgeSource: item,
        cover: showFirstFrame ? item.systemCover : item.cover,
        face: item.face,
        name: item.uname,
        title: item.title,
        area: item.areaName,
        watchers: item.watchedShow?.textLarge,
        onTap: () => PageUtils.toLiveRoom(item.roomid),
        onLongPress: onLongPress,
        feedback: item.feedback.isNullOrEmpty
            ? null
            : SizedBox(width: 30, child: feedbackButton(context, theme)),
      );
    }
    return Stack(
      children: [
        Card(
          clipBehavior: Clip.hardEdge,
          child: InkWell(
            onTap: () => PageUtils.toLiveRoom(item.roomid),
            onLongPress: onLongPress,
            onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
            child: Column(
              crossAxisAlignment: .start,
              children: [
                AspectRatio(
                  aspectRatio: Style.aspectRatio,
                  child: LayoutBuilder(
                    builder: (context, boxConstraints) => Stack(
                      clipBehavior: Clip.none,
                      children: [
                        NetworkImgLayer(
                          src: showFirstFrame ? item.systemCover : item.cover,
                          width: boxConstraints.maxWidth,
                          height: boxConstraints.maxHeight,
                          type: .emote,
                        ),
                        LuaContentOverlay(item: item),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: videoStat(),
                        ),
                      ],
                    ),
                  ),
                ),
                liveContent(theme),
              ],
            ),
          ),
        ),
        if (!item.feedback.isNullOrEmpty)
          Positioned(
            right: -5,
            bottom: -2,
            width: 29,
            height: 29,
            child: feedbackButton(context, theme),
          ),
      ],
    );
  }

  Widget feedbackButton(BuildContext context, ThemeData theme) => IconButton(
    padding: .zero,
    onPressed: () {
      Widget actionButton(Reason r) => SearchText(
        text: r.name!,
        onTap: (_) async {
          Get.back();
          SmartDialog.showLoading(
            msg: context.l10n.commonSubmitting,
          );
          final res = await LiveHttp.liveFeedback(
            item.roomid!,
            r.id!,
            r.idType!,
          );
          SmartDialog.dismiss();
          if (!context.mounted) return;
          if (res.isSuccess) {
            SmartDialog.showToast(
              context.l10n.commonSubmitSucceeded,
            );
          } else {
            res.toast();
          }
        },
      );

      final feedback = item.feedback!;
      showGlassDialog(
        context: context,
        builder: (context) {
          return SimpleDialog(
            contentPadding: const .fromLTRB(24, 16, 24, 19),
            children: [
              for (var i in feedback) ...[
                const SizedBox(height: 5),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: i.title,
                        style: theme.textTheme.titleMedium,
                      ),
                      TextSpan(
                        text: '\n${i.subtitle}',
                        style: TextStyle(
                          color: theme.colorScheme.outline,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 8.0,
                  runSpacing: 8.0,
                  children: i.reasons!.map(actionButton).toList(),
                ),
              ],
              const Divider(),
              Center(
                child: FilledButton.tonal(
                  onPressed: Get.back,
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Text(context.l10n.commonCancel),
                ),
              ),
            ],
          );
        },
      );
    },
    icon: Icon(
      Icons.more_vert_outlined,
      size: 17,
      color: theme.colorScheme.outline,
    ),
  );

  Widget liveContent(ThemeData theme) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(5, 8, 5, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              item.title.toString(),
              textAlign: TextAlign.start,
              style: const TextStyle(letterSpacing: 0.3),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              item.uname.toString(),
              textAlign: TextAlign.start,
              style: TextStyle(
                fontSize: theme.textTheme.labelMedium!.fontSize,
                color: theme.colorScheme.outline,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget videoStat() {
    return Container(
      height: 50,
      padding: const EdgeInsets.only(top: 26, left: 10, right: 10),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Colors.transparent, Colors.black54],
          tileMode: TileMode.mirror,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            item.areaName.toString(),
            style: const TextStyle(fontSize: 11, color: Colors.white),
          ),
          if (item.watchedShow?.textLarge case final textLarge?)
            Text(
              textLarge,
              style: const TextStyle(fontSize: 11, color: Colors.white),
            ),
        ],
      ),
    );
  }
}
