import 'dart:async';
import 'dart:math' as math;

import 'package:ex_piliplus/pages/common/common_intro_controller.dart';
import 'package:ex_piliplus/pages/main/widgets/desktop_shortcut_help.dart';
import 'package:ex_piliplus/pages/video/controller.dart';
import 'package:ex_piliplus/pages/video/introduction/ugc/controller.dart';
import 'package:ex_piliplus/plugin/pl_player/controller.dart';
import 'package:ex_piliplus/plugin/pl_player/widgets/desktop_playback_actions.dart';
import 'package:ex_piliplus/utils/desktop_shortcuts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:material_ui/material_ui.dart';
import 'package:collection/collection.dart';
import 'package:flutter/services.dart'
    show
        KeyDownEvent,
        KeyUpEvent,
        LogicalKeyboardKey,
        PhysicalKeyboardKey,
        HardwareKeyboard;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

bool isPlayerEditingText() => isEditingDesktopText;

class PlayerFocus extends StatefulWidget {
  const PlayerFocus({
    super.key,
    required this.child,
    required this.plPlayerController,
    this.introController,
    required this.onSendDanmaku,
    this.canPlay,
    this.onSkipSegment,
    this.onRefresh,
    this.onToggleWideMode,
    this.onFocusDanmaku,
  });

  final Widget child;
  final PlPlayerController plPlayerController;
  final CommonIntroController? introController;
  final VoidCallback onSendDanmaku;
  final ValueGetter<bool>? canPlay;
  final ValueGetter<bool>? onSkipSegment;
  final VoidCallback? onRefresh;
  final VoidCallback? onToggleWideMode;
  final ValueGetter<bool>? onFocusDanmaku;

  static bool _shouldHandle(LogicalKeyboardKey logicalKey) {
    return logicalKey == LogicalKeyboardKey.tab ||
        logicalKey == LogicalKeyboardKey.arrowLeft ||
        logicalKey == LogicalKeyboardKey.arrowRight ||
        logicalKey == LogicalKeyboardKey.arrowUp ||
        logicalKey == LogicalKeyboardKey.arrowDown;
  }

  @override
  State<PlayerFocus> createState() => _PlayerFocusState();
}

class _PlayerFocusState extends State<PlayerFocus> {
  static final _lastSubtitle = Expando<({int cid, int index})>(
    'Last desktop subtitle',
  );
  final _desktopHeldKeys = <PhysicalKeyboardKey, LogicalKeyboardKey>{};

  PlPlayerController get plPlayerController => widget.plPlayerController;
  CommonIntroController? get introController => widget.introController;

  bool _isUsingSlider() {
    final focus = FocusManager.instance.primaryFocus?.context;
    return focus?.widget is Slider ||
        focus?.findAncestorWidgetOfExactType<Slider>() != null;
  }

  static final _holdKeys = {
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.keyQ,
    LogicalKeyboardKey.keyR,
  };

  void _cancelDesktopHeldKey(LogicalKeyboardKey key) {
    if (key == .keyQ || key == .keyR) {
      // The initial delay can still be pending before isTripling turns true.
      introController?.onCancelTriple();
      return;
    }
    plPlayerController.cancelLongPressTimer();
    if (key == .arrowRight && plPlayerController.longPressStatus.value) {
      unawaited(plPlayerController.setLongPressStatus(false));
    }
    if (key == .arrowLeft && plPlayerController.isSeeking.value) {
      plPlayerController.onSeekEnd();
    }
  }

  void _releaseHeldKeys() {
    for (final key in _desktopHeldKeys.values) {
      _cancelDesktopHeldKey(key);
    }
    _desktopHeldKeys.clear();
  }

  @override
  void dispose() {
    _releaseHeldKeys();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final desktop = PlatformUtils.isDesktop;

    KeyEventResult onKeyEvent(FocusNode node, KeyEvent event) {
      final binding = desktop ? DesktopShortcut.playbackBinding(event) : null;
      final key = binding?.key ?? event.logicalKey;
      if (desktop) {
        final held = event is KeyUpEvent
            ? _desktopHeldKeys.remove(event.physicalKey)
            : null;
        if (binding == null ||
            (held != null && held != key) ||
            !isDesktopShortcutRouteCurrent(context) ||
            isEditingDesktopText ||
            _isUsingSlider()) {
          if (held != null) _cancelDesktopHeldKey(held);
          if (event is KeyDownEvent ||
              DesktopShortcutChord.isModifierKey(event.logicalKey)) {
            _releaseHeldKeys();
          }
          return KeyEventResult.ignored;
        }
        if (event is KeyUpEvent && held == null && _holdKeys.contains(key)) {
          return KeyEventResult.ignored;
        }
      }
      final handled = _handleKey(event, context, key, binding: binding);
      if (desktop &&
          handled &&
          event is KeyDownEvent &&
          _holdKeys.contains(key)) {
        _desktopHeldKeys[event.physicalKey] = key;
      }
      return handled || (!desktop && PlayerFocus._shouldHandle(key))
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    }

    return desktop
        ? DesktopShortcutScope(
            page: plPlayerController.isLive ? .livePlayback : .playback,
            onRefresh: widget.onRefresh,
            child: FocusScope(
              autofocus: true,
              onFocusChange: (focused) {
                if (!focused) _releaseHeldKeys();
              },
              onKeyEvent: onKeyEvent,
              child: widget.child,
            ),
          )
        : Focus(autofocus: true, onKeyEvent: onKeyEvent, child: widget.child);
  }

  bool get isFullScreen => plPlayerController.isFullScreen.value;
  bool get hasPlayer => plPlayerController.videoPlayerController != null;

  void _setVolume({required bool isIncrease}) {
    final volume = isIncrease
        ? math.min(
            plPlayerController.maxVolume,
            plPlayerController.volume.value + 0.1,
          )
        : math.max(0.0, plPlayerController.volume.value - 0.1);
    plPlayerController.setVolume(volume);
  }

  void _stepPlaybackSpeed({required bool isIncrease}) {
    final speed = plPlayerController.playbackSpeed;
    final speedList = plPlayerController.speedList;
    final newSpeed = isIncrease
        ? speedList.where((e) => e > speed).minOrNull
        : speedList.where((e) => e < speed).maxOrNull;
    if (newSpeed != null) {
      if (PlatformUtils.isDesktop) {
        _setPlaybackSpeed(newSpeed);
      } else {
        plPlayerController.setPlaybackSpeed(newSpeed);
      }
    }
    SmartDialog.showToast(
      Get.context!.l10n.playerSpeedActive('${newSpeed ?? speed}'),
    );
  }

  void _updateVolume(KeyEvent event, {required bool isIncrease}) {
    if (event is KeyDownEvent) {
      if (hasPlayer) {
        _setVolume(isIncrease: isIncrease);
        plPlayerController
          ..longPressTimer?.cancel()
          ..longPressTimer = Timer.periodic(
            const Duration(milliseconds: 150),
            (_) => _setVolume(isIncrease: isIncrease),
          );
      }
    } else if (event is KeyUpEvent) {
      plPlayerController.cancelLongPressTimer();
    }
  }

  void _setPlaybackSpeed(double speed) {
    unawaited(plPlayerController.setPlaybackSpeedFromUser(speed));
  }

  void _toggleSubtitles(VideoDetailController detail) {
    if (detail.subtitles.isEmpty) return;
    final active = detail.vttSubtitlesIndex.value;
    final cid = detail.cid.value;
    if (active > 0) {
      _lastSubtitle[detail] = (cid: cid, index: active);
      unawaited(detail.setSubtitle(0));
    } else {
      final previous = _lastSubtitle[detail];
      final index = previous != null && previous.cid == cid
          ? previous.index
          : 1;
      unawaited(detail.setSubtitle(index.clamp(1, detail.subtitles.length)));
    }
  }

  bool _handleKey(
    KeyEvent event,
    BuildContext context,
    LogicalKeyboardKey key, {
    DesktopShortcut? binding,
  }) {
    final isKeyQ = key == LogicalKeyboardKey.keyQ;
    if (isKeyQ || key == LogicalKeyboardKey.keyR) {
      if (binding == null && HardwareKeyboard.instance.isMetaPressed) {
        return false;
      }
      if (event is KeyDownEvent) {
        if (plPlayerController.isLive) {
          widget.onRefresh?.call();
        } else {
          introController?.onStartTriple();
        }
      } else if (event is KeyUpEvent && !plPlayerController.isLive) {
        introController?.onCancelTriple(isKeyQ);
      }
      return true;
    } else if (event is KeyDownEvent) {
      if (introController?.isTripling ?? false) {
        introController!.onCancelTriple();
      }
    }

    final isArrowUp = key == LogicalKeyboardKey.arrowUp;
    if (isArrowUp || key == LogicalKeyboardKey.arrowDown) {
      _updateVolume(event, isIncrease: isArrowUp);
      return true;
    }

    if (key == .arrowLeft) {
      if (!plPlayerController.isLive) {
        if (event is KeyDownEvent) {
          if (hasPlayer) {
            plPlayerController
              ..hidePreviewIfNeeded()
              ..seekPosition.value = plPlayerController.position.value
              ..longPressTimer?.cancel()
              ..longPressTimer = Timer.periodic(
                const Duration(milliseconds: 200),
                plPlayerController.multiBackwardStart,
              );
          }
        } else if (event is KeyUpEvent) {
          plPlayerController.cancelLongPressTimer();
          if (hasPlayer) {
            plPlayerController.multiBackwardEnd();
          }
        }
      }
      return true;
    }

    if (key == LogicalKeyboardKey.arrowRight) {
      if (!plPlayerController.isLive) {
        if (event is KeyDownEvent) {
          if (hasPlayer && !plPlayerController.longPressStatus.value) {
            plPlayerController
              ..longPressTimer?.cancel()
              ..longPressTimer = Timer(
                const Duration(milliseconds: 200),
                () => plPlayerController
                  ..cancelLongPressTimer()
                  ..setLongPressStatus(true),
              );
          }
        } else if (event is KeyUpEvent) {
          plPlayerController.cancelLongPressTimer();
          if (hasPlayer) {
            if (plPlayerController.longPressStatus.value) {
              plPlayerController.setLongPressStatus(false);
            } else {
              plPlayerController.onForward(
                plPlayerController.fastForBackwardDuration,
              );
            }
          }
        }
      }
      return true;
    }

    if (event is KeyDownEvent) {
      final isDigit1 = key == LogicalKeyboardKey.digit1;
      if (isDigit1 || key == LogicalKeyboardKey.digit2) {
        if ((binding != null || HardwareKeyboard.instance.isShiftPressed) &&
            hasPlayer) {
          final speed = isDigit1 ? 1.0 : 2.0;
          if (speed != plPlayerController.playbackSpeed) {
            _setPlaybackSpeed(speed);
          }
          SmartDialog.showToast(
            Get.context!.l10n.playerSpeedActive(speed.toString()),
          );
        }
        return true;
      }

      switch (key) {
        case LogicalKeyboardKey.space:
          if (plPlayerController.isLive || (widget.canPlay?.call() ?? true)) {
            if (hasPlayer) {
              unawaited(plPlayerController.onDoubleTapCenter());
            }
          }
          return true;

        case LogicalKeyboardKey.keyF:
          final isFullScreen = this.isFullScreen;
          if (isFullScreen && plPlayerController.controlsLock.value) {
            plPlayerController
              ..controlsLock.value = false
              ..showControls.value = false;
          }
          plPlayerController.triggerFullScreen(
            status: !isFullScreen,
            inAppFullScreen: binding == null
                ? HardwareKeyboard.instance.isShiftPressed
                : binding == .fullscreenInWindow,
          );
          return true;

        case LogicalKeyboardKey.keyD:
          final newVal = !plPlayerController.enableShowDanmakuAdaptive.value;
          plPlayerController.enableShowDanmakuAdaptive.value = newVal;
          if (!plPlayerController.tempPlayerConf) {
            GStorage.setting.put(
              plPlayerController.isLive
                  ? SettingBoxKey.enableShowLiveDanmaku
                  : SettingBoxKey.enableShowDanmaku,
              newVal,
            );
          }
          return true;

        case LogicalKeyboardKey.keyP:
          if (PlatformUtils.isDesktop && hasPlayer) {
            unawaited(toggleDesktopPlaybackPip(plPlayerController));
          }
          return true;

        case LogicalKeyboardKey.keyM:
          if (hasPlayer) {
            if (PlatformUtils.isDesktop) {
              toggleDesktopPlaybackMute(
                context,
                plPlayerController,
                showToast: true,
              );
              return true;
            }
            final isMuted = !plPlayerController.isMuted;
            plPlayerController.setVolumeCapped(
              plPlayerController.videoPlayerController,
              isMuted ? 0 : plPlayerController.volume.value,
            );
            plPlayerController.isMuted = isMuted;
            SmartDialog.showToast(
              isMuted
                  ? Get.context!.l10n.playerMuted
                  : Get.context!.l10n.playerUnmuted,
            );
          }
          return true;

        case LogicalKeyboardKey.keyS:
          if (hasPlayer && (isFullScreen || PlatformUtils.isDesktop)) {
            plPlayerController.takeScreenshot();
          }
          return true;

        case LogicalKeyboardKey.keyL:
          if (isFullScreen || plPlayerController.isDesktopPip) {
            plPlayerController.onLockControl(
              !plPlayerController.controlsLock.value,
            );
          }
          return true;

        case LogicalKeyboardKey.enter:
          if (widget.onSkipSegment?.call() ?? false) {
            return true;
          }
          if (PlatformUtils.isDesktop &&
              (widget.onFocusDanmaku?.call() ?? false)) {
            return true;
          }
          widget.onSendDanmaku();
          return true;
      }

      if (!plPlayerController.isLive) {
        switch (key) {
          case LogicalKeyboardKey.keyC:
            if (introController?.videoDetailCtr case final detail?
                when PlatformUtils.isDesktop) {
              _toggleSubtitles(detail);
              return true;
            }
            return false;

          case LogicalKeyboardKey.keyW:
            if (binding == null && HardwareKeyboard.instance.isMetaPressed) {
              return false;
            }
            introController?.actionCoinVideo();
            return true;

          case LogicalKeyboardKey.keyE:
            introController?.actionFavVideo(isQuick: true);
            return true;

          case LogicalKeyboardKey.keyT:
            if (PlatformUtils.isDesktop) {
              if (!isFullScreen && !plPlayerController.isDesktopPip) {
                widget.onToggleWideMode?.call();
              }
              return true;
            }
            introController?.viewLater();
            return true;

          case LogicalKeyboardKey.keyV:
            introController?.viewLater();
            return true;

          case LogicalKeyboardKey.keyG:
            if (introController case final UgcIntroController ugcCtr) {
              ugcCtr.actionRelationMod(Get.context!);
            }
            return true;

          case LogicalKeyboardKey.bracketLeft:
            if (binding == .slowDown) {
              if (hasPlayer && !plPlayerController.longPressStatus.value) {
                _stepPlaybackSpeed(isIncrease: false);
              }
              return true;
            }
            if (introController case final introController?) {
              if (!introController.prevPlay()) {
                SmartDialog.showToast(
                  Get.context!.l10n.playerAlreadyFirstEpisode,
                );
              }
            }
            return true;

          case LogicalKeyboardKey.bracketRight:
            if (binding == .speedUp) {
              if (hasPlayer && !plPlayerController.longPressStatus.value) {
                _stepPlaybackSpeed(isIncrease: true);
              }
              return true;
            }
            if (introController case final introController?) {
              if (!introController.nextPlay()) {
                SmartDialog.showToast(
                  Get.context!.l10n.playerAlreadyLastEpisode,
                );
              }
            }
            return true;

          case LogicalKeyboardKey.comma || LogicalKeyboardKey.period:
            if (hasPlayer && !plPlayerController.longPressStatus.value) {
              final forward = key == LogicalKeyboardKey.period;
              if (PlatformUtils.isDesktop) {
                unawaited(
                  stepDesktopPlaybackFrame(
                    plPlayerController,
                    forward: forward,
                  ),
                );
              } else {
                _stepPlaybackSpeed(isIncrease: forward);
              }
            }
            return true;
        }
      }
    }

    return false;
  }
}
