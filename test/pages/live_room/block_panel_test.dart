import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/live_dm_block/view.dart';
import 'package:ex_piliplus/pages/live_room/controller.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Room extends Fake implements LiveRoomController {
  @override
  int get roomId => 123;
  bool synced = false;
  @override
  void updateBlockRules(List<String> keywords, Iterable<int> uids) {
    synced = true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  String? requested;
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.video = await Hive.openBox('video', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('localCache', bytes: Uint8List(0));
    await GStorage.localCache.putAll({
      LocalCacheKey.timeStamp: DateTime.now().millisecondsSinceEpoch,
      LocalCacheKey.mixinKey: 'a' * 32,
    });
    Request();
    Request.dio.interceptors.clear();
    Request.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requested = options.queryParameters['room_id'].toString();
          handler.resolve(
            Response(
              data: {'code': 0, 'data': <String, dynamic>{}},
              requestOptions: options,
            ),
          );
        },
      ),
    );
  });
  tearDownAll(Hive.close);
  tearDown(Get.reset);
  testWidgets('desktop live block opens over playback and syncs on close', (
    tester,
  ) async {
    final room = _Room();
    await tester.pumpWidget(
      GetMaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => LiveDmBlockPage.open(context, room),
              child: const Text('block'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('block'));
    await tester.pumpAndSettle();
    expect(find.text('block'), findsOneWidget);
    expect(find.byType(DesktopSidePanelScope), findsOneWidget);
    expect(tester.getSize(find.byType(LiveDmBlockPage)).width, lessThan(800));
    expect(requested, '123');
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.byType(LiveDmBlockPage), findsNothing);
    expect(room.synced, isTrue);
  });
}
