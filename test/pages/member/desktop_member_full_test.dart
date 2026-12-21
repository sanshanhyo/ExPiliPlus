import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/router/desktop_page_route.dart';
import 'package:ex_piliplus/http/api.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/member/view.dart';
import 'package:ex_piliplus/pages/member_home/view.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

const _route = '/member?mid=125&fullscreen=1';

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
                  'name': '海边散步日记',
                  'vip': <String, dynamic>{},
                  'wbi_img': {
                    'img_url': 'https://offline.invalid/abcdefghijklmnopqrstuvwxyz012345.png',
                    'sub_url': 'https://offline.invalid/abcdefghijklmnopqrstuvwxyz012345.png',
                  },
                  'card': {
                    'mid': '125',
                    'name': '海边散步日记',
                    'face': '',
                    'level_info': {'current_level': 3},
                    'sign': '用相机记录日常，偶尔也分享一些旅行中的故事。',
                    'fans': 187000,
                    'attention': 411,
                    'likes': {'like_num': 3110000},
                  },
                  'images': <String, dynamic>{},
                  'default_tab': 'dynamic',
                  'tab2': [
                    for (final tab in [
                      'home',
                      'dynamic',
                      'contribute',
                      'favorite',
                      'bangumi',
                    ])
                      {'param': tab},
                  ],
                  'archive': {
                    'count': 24,
                    'item': [
                      for (int i = 0; i < 24; i++)
                        {
                          'title': '旅途中的光影 · 第${i + 1}集',
                          'goto': 'av',
                          'param': '${1200 + i}',
                          'play': 31000 + i,
                          'danmaku': 73,
                          'duration': 248,
                          'publish_time_text': '2小时前',
                        },
                    ],
                  },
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

  testWidgets('desktop space starts on overview and keeps navigation pinned', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 740);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      AppMaterialApp(
        initialRoute: _route,
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        getPages: [GetPage(name: '/member', page: () => const MemberPage())],
      ),
    );
    await tester.pumpAndSettle();
    expect(requests.single['vmid'], 125);
    expect(find.byType(MemberHome), findsOneWidget);
    expect(tester.getTopLeft(find.byType(TabBar)).dy, greaterThan(100));
    await tester.dragFrom(const Offset(240, 620), const Offset(0, -540));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(TabBar)).dy, lessThan(10));
    tester.view.physicalSize = const Size(540, 680);
    await tester.pumpAndSettle();
    expect(find.byType(TabBar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
