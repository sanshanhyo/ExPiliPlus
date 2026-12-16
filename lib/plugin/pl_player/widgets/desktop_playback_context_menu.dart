import 'dart:async';

import 'package:ex_piliplus/common/widgets/desktop_motion_surface.dart';
import 'package:ex_piliplus/pages/common/common_intro_controller.dart';
import 'package:ex_piliplus/pages/video/controller.dart';
import 'package:ex_piliplus/pages/video/widgets/header_control.dart';
import 'package:ex_piliplus/plugin/pl_player/controller.dart';
import 'package:ex_piliplus/plugin/pl_player/widgets/desktop_playback_actions.dart';
import 'package:ex_piliplus/utils/desktop_shortcuts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

Future<void> showDesktopPlaybackContextMenu(
  BuildContext context, {
  required Offset globalPosition,
  required PlPlayerController player,
  required VideoDetailController detail,
  required CommonIntroController intro,
  required VoidCallback? minimize,
}) async {
  final l10n = context.l10n;
  final nativePlayer = player.videoPlayerController;
  if (nativePlayer == null) return;
  final anchor = Navigator.of(context, rootNavigator: true).overlay!.context;
  final overlay = anchor.findRenderObject()! as RenderBox;
  final position = overlay.globalToLocal(globalPosition);
  final sourceBvid = detail.bvid;
  final sourceCid = detail.cid.value;
  final fullScreen = player.isFullScreen.value;
  final wide = detail.desktopWideMode.value;
  final toggleWide = detail.toggleDesktopWideMode;
  final partIndex = intro.videoDetail.value.pages?.indexWhere(
    (part) => part.cid == sourceCid,
  );
  final aid = detail.aid;
  final episode = detail.epId;
  final hasLinks = !detail.isFileSource && (sourceBvid.isNotEmpty || aid > 0);

  bool isCurrentSource() =>
      !detail.isClosed &&
      detail.cid.value == sourceCid &&
      detail.bvid == sourceBvid &&
      identical(player.videoPlayerController, nativePlayer);

  void copyLink({required bool atPosition}) {
    if (!isCurrentSource()) return;
    final link = desktopPlaybackLink(
      bvid: sourceBvid,
      aid: aid,
      episode: episode,
      part: partIndex == null || partIndex < 0 ? null : partIndex + 1,
      position: atPosition ? nativePlayer.state.position : null,
    );
    if (link != null) unawaited(Utils.copyText(link));
  }

  PopupMenuItem<VoidCallback> item(
    String label,
    IconData icon,
    VoidCallback action, {
    String? shortcut,
  }) => PopupMenuItem(
    value: action,
    height: 36,
    child: Row(
      spacing: 10,
      children: [
        Icon(icon, size: 17),
        Expanded(child: Text(label, overflow: TextOverflow.ellipsis)),
        if (shortcut != null)
          Text(
            shortcut,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: ColorScheme.of(context).onSurfaceVariant,
            ),
          ),
      ],
    ),
  );

  final hold = Object();
  player.holdDesktopControls(hold, true);
  try {
    final chosen = await showMenu<VoidCallback>(
      context: context,
      popUpAnimationStyle: desktopPopupAnimationStyle(context),
      useRootNavigator: true,
      position: RelativeRect.fromSize(
        Rect.fromLTWH(position.dx, position.dy, 1, 1),
        overlay.size,
      ),
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      constraints: const BoxConstraints(minWidth: 242, maxWidth: 282),
      items: [
        item(
          nativePlayer.state.playing ? l10n.commonPause : l10n.playerPlay,
          nativePlayer.state.playing ? Icons.pause : Icons.play_arrow,
          () => unawaited(player.onDoubleTapCenter()),
          shortcut: DesktopShortcut.playPause.label(),
        ),
        if (minimize != null && !fullScreen && !player.isDesktopPip)
          item(
            desktopPlaybackText(context, '迷你播放器', '迷你播放器', 'Mini player'),
            Icons.picture_in_picture_alt_outlined,
            minimize,
          ),
        item(
          l10n.playerPictureInPicture,
          Icons.picture_in_picture_outlined,
          () => unawaited(toggleDesktopPlaybackPip(player)),
          shortcut: DesktopShortcut.pictureInPicture.label(),
        ),
        if (toggleWide != null && !fullScreen && !player.isDesktopPip)
          item(
            wide
                ? desktopPlaybackText(
                    context,
                    '退出宽屏',
                    '退出寬螢幕',
                    'Exit theater mode',
                  )
                : desktopPlaybackText(context, '宽屏模式', '寬螢幕模式', 'Theater mode'),
            wide ? Icons.view_sidebar_outlined : Icons.width_full_outlined,
            toggleWide,
            shortcut: DesktopShortcut.wideMode.label(),
          ),
        if (!player.isDesktopPip)
          item(
            fullScreen ? l10n.playerExitFullScreen : l10n.playerFullScreen,
            fullScreen ? Icons.fullscreen_exit : Icons.fullscreen,
            () => unawaited(player.triggerFullScreen(status: !fullScreen)),
            shortcut: DesktopShortcut.fullscreen.label(),
          ),
        if (hasLinks) ...[
          const PopupMenuDivider(),
          item(
            l10n.commonCopyLink,
            Icons.link,
            () => copyLink(atPosition: false),
          ),
          item(
            desktopPlaybackText(
              context,
              '复制当前时间链接',
              '複製目前時間的連結',
              'Copy link at current time',
            ),
            Icons.link,
            () => copyLink(atPosition: true),
          ),
          if (sourceBvid.isNotEmpty)
            item(
              desktopPlaybackText(context, '复制 BV 号', '複製 BV 號', 'Copy BV ID'),
              Icons.copy_all_outlined,
              () => unawaited(Utils.copyText(sourceBvid)),
            ),
          if (aid > 0)
            item(
              desktopPlaybackText(context, '复制 AV 号', '複製 AV 號', 'Copy AV ID'),
              Icons.copy_all_outlined,
              () => unawaited(Utils.copyText('av$aid')),
            ),
        ],
        const PopupMenuDivider(),
        item(
          l10n.playerScreenshot,
          Icons.photo_camera_outlined,
          () => unawaited(player.takeScreenshot()),
          shortcut: DesktopShortcut.screenshot.label(),
        ),
        item(
          l10n.playerPlaybackInfo,
          Icons.info_outline,
          () => HeaderControlState.showPlayerInfo(
            context,
            player: nativePlayer,
          ),
        ),
        if (detail.isUgc && !detail.isFileSource && player.enableSponsorBlock)
          item(
            l10n.playerSubmitSegment,
            Icons.upload_outlined,
            () => detail.onBlock(context),
          ),
      ],
    );
    if (context.mounted && isCurrentSource()) chosen?.call();
  } finally {
    player.holdDesktopControls(hold, false);
  }
}
