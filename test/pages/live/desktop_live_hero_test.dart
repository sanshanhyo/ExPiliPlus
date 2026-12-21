import 'dart:typed_data';

import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models_new/live/live_feed_index/card_data_list_item.dart';
import 'package:ex_piliplus/pages/live/widgets/desktop_live_hero.dart';
import 'package:ex_piliplus/pages/live/desktop_live_preview.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.video = await Hive.openBox('video', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);
  testWidgets(
    'one preview survives room cycling and tracks viewport and tab visibility',
    (tester) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      final visible = ValueNotifier(true);
      addTearDown(visible.dispose);
      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              controller: scroll,
              child: Column(
                children: [
                  ValueListenableBuilder<bool>(
                    valueListenable: visible,
                    builder: (context, on, _) => TickerMode(
                      enabled: on,
                      child: DesktopLiveHero(
                        scrollController: scroll,
                        rooms: const [
                          CardLiveItem(roomid: 1, title: '甲'),
                          CardLiveItem(roomid: 2, title: '乙'),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 1600),
                ],
              ),
            ),
          ),
        ),
      );
      DesktopLivePreview preview() =>
          tester.widget<DesktopLivePreview>(find.byType(DesktopLivePreview));
      expect(preview().roomId, 1);
      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pump();
      expect(preview().roomId, 2);
      visible.value = false;
      await tester.pump();
      expect(preview().visible, isFalse);
      visible.value = true;
      await tester.pump();
      expect(preview().visible, isTrue);
      // At 360px scroll offset, only the wide banner remains in view.
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 700);
      await tester.pump();
      scroll.jumpTo(360);
      await tester.pump();
      expect(preview().visible, isTrue);
      tester.view.physicalSize = const Size(740, 700);
      await tester.pump();
      await tester.pump();
      expect(scroll.offset, 360);
      expect(preview().visible, isFalse);
      tester.view.physicalSize = const Size(1280, 700);
      await tester.pump();
      await tester.pump();
      expect(preview().visible, isTrue);
      scroll.jumpTo(450);
      await tester.pump();
      expect(preview().visible, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    },
  );
}
