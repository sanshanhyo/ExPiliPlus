import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/utils/accounts.dart';

import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models_new/follow/list.dart';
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

  Widget page(Widget child) => MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: SingleChildScrollView(
        child: SizedBox(
          width: 320,
          child: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
            child: child,
          ),
        ),
      ),
    ),
  );

  testWidgets(
    'Rows use list direction and hide other owners’ relationship state',
    (tester) async {
      final user = FollowItemModel(
        mid: 122,
        uname: '很长的用户昵称' * 5,
        sign: '有一段真实简介' * 4,
        attribute: 2,
      );
      for (final (owner, fan, attribute, label) in [
        (true, false, 2, '已关注'),
        (true, true, 2, '回关'),
        (true, true, 6, '互关'),
        (true, false, -1, '关注'),
        (false, true, 6, ''),
        (false, false, 2, ''),
      ]) {
        user.attribute = attribute;
        await tester.pumpWidget(
          page(MobileRelationItem(item: user, isOwner: owner, isFan: fan)),
        );
        expect(find.text(user.sign!), findsOneWidget);
        expect(find.byType(TextButton), owner ? findsOneWidget : findsNothing);
        if (owner) expect(find.text(label), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'Priority opens menu without changing relationship; only owner sees removal',
    (tester) async {
      final user = FollowItemModel.fromJson({
        'mid': 122,
        'uname': '拾光',
        'special': 1,
        'attribute': 6,
      });
      var triggered = false;
      await tester.pumpWidget(
        page(
          MobileRelationItem(
            item: user,
            isFan: true,
            isOwner: true,
            onRemoveFan: () => triggered = true,
          ),
        ),
      );
      await tester.tap(find.text('特别关注'));
      await tester.pumpAndSettle();
      expect(triggered, isFalse);
      expect(user.attribute, 6);
      expect(find.text('移除特别关注'), findsOneWidget);
      expect(find.text('取消关注'), findsOneWidget);
      expect(find.text('移除粉丝'), findsOneWidget);
      await tester.tap(find.text('移除粉丝'));
      await tester.pumpAndSettle();
      expect(triggered, isTrue);
      await tester.pumpWidget(
        page(
          MobileRelationItem(
            item: user,
            isFan: true,
            isOwner: false,
            onRemoveFan: () => triggered = false,
          ),
        ),
      );
      await tester.longPress(find.text('拾光'));
      await tester.pumpAndSettle();
      expect(find.text('移除粉丝'), findsNothing);
      expect(find.text('加入黑名单'), findsNothing);
      expect(find.text('复制 UID'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Shared following shows actual total and opens full list', (
    tester,
  ) async {
    var opened = false;
    await tester.pumpWidget(
      page(
        MobileSharedFollowing(
          items: List.generate(5, (i) => FollowItemModel(mid: i + 1)),
          total: 35,
          onTap: () => opened = true,
        ),
      ),
    );
    expect(find.text('35'), findsOneWidget);
    await tester.tap(find.text('我们的共同关注'));
    expect(opened, isTrue);
    expect(tester.takeException(), isNull);
  });
}
