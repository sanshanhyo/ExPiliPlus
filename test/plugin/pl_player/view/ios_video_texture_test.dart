import 'dart:async';

import 'package:ex_piliplus/plugin/pl_player/view/ios_video_texture.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

void main() {
  late _FakePlayer player;
  late _FakeVideoController controller;

  setUp(() {
    player = _FakePlayer();
    controller = _FakeVideoController(player);
  });

  tearDown(() async {
    await player.sizes.close();
    controller.id.dispose();
    controller.rect.dispose();
  });

  Future<void> pumpVideo(
    WidgetTester tester, {
    bool initialSource = true,
    bool audioOnly = false,
    _FakeVideoController? videoController,
  }) => tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(devicePixelRatio: 2),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: IosVideoTexture(
            controller: videoController ?? controller,
            isInitialSource: initialSource,
            audioOnly: audioOnly,
          ),
        ),
      ),
    ),
  );

  testWidgets('first native rect renders before any Dart size event', (
    tester,
  ) async {
    controller.id.value = 7;
    await pumpVideo(tester);
    expect(find.byType(Texture), findsNothing);

    controller.rect.value = const Rect.fromLTWH(0, 0, 1280, 720);
    await tester.pump();

    expect(player.state.width, 0);
    expect(find.byType(Texture), findsOneWidget);
    expect(tester.widget<Texture>(find.byType(Texture)).textureId, 7);
    expect(tester.getSize(find.byType(Texture)), const Size(640, 360));
  });

  testWidgets('initial native rect already exists when the widget mounts', (
    tester,
  ) async {
    controller.id.value = 7;
    controller.rect.value = const Rect.fromLTWH(0, 0, 1280, 720);
    await pumpVideo(tester);
    expect(player.state.width, 0);
    expect(find.byType(Texture), findsOneWidget);
  });

  testWidgets('missing id and zero or one-pixel placeholders stay hidden', (
    tester,
  ) async {
    await pumpVideo(tester);
    controller.rect.value = const Rect.fromLTWH(0, 0, 1280, 720);
    await tester.pump();
    expect(find.byType(Texture), findsNothing);

    controller.id.value = -1;
    await tester.pump();
    expect(find.byType(Texture), findsNothing);
    controller.id.value = 7;
    for (final rect in [Rect.zero, const Rect.fromLTWH(0, 0, 1, 1)]) {
      controller.rect.value = rect;
      await tester.pump();
      expect(find.byType(Texture), findsNothing);
    }
  });

  testWidgets('audio-only mode hides the initial native rect', (tester) async {
    controller.id.value = 7;
    controller.rect.value = const Rect.fromLTWH(0, 0, 1280, 720);
    await pumpVideo(tester, audioOnly: true);
    expect(find.byType(Texture), findsNothing);

    await pumpVideo(tester, audioOnly: false);
    expect(find.byType(Texture), findsOneWidget);
    await pumpVideo(tester, audioOnly: true);
    expect(find.byType(Texture), findsNothing);
  });

  testWidgets('next source hides the previous native rect until fresh size', (
    tester,
  ) async {
    player.setSize(1280, 720);
    controller.id.value = 7;
    controller.rect.value = const Rect.fromLTWH(0, 0, 1280, 720);
    await pumpVideo(tester);
    expect(find.byType(Texture), findsOneWidget);

    player.setSize(0, 0);
    await pumpVideo(tester, initialSource: false);
    expect(find.byType(Texture), findsNothing);

    // Same-size media does not change the rect ValueNotifier.
    player.setSize(1280, 720);
    await tester.pump();
    expect(find.byType(Texture), findsOneWidget);
  });

  testWidgets('later native rect alone cannot bypass the size gate', (
    tester,
  ) async {
    controller.id.value = 7;
    await pumpVideo(tester, initialSource: false);
    controller.rect.value = const Rect.fromLTWH(0, 0, 1280, 720);
    await tester.pump();
    expect(find.byType(Texture), findsNothing);
  });

  testWidgets('controller replacement listens only to the new player', (
    tester,
  ) async {
    controller.id.value = 7;
    controller.rect.value = const Rect.fromLTWH(0, 0, 1280, 720);
    player.setSize(1280, 720);
    await pumpVideo(tester, initialSource: false);
    expect(find.byType(Texture), findsOneWidget);

    final nextPlayer = _FakePlayer();
    final nextController = _FakeVideoController(nextPlayer);
    nextController.id.value = 8;
    nextController.rect.value = const Rect.fromLTWH(0, 0, 1280, 720);
    await pumpVideo(
      tester,
      initialSource: false,
      videoController: nextController,
    );
    expect(player.sizes.hasListener, isFalse);
    expect(find.byType(Texture), findsNothing);

    player.setSize(1280, 720);
    await tester.pump();
    expect(find.byType(Texture), findsNothing);
    nextPlayer.setSize(1280, 720);
    await tester.pump();
    expect(tester.widget<Texture>(find.byType(Texture)).textureId, 8);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(nextPlayer.sizes.hasListener, isFalse);
    await nextPlayer.sizes.close();
    nextController.id.dispose();
    nextController.rect.dispose();
  });
}

class _FakePlayer implements Player {
  @override
  final PlayerState state = PlayerState();
  final sizes = StreamController<(int, int)>.broadcast(sync: true);

  @override
  late final PlayerStream stream = _FakePlayerStream(sizes.stream);

  void setSize(int width, int height) {
    state.width = width;
    state.height = height;
    sizes.add((width, height));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePlayerStream implements PlayerStream {
  _FakePlayerStream(this.size);

  @override
  final Stream<(int, int)> size;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeVideoController extends PlatformVideoController {
  _FakeVideoController(Player player)
    : super(player, const VideoControllerConfiguration());

  @override
  Future<void>? setSize({int? width, int? height}) => null;
}
