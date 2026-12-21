import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/router/desktop_page_route.dart';
import 'package:ex_piliplus/http/api.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/member/view.dart';
import 'package:ex_piliplus/pages/video/member/view.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

const _route = '/member?mid=125&from_view_aid=98';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final requests = <Map<String, dynamic>>[];
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.video = await Hive.openBox('video', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('localCache', bytes: Uint8List(0));
    Request();
    Request.dio.interceptors.clear();
    Request.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.path == Api.space) requests.add(options.queryParameters);
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'code': 0,
                'data': {
                  'mid': 125,
                  'name': 'Test member',
                  'vip': <String, dynamic>{},
                  'wbi_img': {
                    'img_url': 'https://offline.invalid/abcdefghijklmnopqrstuvwxyz012345.png',
                    'sub_url': 'https://offline.invalid/abcdefghijklmnopqrstuvwxyz012345.png',
                  },
                  'card': {
                    'mid': '125',
                    'name': 'Test member',
                    'face': '',
                    'level_info': {'current_level': 3},
                    'sign': '',
                  },
                  'images': <String, dynamic>{},
                  'tab2': <dynamic>[],
                },
              },
            ),
          );
        },
      ),
    );
  });
  tearDownAll(Hive.close);
  setUp(requests.clear);
  tearDown(Get.reset);

  Future<Element> open(
    WidgetTester tester,
    double width, {
    bool cold = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 650);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      AppMaterialApp(
        initialRoute: cold ? _route : '/',
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        getPages: [
          GetPage(name: '/member', page: () => const MemberPage()),
          GetPage(
            name: '/',
            page: () => Scaffold(
              body: TextButton(
                onPressed: () => Get.toNamed<void>(_route),
                child: const Text('source'),
              ),
            ),
          ),
        ],
      ),
    );
    final source = tester.element(find.text('source'));
    if (!cold) await tester.tap(find.text('source'));
    await tester.pumpAndSettle();
    expect(tester.element(find.text('source')), same(source));

    expect(requests, isEmpty);
    expect(
      tester
          .widget<HorizontalMemberPage>(find.byType(HorizontalMemberPage))
          .mid,
      125,
    );
    expect(find.byIcon(Icons.my_location_outlined), findsNothing);
    final rect = tester.getRect(find.byType(HorizontalMemberPage));
    expect(rect.right, width);
    expect(rect.left, greaterThanOrEqualTo(0));
    return source;
  }

  testWidgets('cold member deep link keeps parameters over home', (
    tester,
  ) async {
    final source = await open(tester, 1200, cold: true);
    await tester.tapAt(const Offset(20, 300));
    await tester.pumpAndSettle();
    expect(find.byType(HorizontalMemberPage), findsNothing);
    expect(tester.element(find.text('source')), same(source));
  });

  testWidgets('expand member panel preserves query and returns to source', (
    tester,
  ) async {
    final source = await open(tester, 1200);
    expect(
      tester.getRect(find.byType(HorizontalMemberPage)).left,
      greaterThan(0),
    );

    await tester.tap(find.byIcon(Icons.open_in_full_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(
      tester.getRect(find.byType(HorizontalMemberPage)),
      const Rect.fromLTWH(600, 0, 600, 650),
    );
    expect(
      tester.getRect(find.byType(MemberPage)),
      const Rect.fromLTWH(0, 0, 1200, 650),
    );
    await tester.pumpAndSettle();
    expect(find.byType(HorizontalMemberPage), findsNothing);
    expect(requests.first['vmid'], 125);
    expect(requests.first['from_view_aid'], '98');
    expect(tester.getSize(find.byType(MemberPage)).width, 1200);
    expect(requests, hasLength(1));
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(
      tester.getRect(find.byType(MemberPage)),
      const Rect.fromLTWH(0, 0, 1200, 650),
    );
    await tester.pumpAndSettle();
    expect(tester.element(find.text('source')), same(source));
  });

  testWidgets('narrow member panel can close without replacing source', (
    tester,
  ) async {
    final source = await open(tester, 520);
    expect(
      find.byIcon(Icons.open_in_full_rounded).hitTestable(),
      findsOneWidget,
    );
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.byType(HorizontalMemberPage), findsNothing);
    expect(tester.element(find.text('source')), same(source));
  });
}
