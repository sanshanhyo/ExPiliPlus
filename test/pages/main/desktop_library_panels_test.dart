import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/pages/fav/video/controller.dart';
import 'package:ex_piliplus/pages/fav/video/view.dart';
import 'package:ex_piliplus/pages/fav_create/view.dart';
import 'package:ex_piliplus/router/mobile_page_route.dart';
import 'package:dio/dio.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/http/api.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/account_type.dart';
import 'package:ex_piliplus/models_new/download/bili_download_entry_info.dart';
import 'package:ex_piliplus/pages/download/detail/view.dart';
import 'package:ex_piliplus/pages/download/download/controller.dart';
import 'package:ex_piliplus/pages/download/download/view.dart';
import 'package:ex_piliplus/pages/download/downloading/view.dart';
import 'package:ex_piliplus/pages/fav/view.dart';
import 'package:ex_piliplus/pages/fav_detail/view.dart';
import 'package:ex_piliplus/pages/fav_search/view.dart';
import 'package:ex_piliplus/pages/subscription/controller.dart';
import 'package:ex_piliplus/pages/subscription/view.dart';
import 'package:ex_piliplus/pages/subscription_detail/view.dart';
import 'package:ex_piliplus/services/download/download_service.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

// Exercise the actual dynamic route type, even when running on a desktop host.
class _MobileLibraryApp extends GetMaterialApp {
  _MobileLibraryApp()
    : super(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        initialRoute: '/',
        getPages: [
          GetPage(
            name: '/',
            binding: BindingsBuilder(() {
              Get.put(FavController());
            }),
            page: () => Scaffold(
              appBar: AppBar(
                actions: [
                  Builder(
                    builder: (context) => TextButton(
                      onPressed: () => CreateFavPage.open(context),
                      child: const Text('New folder'),
                    ),
                  ),
                ],
              ),
              body: const FavVideoPage(layout: LibraryLayout.grid),
            ),
          ),
          GetPage(name: '/favDetail', page: () => const FavDetailPage()),
          GetPage(name: '/createFav', page: () => const CreateFavPage()),
        ],
      );
  @override
  Route<dynamic> generator(RouteSettings settings) =>
      MobilePageRoute<dynamic>.from(
        super.generator(settings) as GetPageRoute<dynamic>,
      );
}

class _StorageBox<T> implements Box<T> {
  _StorageBox([this.entries = const {}]);

  final Map<dynamic, T> entries;

  @override
  T? get(dynamic key, {T? defaultValue}) => entries[key] ?? defaultValue;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _LibraryDownloadService extends DownloadService {
  @override
  void initDownloadList() {
    waitForInitialization = Future.value();
  }
}

BiliDownloadEntryInfo _download(int cid, {required bool completed}) =>
    BiliDownloadEntryInfo(
        isCompleted: completed,
        totalBytes: 1000,
        downloadedBytes: completed ? 1000 : 0,
        title: completed ? 'Cached compilation' : 'Queued recording',
        ownerName: 'A particularly long name for the uploader of this video',
        cover: '',
        preferedVideoQuality: 80,
        guessedTotalBytes: 1000,
        totalTimeMilli: 60000,
        danmakuCount: 0,
        avid: completed ? 200 : 201,
        bvid: 'BV1LC4y1D7TR',
        pageData: PageInfo(
          cid: cid,
          page: cid,
          part: 'Part $cid',
          hasAlias: false,
          tid: 0,
          width: 1920,
          height: 1080,
        ),
      )
      ..pageDirPath = '/nonexistent-test-path'
      ..entryDirPath = '/nonexistent-test-path/$cid';

Future<void> _openPanel(
  WidgetTester tester,
  Widget page,
) async {
  // Match the supported minimum desktop window width. The panel still
  // gets its compact width independently of the content underneath.
  await tester.binding.setSurfaceSize(const Size(600, 680));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    GetMaterialApp(
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDesktopSidePanel(
              context,
              routeName: '/libraryPanel',
              builder: (_) => page,
            ),
            child: const Text('Background feed'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Background feed'));
  await tester.pumpAndSettle();
  expect(find.text('Background feed'), findsOneWidget);
}

void main() {
  const author = {'mid': 10, 'name': 'Publisher'};
  const collection = {
    'id': 31,
    'title': 'Subscribed series',
    'type': 21,
    'media_count': 1,
    'upper': author,
  };
  const folder = {
    'id': 32,
    'title': 'Reading folder',
    'type': 11,
    'media_count': 1,
    'mid': 10,
    'attr': 1,
    'upper': author,
  };
  final requests = <RequestOptions>[];

  setUpAll(() {
    GStorage.setting = _StorageBox({SettingBoxKey.smallCardWidth: 150.0});
    GStorage.localCache = _StorageBox();
    GStorage.watchProgress = _StorageBox();
    Request();
    Request.dio.interceptors
      ..clear()
      ..add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests.add(options);
            final Object data = switch (options.path) {
              Api.userSubFolder => {
                'list': [collection, folder],
                'has_more': false,
              },
              Api.favSeasonList => {
                'info': collection,
                'medias': [
                  {
                    'id': 42,
                    'title': 'A subscribed video',
                    'duration': 60,
                    'pubtime': 1700000000,
                  },
                ],
              },
              Api.userFavFolder => {
                'list': [folder],
                'has_more': false,
              },
              Api.favResourceList => {
                'info': folder,
                'has_more': false,
                'medias': [
                  {
                    'id': 43,
                    'attr': 0,
                    'type': 2,
                    'title': options.queryParameters['keyword'] == 'needle'
                        ? 'Matching favorite'
                        : 'A saved video',
                    'duration': 120,
                    'fav_time': 1700000000,
                    'upper': author,
                  },
                ],
              },
              _ => throw StateError('Unexpected test request ${options.path}'),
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
  });

  setUp(() {
    Get.testMode = true;
    requests.clear();
    Accounts.accountMode[AccountType.main.index] = LoginAccount(
      BiliCookieJar.fromJson({'DedeUserID': '10', 'bili_jct': 'test-only'}),
      null,
      null,
    );
  });

  tearDown(Get.reset);

  testWidgets(
    'mobile named routes open a favorite folder, return, and open create',
    (tester) async {
      await tester.pumpWidget(_MobileLibraryApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reading folder'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(FavDetailPage), findsOneWidget);
      expect(find.text('A saved video'), findsOneWidget);
      expect(
        requests
            .singleWhere((r) => r.path == Api.favResourceList)
            .queryParameters['media_id'],
        32,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Reading folder'), findsOneWidget);
      await tester.tap(find.text('New folder'));
      await tester.pumpAndSettle();
      expect(find.byType(CreateFavPage), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Reading folder'), findsOneWidget);
    },
  );

  testWidgets('subscriptions open both kinds of details in the same panel', (
    tester,
  ) async {
    await _openPanel(tester, const SubPage());
    await tester.tap(find.text('Subscribed series'));
    await tester.pumpAndSettle();

    expect(find.byType(SubDetailPage), findsOneWidget);
    expect(find.text('A subscribed video'), findsOneWidget);
    expect(
      requests
          .singleWhere((r) => r.path == Api.favSeasonList)
          .queryParameters['season_id'],
      31,
    );

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reading folder'));
    await tester.pumpAndSettle();

    expect(find.byType(FavDetailPage), findsOneWidget);
    expect(find.text('A saved video'), findsOneWidget);
    expect(
      requests
          .singleWhere((r) => r.path == Api.favResourceList)
          .queryParameters['media_id'],
      32,
    );
    expect(find.text('Background feed'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(Get.isRegistered<SubController>(), isFalse);
  });

  testWidgets('favorite folder search retains its folder and panel', (
    tester,
  ) async {
    await _openPanel(tester, const FavPage());
    await tester.tap(find.text('Reading folder'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();

    expect(find.byType(FavSearchPage), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'needle');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('Matching favorite'), findsOneWidget);
    final query = requests.last.queryParameters;
    expect(query['media_id'], 32);
    expect(query['keyword'], 'needle');

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('A saved video'), findsOneWidget);
    expect(find.text('Background feed'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'downloads keep their queue and multipage entry inside the panel',
    (
      tester,
    ) async {
      final service = Get.put<DownloadService>(_LibraryDownloadService());
      service.waitDownloadQueue.add(_download(4, completed: false));
      service.downloadList.addAll([
        _download(1, completed: true),
        _download(2, completed: true),
      ]);
      await _openPanel(tester, const DownloadPage());
      await tester.tap(find.text('Queued recording'));
      await tester.pumpAndSettle();
      expect(find.byType(DownloadingPage), findsOneWidget);
      expect(find.text('Background feed'), findsOneWidget);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cached compilation'));
      await tester.pumpAndSettle();
      expect(find.byType(DownloadDetailPage), findsOneWidget);
      expect(find.text('Part 1'), findsOneWidget);
      expect(find.text('Part 2'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(Get.isRegistered<DownloadController>(), isFalse);
    },
  );
}
