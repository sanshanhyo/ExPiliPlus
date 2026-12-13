import 'dart:async';

import 'package:ex_piliplus/pages/common/common_intro_controller.dart';
import 'package:ex_piliplus/pages/video/controller.dart';
import 'package:ex_piliplus/pages/video/reply/controller.dart';
import 'package:ex_piliplus/plugin/pl_player/controller.dart';
import 'package:ex_piliplus/plugin/pl_player/utils/desktop_system_pip.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// Owns the original playback and page controllers while the video page is off
/// the navigation stack. Restoring transfers these same controllers back.
class DesktopMiniPlayerSession {
  DesktopMiniPlayerSession({
    required this.video,
    required this.intro,
    required this.reply,
    required this.detachPageListeners,
    required this.release,
  });

  final VideoDetailController video;
  final CommonIntroController intro;
  final VideoReplyController? reply;
  final VoidCallback detachPageListeners;
  final VoidCallback release;
  final Object _token = Object();

  PlPlayerController get player => video.plPlayerController;
}

class DesktopMiniPlayerCoordinator extends ChangeNotifier {
  static final instance = DesktopMiniPlayerCoordinator();
  static const _restoreKey = '_desktopMiniPlayerRestore';

  DesktopMiniPlayerSession? _session;
  bool _detached = false;
  bool _restoring = false;
  bool _notificationScheduled = false;
  bool _disposed = false;

  DesktopMiniPlayerSession? get visibleSession => _detached ? _session : null;

  bool owns(PlPlayerController player) => identical(_session?.player, player);

  bool begin(DesktopMiniPlayerSession session) {
    if (_session != null) return false;
    DesktopSystemPictureInPicture.stopIfAttached(session.player);
    _session = session;
    _detached = false;
    PlPlayerController.closeDesktopMiniPlayer = close;
    return true;
  }

  void sourceDisposed(DesktopMiniPlayerSession session) {
    if (!identical(_session, session)) {
      session.release();
      return;
    }
    _detached = true;
    _notify();
  }

  DesktopMiniPlayerSession? claim(Object? arguments) {
    final session = visibleSession;
    if (session == null ||
        arguments is! Map ||
        !identical(arguments[_restoreKey], session._token)) {
      return null;
    }
    _clear();
    session.detachPageListeners();
    return session;
  }

  void restore() {
    final session = visibleSession;
    if (session == null || _restoring) return;
    _restoring = true;
    final route = Get.toNamed<void>(
      '/videoV',
      arguments: <Object?, Object?>{
        ...session.video.args,
        _restoreKey: session._token,
      },
      preventDuplicates: false,
    );
    if (route == null) {
      _restoring = false;
    } else {
      unawaited(
        route.whenComplete(() {
          if (identical(_session, session)) _restoring = false;
        }),
      );
    }
  }

  void close() {
    final session = _session;
    if (session == null) return;
    final wasDetached = _detached;
    _clear();
    if (wasDetached) {
      session.release();
    } else {
      // The old route still owns its page until its exit animation ends.
      session.detachPageListeners();
    }
  }

  void _clear() {
    _session = null;
    _detached = false;
    _restoring = false;
    PlPlayerController.closeDesktopMiniPlayer = null;
    _notify();
  }

  void _notify() {
    if (SchedulerBinding.instance.schedulerPhase != .persistentCallbacks) {
      notifyListeners();
    } else if (!_notificationScheduled) {
      _notificationScheduled = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _notificationScheduled = false;
        if (!_disposed) notifyListeners();
      });
    }
  }

  @override
  void dispose() {
    close();
    _disposed = true;
    super.dispose();
  }
}
