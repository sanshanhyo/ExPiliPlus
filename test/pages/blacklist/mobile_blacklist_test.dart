import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/utils/accounts.dart';

import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models_new/blacklist/list.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/pages/blacklist/controller.dart';
import 'package:ex_piliplus/pages/blacklist/mobile_blacklist.dart';
import 'package:ex_piliplus/pages/follow/widgets/mobile_relation_item.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.video = await Hive.openBox('video', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('localCache', bytes: Uint8List(0));
    Request();
    Request.dio.interceptors
      ..clear()
      ..add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'code': 0,
                  'data': {'b_3': 'test', 'b_4': 'test'},
                },
              ),
            );
          },
        ),
      );
    expect(Accounts.main.isLogin, isFalse);
  });
  tearDownAll(Hive.close);

  testWidgets(
    'Local and online lists keep independent filters and confirm removal',
    (tester) async {
      tester.view
        ..physicalSize = const Size(340, 700)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = BlackListController()..isEnd = true;
      c.blackMids.addAll([321, 456]);
      c.loadingState.value = Success([
        BlackListItem(mid: 42, uname: 'First'),
        BlackListItem(mid: 43, uname: 'Second'),
      ]);
      c.total.value = 2;
      final tabs = TabController(length: 2, vsync: tester);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MobileBlacklist(
            controller: c,
            tabs: tabs,
            add: () {},
            transfer: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('UID 321'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.search_rounded));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '456');
      await tester.pumpAndSettle();
      expect(find.text('UID 321'), findsNothing);
      expect(find.text('UID 456'), findsOneWidget);
      await tester.tap(find.text('移除'));
      await tester.pumpAndSettle();
      expect(find.textContaining('456 移出黑名单'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(c.blackMids, containsAll([321, 456]));
      tabs.animateTo(1);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(MobileRelationItem), findsNWidgets(2));
      await tester.tap(find.byIcon(Icons.search_rounded));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'SeCON');
      await tester.pumpAndSettle();
      expect(find.text('First'), findsNothing);
      expect(find.text('Second'), findsOneWidget);
      await tester.tap(find.text('移除'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Second 移出黑名单'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(c.total.value, 2);
      await tester.pumpWidget(const SizedBox());
      tabs.dispose();
      expect(tester.takeException(), isNull);
    },
  );
}
