import 'package:yuri/common/widgets/glass_routes.dart';

import 'dart:async';

import 'package:yuri/common/widgets/desktop_menu.dart';
import 'package:yuri/common/widgets/desktop_motion_surface.dart';
import 'package:yuri/pages/common/common_intro_controller.dart';
import 'package:yuri/pages/video/controller.dart';
import 'package:yuri/pages/video/widgets/header_control.dart';
import 'package:yuri/plugin/pl_player/controller.dart';
import 'package:yuri/plugin/pl_player/widgets/desktop_playback_actions.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/utils/desktop_shortcuts.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/utils.dart';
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

  final lua = LuaService.instance;
  final menuRevision = lua.revision;
  final extensions = !detail.isFileSource && !player.isLive
      ? lua.active('playerMenu')
      : const <LuaScript>[];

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
    height: DesktopMenu.itemHeight,
    child: Row(
      spacing: DesktopMenu.iconGap,
      children: [
        Icon(icon, size: DesktopMenu.iconSize),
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
    final chosen = await showGlassMenu<VoidCallback>(
      context: context,
      popUpAnimationStyle: desktopPopupAnimationStyle(context),
      useRootNavigator: true,
      position: DesktopMenu.anchor(context, globalPosition, root: true),
      elevation: 8,
      shape: DesktopMenu.shape,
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
            l10n.desktopPlayerMini,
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
            wide ? l10n.desktopPlayerExitWide : l10n.desktopPlayerWide,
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
        if (extensions.isNotEmpty) ...[
          const PopupMenuDivider(),
          for (final script in extensions)
            item(script.name, Icons.extension_outlined, () {
              if (lua.revision == menuRevision && isCurrentSource()) {
                unawaited(player.runLuaMenu(script.id));
              }
            }),
        ],
        if (hasLinks) ...[
          const PopupMenuDivider(),
          item(
            l10n.commonCopyLink,
            Icons.link,
            () => copyLink(atPosition: false),
          ),
          item(
            l10n.desktopPlayerCopyTimedLink,
            Icons.link,
            () => copyLink(atPosition: true),
          ),
          if (sourceBvid.isNotEmpty)
            item(
              l10n.desktopPlayerCopyBv,
              Icons.copy_all_outlined,
              () => unawaited(Utils.copyText(sourceBvid)),
            ),
          if (aid > 0)
            item(
              l10n.desktopPlayerCopyAv,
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
