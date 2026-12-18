import 'dart:async';

import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models_new/video/video_detail/data.dart';
import 'package:ex_piliplus/pages/common/common_intro_controller.dart';
import 'package:ex_piliplus/pages/video/controller.dart';
import 'package:ex_piliplus/pages/video/widgets/desktop_mini_player.dart';
import 'package:ex_piliplus/pages/video/widgets/desktop_mini_player_session.dart';
import 'package:ex_piliplus/plugin/pl_player/controller.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

class _SettingsBox extends Fake implements Box<dynamic> {
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => defaultValue;
}

class _Player extends Fake implements PlPlayerController {
  @override
  final position = 11.obs;

  @override
  final duration = 80.obs;

  @override
  final onlyPlayAudio = false.obs;

  @override
  bool get isMuted => false;

  @override
  VideoController? get videoController => null;

  @override
  Player? get videoPlayerController => null;
}

class _Video extends Fake implements VideoDetailController {
  @override
  final args = <String, dynamic>{'heroTag': 'original', 'cid': 121};

  @override
  final plPlayerController = _Player();

  @override
  final videoState = false.obs;
}

class _Intro extends Fake implements CommonIntroController {
  @override
  final videoDetail = VideoDetailData(title: 'Original video').obs;
}

class _BrowsingState extends StatefulWidget {
  const _BrowsingState({required this.scroll});

  final ScrollController scroll;

  @override
  State<_BrowsingState> createState() => _BrowsingStateState();
}

class _BrowsingStateState extends State<_BrowsingState> {
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const TextField(
        key: ValueKey('background search'),
        decoration: InputDecoration(hintText: 'Search'),
      ),
      actions: [
        TextButton(
          onPressed: () => unawaited(
            showDesktopSidePanel(
              context,
              routeName: '/testMiniPanel',
              builder: (_) => const Scaffold(body: Text('History content')),
            ),
          ),
          child: const Text('Open history panel'),
        ),
      ],
    ),
    body: ListView.builder(
      controller: widget.scroll,
      itemExtent: 64,
      itemCount: 40,
      itemBuilder: (_, index) => Text('Feed item $index'),
    ),
  );
}

Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 380));
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GStorage.setting = _SettingsBox());
  tearDown(Get.reset);

  test('dragging and resizing keep the mini player in the available space', () {
    const window = Size(1450, 800);
    const initial = DesktopMiniPlayerPlacement();
    final initialBounds = initial.bounds(window, rightInset: 0);
    expect(initialBounds.right, 1438);
    expect(initialBounds.bottom, 788);

    final moved = initial
        .move(
          const Offset(-1800, -1000),
          window,
          rightInset: desktopSidePanelWidth,
        )
        .resize(1200);
    final movedBounds = moved.bounds(window, rightInset: desktopSidePanelWidth);
    expect(movedBounds.left, 76);
    expect(movedBounds.top, 12);
    expect(movedBounds.width, 560);
    expect(movedBounds.right, lessThan(window.width - desktopSidePanelWidth));

    final narrow = initial.bounds(
      const Size(600, 400),
      rightInset: desktopSidePanelWidth,
    );
    expect(narrow.right, 198);
    expect(narrow.width, 122);
    expect(
      initial.bounds(const Size(500, 400), rightInset: desktopSidePanelWidth),
      Rect.zero,
    );
    expect(initial.bounds(window, rightInset: 0), initialBounds);
  });

  test(
    'closing before the source detaches releases once, after route disposal',
    () {
      final coordinator = DesktopMiniPlayerCoordinator();
      addTearDown(coordinator.dispose);
      var detached = 0;
      var released = 0;
      final session = DesktopMiniPlayerSession(
        video: _Video(),
        intro: _Intro(),
        reply: null,
        detachPageListeners: () => detached++,
        release: () => released++,
      );
      expect(coordinator.begin(session), isTrue);
      expect(coordinator.begin(session), isFalse);
      expect(coordinator.visibleSession, isNull);
      expect(coordinator.owns(session.player), isTrue);

      PlPlayerController.closeDesktopMiniPlayer!.call();
      expect(coordinator.owns(session.player), isFalse);
      expect(detached, 1);
      expect(released, 0);
      coordinator.sourceDisposed(session);
      expect(released, 1);
      expect(coordinator.visibleSession, isNull);
      expect(PlPlayerController.closeDesktopMiniPlayer, isNull);
    },
  );

  testWidgets(
    'mini player avoids panels and Escape follows the focused widget',
    (
      tester,
    ) async {
      final coordinator = DesktopMiniPlayerCoordinator.instance;
      addTearDown(coordinator.close);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      final video = _Video();
      var detached = 0;
      var released = 0;
      var rootEscapes = 0;
      DesktopMiniPlayerSession? reclaimed;
      final session = DesktopMiniPlayerSession(
        video: video,
        intro: _Intro(),
        reply: null,
        detachPageListeners: () => detached++,
        release: () => released++,
      );
      KeyEventResult dispatchFromApp(KeyEvent event) {
        if (event is! KeyDownEvent ||
            event.logicalKey != LogicalKeyboardKey.escape ||
            DesktopMiniPlayerHost.canReceiveEscape(
              hasModalOverlay: Get.routing.route is PopupRoute<dynamic>,
            )) {
          return KeyEventResult.ignored;
        }
        rootEscapes++;
        final navigator = Get.key.currentState;
        if (navigator?.canPop() ?? false) navigator!.pop();
        return KeyEventResult.handled;
      }

      FocusManager.instance.addEarlyKeyEventHandler(dispatchFromApp);
      addTearDown(
        () => FocusManager.instance.removeEarlyKeyEventHandler(dispatchFromApp),
      );
      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          builder: (_, child) => DesktopMiniPlayerHost(child: child!),
          home: _BrowsingState(scroll: scroll),
          getPages: [
            GetPage(
              name: '/videoV',
              page: () {
                reclaimed = coordinator.claim(Get.arguments);
                return const Scaffold(body: Text('Restored full video'));
              },
            ),
          ],
        ),
      );
      final originalState = tester.state(find.byType(_BrowsingState));
      scroll.jumpTo(256);

      coordinator
        ..begin(session)
        ..sourceDisposed(session);
      await _frames(tester);
      expect(find.text('Original video'), findsOneWidget);
      expect(tester.state(find.byType(_BrowsingState)), same(originalState));
      expect(scroll.offset, 256);
      expect(coordinator.claim(video.args), isNull);

      final widget = find.byKey(ObjectKey(session));
      final before = tester.getRect(widget);
      await tester.tap(find.text('Open history panel'));
      await _frames(tester);
      expect(find.text('History content'), findsOneWidget);
      expect(tester.getRect(widget).right, lessThan(before.right - 300));
      expect(scroll.offset, 256);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _frames(tester);
      expect(tester.getRect(widget), before);
      expect(rootEscapes, 1);
      expect(reclaimed, isNull);

      await tester.tap(find.byKey(const ValueKey('background search')));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _frames(tester);
      expect(rootEscapes, 2);
      expect(reclaimed, isNull);

      await tester.tapAt(Offset(before.center.dx, before.top + 80));
      await _frames(tester);
      expect(
        DesktopMiniPlayerHost.canReceiveEscape(hasModalOverlay: false),
        isTrue,
      );
      expect(
        DesktopMiniPlayerHost.canReceiveEscape(hasModalOverlay: true),
        isFalse,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _frames(tester);
      expect(find.text('Restored full video'), findsOneWidget);
      expect(rootEscapes, 2);
      expect(reclaimed, same(session));
      expect(reclaimed!.player, same(video.plPlayerController));
      expect(reclaimed!.player.position.value, 11);
      expect(detached, 1);
      expect(released, 0);
      expect(coordinator.visibleSession, isNull);
      expect(PlPlayerController.closeDesktopMiniPlayer, isNull);
    },
  );
}
