import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/pages/studio/studio_editor.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/utils/storage.dart';

void main() {
  for (final width in [460.0, 1100.0]) {
    testWidgets('player preview at $width keeps season actions conditional', (
      tester,
    ) async {
      final box = await Hive.openBox<dynamic>(
        'media-preview',
        bytes: Uint8List(0),
      );
      GStorage.setting = box;
      StudioLayout.attach(box);
      addTearDown(box.close);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 780);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: StudioEditor(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('studio-tab-player')));
      await tester.pumpAndSettle();
      Finder slot(String id) => find.byKey(ValueKey('studio-piece-$id'));
      expect(slot('prev'), findsOneWidget);
      expect(slot('next'), findsOneWidget);
      expect(slot('danmaku'), findsNothing);
      if (width < 500) {
        expect(
          tester.getCenter(slot('speed')).dy,
          greaterThan(tester.getCenter(slot('play')).dy),
        );
      }
      await tester.tap(find.text('合集'));
      await tester.pumpAndSettle();
      expect(slot('prev'), findsNothing);
      expect(slot('next'), findsNothing);
      expect(slot('play'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
