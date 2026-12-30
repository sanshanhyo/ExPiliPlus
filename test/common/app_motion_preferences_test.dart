import 'dart:async';

import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/glass_motion.dart';
import 'package:yuri/common/widgets/image/image_save.dart';
import 'package:yuri/common/widgets/visual_effects.dart';
import 'package:yuri/main.dart' show MyApp;
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Settings extends Fake implements Box<dynamic> {
  final events = StreamController<BoxEvent>.broadcast(sync: true);
  final backing = <dynamic, dynamic>{};
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      backing[key] ?? defaultValue;
  @override
  Stream<BoxEvent> watch({dynamic key}) => events.stream;

  void update(String key, bool value) {
    backing[key] = value;
    events.add(BoxEvent(key, value, false));
  }
}

void main() {
  final settings = _Settings();
  setUpAll(() => GStorage.setting = settings);
  tearDownAll(settings.events.close);
  setUp(settings.backing.clear);

  for (final scale in [1.0, 1.25]) {
    testWidgets('app and system motion preferences survive UI scale $scale', (
      tester,
    ) async {
      settings.backing[SettingBoxKey.uiScale] = scale;
      Widget viewport(bool systemReduced) => MediaQuery(
        data: MediaQueryData(
          size: const Size(400, 800),
          disableAnimations: systemReduced,
        ),
        child: Builder(
          builder: (context) => MyApp.buildAppViewport(
            context,
            const GlassMotion.dots(),
            desktop: false,
          ),
        ),
      );
      final loader = find.byType(GlassMotion);
      void expectMotion(bool reduced) {
        final context = tester.element(loader);
        expect(MediaQuery.sizeOf(context), const Size(400, 800) / scale);
        expect(MediaQuery.disableAnimationsOf(context), reduced);
        expect(VisualEffects.of(context).reduced, reduced);
        expect(tester.binding.transientCallbackCount, reduced ? 0 : 1);
      }

      await tester.pumpWidget(viewport(false));
      expectMotion(false);
      settings.update(SettingBoxKey.mobileReduceMotion, true);
      await tester.pump();
      expectMotion(true);
      settings.update(SettingBoxKey.mobileReduceMotion, false);
      await tester.pump();
      expectMotion(false);
      await tester.pumpWidget(viewport(true));
      expectMotion(true);
    });
  }

  test(
    'long-press previews fit the available height and preserve poster aspect',
    () {
      for (final size in [const Size(390, 844), const Size(720, 320)]) {
        const padding = EdgeInsets.only(top: 16);
        for (final ratio in [Style.aspectRatio16x9, Style.aspectRatio3x4]) {
          final width = previewCoverWidth(size, padding, ratio);
          expect(width + 2 * Style.safeSpace, lessThanOrEqualTo(size.width));
          expect(
            width / ratio + padding.vertical + 56,
            lessThanOrEqualTo(size.height),
          );
          expect(width, greaterThanOrEqualTo(164));
        }
      }
    },
  );
}
