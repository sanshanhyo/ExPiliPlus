import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/api.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/account_type.dart';
import 'package:ex_piliplus/models/user/info.dart';
import 'package:ex_piliplus/pages/follow/mobile_relations.dart';
import 'package:ex_piliplus/pages/member/widget/mobile_member_shell.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final sent = <String>[];
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.userInfo = await Hive.openBox<UserInfoData>(
      'user',
      bytes: Uint8List(0),
    );
    GStorage.video = await Hive.openBox('video', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('cache', bytes: Uint8List(0));
    await GStorage.localCache.put(
      LocalCacheKey.timeStamp,
      DateTime.now().millisecondsSinceEpoch,
    );
    await GStorage.localCache.put(LocalCacheKey.mixinKey, 'test-key');
    Request();
    Request.dio.interceptors
      ..clear()
      ..add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path == '/x/frontend/finger/spi') {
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
              return;
            }
            sent.add(options.path);
            final name = switch (options.path) {
              Api.fans => 'Follower',
              Api.followSearch => 'Matched',
              _ => 'Following',
            };
            final count = options.path == Api.fans ? 14 : 2;
            final data = options.path == Api.followUpTag
                ? [
                    {'tagid': 123, 'name': 'Sample', 'count': 1},
                  ]
                : {
                    'total': count,
                    'list': [
                      for (var id = 1; id <= count; id++)
                        {'mid': id, 'uname': '$name $id', 'attribute': 2},
                    ],
                  };
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {'code': 0, 'data': data},
              ),
            );
          },
        ),
      );
    Accounts.accountMode[AccountType.main.index] = LoginAccount(
      BiliCookieJar.fromJson({'DedeUserID': '501', 'bili_jct': 'test-only'}),
      null,
      null,
    );
  });
  tearDownAll(Hive.close);
  tearDown(Get.reset);
  testWidgets(
    'Follower entry, local search, swiping and inline remote search',
    (tester) async {
      void expectCapsule() {
        final indicator =
            tester.widget<TabBar>(find.byType(TabBar)).indicator!
                as MobileProfileIndicator;
        expect(indicator.pin.value, 1.0);
      }

      Get.testMode = true;
      tester.view
        ..physicalSize = const Size(360, 780)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        const GetMaterialApp(
          locale: Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MobileRelationsPage(fansFirst: true),
        ),
      );
      await tester.pumpAndSettle();
      expectCapsule();
      expect(find.text('Follower 1'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.search_rounded));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '2');
      await tester.pumpAndSettle();
      expect(find.text('Follower 1'), findsNothing);
      expect(find.text('Follower 2'), findsOneWidget);
      expect(sent, isNot(contains(Api.followSearch)));
      await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Follower 1'), findsOneWidget);
      expectCapsule();
      await tester.dragFrom(const Offset(180, 590), const Offset(0, -210));
      await tester.pumpAndSettle();
      expectCapsule();
      await tester.dragFrom(const Offset(80, 340), const Offset(260, 0));
      await tester.pumpAndSettle();
      expect(find.text('Following 1'), findsOneWidget);
      expectCapsule();
      expect(
        tester.getRect(find.text('最近关注')).right,
        greaterThanOrEqualTo(324),
      );
      await tester.tap(find.byIcon(Icons.search_rounded));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Matched');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(sent.where((url) => url == Api.followSearch), hasLength(1));
      expect(find.text('Matched 1'), findsOneWidget);
      expectCapsule();
      await tester.tap(find.byIcon(Icons.cancel_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Following 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
