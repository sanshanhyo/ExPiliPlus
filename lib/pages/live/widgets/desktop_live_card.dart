import 'package:yuri/services/lua/lua_video_hooks.dart' show LuaContentBadge;
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/user.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/request_utils.dart';
import 'package:yuri/common/widgets/desktop_menu.dart';
import 'package:yuri/common/widgets/image/image_save.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/video_card/desktop_video_thumbnail.dart';
import 'package:yuri/http/live.dart';
import 'package:yuri/models_new/live/live_feed_index/card_data_list_item.dart';
import 'package:yuri/models_new/live/live_feed_index/feedback.dart' show Reason;
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class DesktopLiveCard extends StatefulWidget {
  const DesktopLiveCard({
    super.key,
    required this.room,
    required this.firstFrame,
    required this.coverSize,
  });
  final CardLiveItem room;
  final bool firstFrame;
  final Size coverSize;
  @override
  State<DesktopLiveCard> createState() => _DesktopLiveCardState();
}

class _DesktopLiveCardState extends State<DesktopLiveCard> {
  bool hover = false;
  CardLiveItem get room => widget.room;
  String? get cover =>
      widget.firstFrame ? room.systemCover : room.cover ?? room.systemCover;
  Future<void> _menu(Offset point) async {
    final item = room;
    final src = cover;
    final l = context.l10n;
    PopupMenuItem<Object> option(Object key, IconData icon, String title) =>
        PopupMenuItem(
          value: key,
          height: DesktopMenu.itemHeight,
          child: DesktopMenu.label(Icon(icon), title),
        );
    final result = await showGlassMenu<Object>(
      context: context,
      position: DesktopMenu.anchor(context, point),
      shape: DesktopMenu.shape,
      items: [
        option('copy', Icons.link, l.commonCopyLink),
        if ((item.uid ?? 0) > 0 && item.uid != Accounts.main.mid)
          option(
            'follow',
            Icons.person_add_alt_1_outlined,
            l.followActionFollow,
          ),
        if (item.uid != null)
          option('profile', Icons.person_outline, l.memberViewProfile),
        if (src != null && src.isNotEmpty)
          option('cover', Icons.photo_outlined, l.videoSaveCover),
        for (final group in item.feedback ?? const [])
          for (final reason in group.reasons ?? const <Reason>[])
            if (reason.id != null &&
                reason.idType != null &&
                reason.name != null)
              option(reason, Icons.visibility_off_outlined, reason.name!),
      ],
    );
    if (!mounted) return;
    try {
      switch (result) {
        case 'follow':
          if (!Accounts.main.isLogin) {
            SmartDialog.showToast(l.accountPleaseSignIn);
            return;
          }
          final account = Accounts.main.mid;
          final relation = await UserHttp.userRelation(item.uid!);
          if (!mounted || account != Accounts.main.mid) return;
          if (relation case Success(:final response)) {
            if (response.attribute == 128) return;
            if ((response.attribute ?? 0) > 0) {
              SmartDialog.showToast(l.followActionFollowing);
              return;
            }
            await RequestUtils.actionRelationMod(
              context: context,
              mid: item.uid!,
              isFollow: false,
              afterMod: (_) {},
            );
          } else {
            relation.toast();
          }
        case 'copy':
          await Utils.copyText('https://live.bilibili.com/${item.roomid}');
        case 'profile':
          Get.toNamed('/member?mid=${item.uid}');
        case 'cover':
          imageSaveDialog(title: item.title, cover: src);
        case final Reason reason:
          final res = await LiveHttp.liveFeedback(
            item.roomid!,
            reason.id!,
            reason.idType!,
          );
          if (res.isSuccess) {
            SmartDialog.showToast(l.commonSubmitSucceeded);
          } else {
            res.toast();
          }
      }
    } catch (_) {
      if (mounted) SmartDialog.showToast(l.networkServerError);
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = ColorScheme.of(context);
    final title = room.title ?? '';
    return InkWell(
      onTap: () => PageUtils.toLiveRoom(room.roomid),
      onHover: (v) => setState(() => hover = v),
      onSecondaryTapDown: (d) => _menu(d.globalPosition),
      borderRadius: DesktopVideoThumbnail.radius,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: DesktopVideoThumbnail.ratio,
            child: ClipRRect(
              borderRadius: DesktopVideoThumbnail.radius,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AnimatedScale(
                    scale: hover ? 1.04 : 1,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    child: DesktopVideoThumbnail(
                      src: cover,
                      size: widget.coverSize,
                    ),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Colors.black54],
                        stops: [.6, 1],
                      ),
                    ),
                  ),
                  const Positioned(
                    left: 10,
                    top: 10,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Color(0xffe93052),
                        borderRadius: BorderRadius.all(Radius.circular(5)),
                      ),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        child: Text(
                          'LIVE',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: .7,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 10,
                    left: 70,
                    right: 8,
                    child: Align(
                      alignment: Alignment.topRight,
                      child: LuaContentBadge(item: room),
                    ),
                  ),
                  if (room.watchedShow?.textLarge case final text?)
                    Positioned(
                      bottom: 8,
                      right: 10,
                      left: 10,
                      child: Text(
                        text,
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Row(
              children: [
                NetworkImgLayer(
                  type: .avatar,
                  src: room.face,
                  width: 32,
                  height: 32,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: hover ? color.primary : color.onSurface,
                        ),
                      ),
                      Text(
                        [room.uname, room.areaName]
                            .whereType<String>()
                            .where((s) => s.isNotEmpty)
                            .join(' '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: color.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Builder(
                  builder: (context) => InkResponse(
                    radius: 18,
                    child: const SizedBox(
                      width: 32,
                      height: 36,
                      child: Icon(Icons.more_vert, size: 18),
                    ),
                    onTap: () => _menu(
                      (context.findRenderObject()! as RenderBox).localToGlobal(
                        const Offset(0, 30),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
