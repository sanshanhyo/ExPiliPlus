import 'dart:io' show Platform;

import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/common/common_intro_controller.dart';
import 'package:ex_piliplus/pages/video/widgets/player_focus.dart';
import 'package:ex_piliplus/plugin/pl_player/controller.dart';
import 'package:ex_piliplus/utils/desktop_shortcuts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class _PlayerDouble extends Fake implements PlPlayerController {
  final fullscreenRequests = <bool>[];

  @override
  bool get isLive => false;

  @override
  RxBool isFullScreen = false.obs;

  @override
  bool get isDesktopPip => false;

  @override
  Future<void> triggerFullScreen({
    bool status = true,
    bool inAppFullScreen = false,
    DeviceOrientation? orientation,
    bool isManualFS = true,
  }) async {
    fullscreenRequests.add(inAppFullScreen);
  }
}

class _IntroDouble extends Fake implements CommonIntroController {
  int tripleStarts = 0;
  final tripleReleases = <bool>[];
  int previousEpisodes = 0;

  @override
  bool get isTripling => false;

  @override
  void onStartTriple() => tripleStarts++;

  @override
  void onCancelTriple([bool isTapUp = false]) => tripleReleases.add(isTapUp);

  @override
  bool prevPlay() {
    previousEpisodes++;
    return true;
  }
}

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

void main() {
  testWidgets(
    'platform refresh reloads video once without triggering triple or interrupting input',
    (tester) async {
      final intro = _IntroDouble();
      var refreshes = 0;
      final command = Platform.isMacOS
          ? LogicalKeyboardKey.metaLeft
          : LogicalKeyboardKey.controlLeft;
      await tester.pumpWidget(
        _app(
          PlayerFocus(
            plPlayerController: _PlayerDouble(),
            introController: intro,
            onSendDanmaku: () {},
            onRefresh: () => refreshes++,
            child: const TextField(),
          ),
        ),
      );
      await tester.pump();
      await tester.sendKeyDownEvent(command);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyR);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.keyR);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyR);
      await tester.sendKeyUpEvent(command);
      await tester.pump();
      expect(refreshes, 1);
      expect(intro.tripleStarts, 0);
      await tester.showKeyboard(find.byType(TextField));
      await tester.sendKeyDownEvent(command);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
      await tester.sendKeyUpEvent(command);
      await tester.pump();
      expect(refreshes, 1);
      expect(intro.tripleStarts, 0);
    },
  );

  testWidgets('theater mode shortcut stays out of text entry', (tester) async {
    var wideToggles = 0;
    final player = _PlayerDouble();
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      _app(
        PlayerFocus(
          plPlayerController: player,
          onSendDanmaku: () {},
          onToggleWideMode: () => wideToggles++,
          child: TextField(focusNode: focus),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
    expect(wideToggles, 1);

    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(focus.hasFocus, isTrue);
    expect(wideToggles, 1);

    focus.unfocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
    expect(wideToggles, 2);
  });

  testWidgets('Enter prioritizes skipping and then focuses inline danmaku', (
    tester,
  ) async {
    var canSkip = true;
    var focusGained = 0;
    var openedComposer = 0;
    await tester.pumpWidget(
      _app(
        PlayerFocus(
          plPlayerController: _PlayerDouble(),
          onSendDanmaku: () => openedComposer++,
          onSkipSegment: () => canSkip,
          onFocusDanmaku: () {
            focusGained++;
            return true;
          },
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(focusGained, 0);
    canSkip = false;
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(focusGained, 1);
    expect(openedComposer, 0);
  });

  testWidgets('system Q chords pass through and plain Q keeps its binding', (
    tester,
  ) async {
    final intro = _IntroDouble();
    var forwardedQ = 0;
    await tester.pumpWidget(
      _app(
        Focus(
          canRequestFocus: false,
          onKeyEvent: (_, event) {
            if (event is KeyDownEvent && event.logicalKey == .keyQ) {
              forwardedQ++;
            }
            return KeyEventResult.ignored;
          },
          child: PlayerFocus(
            plPlayerController: _PlayerDouble(),
            introController: intro,
            onSendDanmaku: () {},
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
    await tester.pump();

    for (final modifier in [
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.shiftLeft,
    ]) {
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
      await tester.sendKeyUpEvent(modifier);
    }
    expect(forwardedQ, 4);
    expect(intro.tripleStarts, 0);
    expect(intro.tripleReleases, isEmpty);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    expect(forwardedQ, 4);
    expect(intro.tripleStarts, 1);
    expect(intro.tripleReleases, [true]);
  });

  testWidgets('adding Command cancels a pending plain Q action', (
    tester,
  ) async {
    final intro = _IntroDouble();
    await tester.pumpWidget(
      _app(
        PlayerFocus(
          plPlayerController: _PlayerDouble(),
          introController: intro,
          onSendDanmaku: () {},
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyQ);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyQ);

    expect(intro.tripleStarts, 1);
    expect(intro.tripleReleases, [false]);
  });

  testWidgets('Shift retains fullscreen and episode modifier bindings', (
    tester,
  ) async {
    final player = _PlayerDouble();
    final intro = _IntroDouble();
    await tester.pumpWidget(
      _app(
        PlayerFocus(
          plPlayerController: player,
          introController: intro,
          onSendDanmaku: () {},
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyEvent(
      LogicalKeyboardKey.bracketLeft,
      character: '{',
      physicalKey: PhysicalKeyboardKey.bracketLeft,
    );
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);

    expect(player.fullscreenRequests, [true]);
    expect(intro.previousEpisodes, 1);
  });

  testWidgets('rebound player actions keep their original playback semantics', (
    tester,
  ) async {
    final player = _PlayerDouble();
    final intro = _IntroDouble();
    addTearDown(() => DesktopShortcutBindings.attachToStore(null));
    await DesktopShortcutBindings.assign(
      .fullscreenInWindow,
      const DesktopShortcutChord(.keyI),
    );
    await DesktopShortcutBindings.assign(
      .previousEpisode,
      const DesktopShortcutChord(.keyJ),
    );
    await DesktopShortcutBindings.assign(
      .like,
      const DesktopShortcutChord(.keyU),
    );
    await tester.pumpWidget(
      _app(
        PlayerFocus(
          plPlayerController: player,
          introController: intro,
          onSendDanmaku: () {},
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyU);
    expect(player.fullscreenRequests, [true]);
    expect(intro.previousEpisodes, 1);
    expect(intro.tripleStarts, 1);
    expect(intro.tripleReleases, [true]);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyU);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyU);
    expect(intro.tripleStarts, 2);
    expect(intro.tripleReleases, [true, false]);
  });
}
