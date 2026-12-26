import 'dart:typed_data';

import 'package:ex_piliplus/grpc/bilibili/app/listener/v1.pb.dart'
    show Author, BKArchive, DetailItem;
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/audio/audio_palette.dart';
import 'package:ex_piliplus/pages/audio/controller.dart';
import 'package:ex_piliplus/pages/audio/view.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('mock-audio', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);
  test('drag order never changes the playing track', () {
    for (var from = 0; from < 5; from++) {
      for (var to = 0; to < 5; to++) {
        for (var at = 0; at < 5; at++) {
          final tracks = [0, 1, 2, 3, 4];
          final current = reorderAudioQueue(tracks, at, from, to);
          expect(tracks[current], at);
          expect(tracks[to], from);
        }
      }
    }
  });
  testWidgets(
    'cover backdrop honors reduced motion and stays static without a cover',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: AudioBackdrop(url: '', flow: true, child: Text('track')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('track'), findsOneWidget);
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );
  for (final size in [const Size(320, 568), const Size(600, 320)]) {
    testWidgets('audio stage, compact queue and controls fit $size', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final item = DetailItem(
        arc: BKArchive(title: '音频标题' * 30),
        owner: Author(name: '创作者' * 24),
      );
      final audio = AudioController()
        ..itemType = 3
        ..playlist = [item, DetailItem(arc: BKArchive(title: '下一首'))]
        ..index = 0
        ..animController = AnimationController(
          vsync: tester,
          duration: const Duration(milliseconds: 200),
        );
      audio.audioItem.value = item;
      audio.mobileReady.value = true;
      audio.duration.value = 180;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: const TextScaler.linear(1.5),
              disableAnimations: true,
            ),
            child: MobileAudioPlayer(
              controller: audio,
              actions: (_) => const SizedBox.shrink(),
              onMore: () {},
              onSettings: () {},
              onSeek: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byType(Slider), findsNWidgets(2));
      await tester.tap(find.byIcon(Icons.format_list_bulleted_rounded));
      await tester.pumpAndSettle();
      expect(find.byType(ReorderableListView), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byIcon(Icons.queue_music_rounded));
      await tester.pumpAndSettle();
      expect(find.byType(ReorderableListView), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      audio.animController.dispose();
    });
  }
}
