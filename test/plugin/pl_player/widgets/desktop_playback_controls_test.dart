import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/plugin/pl_player/controller.dart';
import 'package:ex_piliplus/plugin/pl_player/widgets/desktop_playback_actions.dart';
import 'package:ex_piliplus/plugin/pl_player/widgets/desktop_playback_controls.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart' show Player;

class _PlayerDouble extends Fake implements PlPlayerController {
  final nativePlayer = _NativePlayerDouble();
  final actions = <PlPlayerExplicitAction>[];
  final holds = <Object>{};

  @override
  Player? get videoPlayerController => nativePlayer;

  @override
  bool get isLive => false;

  @override
  RxDouble volume = 0.6.obs;

  @override
  double get maxVolume => 1;

  @override
  bool isMuted = false;

  @override
  void holdDesktopControls(Object owner, bool held) {
    held ? holds.add(owner) : holds.remove(owner);
  }

  @override
  void notifyExplicitAction(PlPlayerExplicitAction action) =>
      actions.add(action);
}

class _NativePlayerDouble extends Fake implements Player {
  final commands = <List<String>>[];

  @override
  Future<void> command(List<String> args) async {
    commands.add(args);
  }
}

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: Center(child: child)),
);

void main() {
  test('playback links preserve the current part, episode and time', () {
    expect(
      desktopPlaybackLink(
        bvid: 'BV1234',
        aid: 5,
        part: 3,
        position: const Duration(milliseconds: 65700),
      ),
      'https://www.bilibili.com/video/BV1234?p=3&t=65.7',
    );
    expect(
      desktopPlaybackLink(bvid: 'BV1234', aid: 5, episode: 19, part: 3),
      'https://www.bilibili.com/bangumi/play/ep19',
    );
    expect(
      desktopPlaybackLink(bvid: '', aid: 5),
      'https://www.bilibili.com/video/av5',
    );
    expect(desktopPlaybackLink(bvid: '', aid: 0), isNull);
  });

  test(
    'frame keys use the existing media backend and notify sync play',
    () async {
      final player = _PlayerDouble();
      await stepDesktopPlaybackFrame(player, forward: true);
      await stepDesktopPlaybackFrame(player, forward: false);
      expect(player.nativePlayer.commands, [
        ['frame-step'],
        ['frame-back-step'],
      ]);
      expect(player.actions, [
        PlPlayerExplicitAction.playback,
        PlPlayerExplicitAction.seek,
        PlPlayerExplicitAction.playback,
        PlPlayerExplicitAction.seek,
      ]);
    },
  );

  testWidgets('fullscreen input occupies the gap between desktop controls', (
    tester,
  ) async {
    const play = ValueKey('play');
    const input = ValueKey('input');
    const options = ValueKey('options');
    for (final width in [800.0, 676.0, 550.0, 360.0]) {
      await tester.pumpWidget(
        _app(
          SizedBox(
            width: width,
            child: const DesktopPlaybackControls(
              playback: [SizedBox(key: play, width: 190, height: 32)],
              composer: SizedBox(
                key: input,
                width: double.infinity,
                height: 40,
              ),
              options: [SizedBox(key: options, width: 190, height: 32)],
              window: [SizedBox(width: 68, height: 32)],
            ),
          ),
        ),
      );
      final left = tester.getRect(find.byKey(play));
      final middle = tester.getRect(find.byKey(input));
      final right = tester.getRect(find.byKey(options));
      expect(middle.overlaps(left), isFalse);
      expect(middle.overlaps(right), isFalse);
      if (width >= 676) {
        expect(middle.center.dy, left.center.dy);
        expect(middle.center.dy, right.center.dy);
        expect(middle.left, greaterThanOrEqualTo(left.right));
        expect(middle.right, lessThanOrEqualTo(right.left));
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('narrow controls keep options in a second row', (tester) async {
    const play = ValueKey('playback');
    const options = ValueKey('options');
    const window = ValueKey('window');
    await tester.pumpWidget(
      _app(
        const SizedBox(
          width: 360,
          child: DesktopPlaybackControls(
            playback: [SizedBox(key: play, width: 130, height: 32)],
            options: [SizedBox(key: options, width: 180, height: 32)],
            window: [SizedBox(key: window, width: 130, height: 32)],
          ),
        ),
      ),
    );
    final playCenter = tester.getCenter(find.byKey(play));
    final optionsCenter = tester.getCenter(find.byKey(options));
    final windowCenter = tester.getCenter(find.byKey(window));
    expect(optionsCenter.dy, greaterThan(playCenter.dy));
    expect(windowCenter.dy, playCenter.dy);
    expect(tester.takeException(), isNull);
  });

  testWidgets('volume stays open from button to slider and releases on exit', (
    tester,
  ) async {
    final player = _PlayerDouble();
    await tester.pumpWidget(_app(DesktopPlaybackVolume(player: player)));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byTooltip('Volume')));
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsOneWidget);
    expect(player.holds, hasLength(1));

    await mouse.moveTo(tester.getCenter(find.byType(Slider)));
    await tester.pumpAndSettle(const Duration(milliseconds: 220));
    expect(find.byType(Slider), findsOneWidget);
    expect(player.holds, hasLength(1));

    await mouse.moveTo(const Offset(40, 40));
    await tester.pumpAndSettle(const Duration(milliseconds: 220));
    expect(find.byType(Slider), findsNothing);
    expect(player.holds, isEmpty);
  });
}
