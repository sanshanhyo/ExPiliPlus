import 'dart:async';

import 'package:ex_piliplus/http/constants.dart';
import 'package:ex_piliplus/plugin/pl_player/controller.dart';
import 'package:ex_piliplus/plugin/pl_player/utils/desktop_system_pip.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

String desktopPlaybackText(
  BuildContext context,
  String simplified,
  String traditional,
  String english,
) {
  final locale = Localizations.localeOf(context);
  return switch ((locale.languageCode, locale.scriptCode)) {
    ('zh', 'Hant') => traditional,
    ('zh', _) => simplified,
    _ => english,
  };
}

String? desktopPlaybackLink({
  required String bvid,
  required int aid,
  int? episode,
  int? part,
  Duration? position,
}) {
  final String path;
  if (episode != null && episode > 0) {
    path = '/bangumi/play/ep$episode';
  } else if (bvid.isNotEmpty) {
    path = '/video/$bvid';
  } else if (aid > 0) {
    path = '/video/av$aid';
  } else {
    return null;
  }

  final base = Uri.parse(HttpString.baseUrl);
  final query = <String, String>{
    if ((episode == null || episode <= 0) && part != null && part > 1)
      'p': '$part',
    if (position != null && position.inMilliseconds > 0)
      't': (position.inMilliseconds / 1000).toString(),
  };
  return base
      .replace(path: path, queryParameters: query.isEmpty ? null : query)
      .toString();
}

Future<void> toggleDesktopPlaybackPip(PlPlayerController controller) async {
  final player = controller.videoPlayerController;
  if (player == null) return;
  if (controller.isFullScreen.value) {
    await controller.triggerFullScreen(status: false);
  }
  if (!identical(controller.videoPlayerController, player) ||
      controller.isFullScreen.value) {
    return;
  }
  controller.controlsLock.value = false;
  controller.controls = false;
  if (controller.isDesktopPip ||
      !await DesktopSystemPictureInPicture.toggle(controller)) {
    if (identical(controller.videoPlayerController, player) &&
        !controller.isFullScreen.value) {
      controller.toggleDesktopPip();
    }
  }
}

Future<void> stepDesktopPlaybackFrame(
  PlPlayerController controller, {
  required bool forward,
}) async {
  final player = controller.videoPlayerController;
  if (player == null || controller.isLive) return;
  try {
    await player.command([forward ? 'frame-step' : 'frame-back-step']);
    if (identical(controller.videoPlayerController, player)) {
      controller
        ..notifyExplicitAction(PlPlayerExplicitAction.playback)
        ..notifyExplicitAction(PlPlayerExplicitAction.seek);
    }
  } catch (error) {
    if (kDebugMode) debugPrint('Unable to step the video frame: $error');
  }
}

void toggleDesktopPlaybackMute(
  BuildContext context,
  PlPlayerController controller, {
  bool showToast = false,
}) {
  if (controller.videoPlayerController == null) return;
  unawaited(controller.toggleDesktopMute());
  if (showToast) {
    final l10n = context.l10n;
    SmartDialog.showToast(
      controller.isMuted ? l10n.playerMuted : l10n.playerUnmuted,
    );
  }
}
