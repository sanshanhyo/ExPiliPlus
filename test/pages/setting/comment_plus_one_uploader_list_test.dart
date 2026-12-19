import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/api.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/account_type.dart';
import 'package:ex_piliplus/pages/follow/child/child_view.dart';
import 'package:ex_piliplus/pages/follow_search/view.dart';
import 'package:ex_piliplus/pages/setting/pages/comment_plus_one_uploader_list.dart';
import 'package:ex_piliplus/pages/setting/pages/comment_followed_uploader_list.dart';
import 'package:ex_piliplus/services/followed_uploader_comment_settings.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _MemoryBox implements Box<dynamic> {
  final Map<dynamic, dynamic> _values = {};

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      _values.containsKey(key) ? _values[key] : defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async => _values[key] = value;

  @override
  Stream<BoxEvent> watch({dynamic key}) => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

LoginAccount _account(int mid) => LoginAccount(
  BiliCookieJar.fromJson({
    'DedeUserID': mid.toString(),
    'bili_jct': 'test-csrf',
  }),
  'test-access-key',
  'test-refresh-token',
  {},
  'test-buvid',
);

Widget _app({bool filter = false}) => GetMaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  navigatorObservers: [FlutterSmartDialog.observer],
  builder: FlutterSmartDialog.init(),
  home: filter
      ? const CommentFollowedUploaderListPage()
      : const CommentPlusOneUploaderListPage(),
);

Future<void> _openAdd(WidgetTester tester) async {
  await tester.tap(find.byTooltip('添加 UP 主'));
  await tester.pumpAndSettle();
}

Future<void> _openFollowing(WidgetTester tester) async {
  await _openAdd(tester);
  await tester.tap(find.text('从已关注 UP 主中选择'));
  await tester.pumpAndSettle();
}

Future<void> _dismissToast(WidgetTester tester) async {
  final dismiss = SmartDialog.dismiss(status: SmartStatus.allToast);
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
  await dismiss;
}

void main() {
  final settings = _MemoryBox();
  final cache = _MemoryBox();
  final requests = <RequestOptions>[];

  setUpAll(() async {
    GStorage.setting = settings;
    GStorage.localCache = cache;
    await settings.put(SettingBoxKey.retryCount, 0);
    Request();
    Request.dio.interceptors.clear();
    Request.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          final users = options.path == Api.followSearch
              ? [
                  {'mid': 4004, 'uname': '搜索关注 UP', 'face': ''},
                ]
              : [
                  {'mid': 2002, 'uname': '已添加 UP', 'face': ''},
                  {'mid': 3003, 'uname': '已关注 UP', 'face': ''},
                ];
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'code': 0,
                'data': {
                  'total': users.length,
                  'list': options.queryParameters['pn'] == 1 ? users : [],
                },
              },
            ),
          );
        },
      ),
    );
  });

  setUp(() async {
    requests.clear();
    await FollowedUploaderCommentSettings.setTargets([2002]);
    cache._values.clear();
    await cache.put(LocalCacheKey.commentPlusOneUpMids, [2002]);
    await cache.put(LocalCacheKey.blackMids, <int>{9999});
    await cache.put(
      LocalCacheKey.timeStamp,
      DateTime.now().millisecondsSinceEpoch,
    );
    await cache.put(LocalCacheKey.mixinKey, 'test-wbi-key');
    Accounts.accountMode[AccountType.main.index] = _account(1001);
  });

  tearDown(() {
    Accounts.accountMode[AccountType.main.index] = AnonymousAccount();
    Get.reset();
  });

  for (final filter in [false, true]) {
    Set<int> selectedMids() => filter
        ? FollowedUploaderCommentSettings.targets
        : Pref.commentPlusOneUpMids;
    Set<int> otherMids() => filter
        ? Pref.commentPlusOneUpMids
        : FollowedUploaderCommentSettings.targets;
    testWidgets(
      '${filter ? 'filter' : '+1'}: followed uploader selection uses the current account and saves UID',
      (
        tester,
      ) async {
        await tester.pumpWidget(_app(filter: filter));
        await tester.pumpAndSettle();
        await _openFollowing(tester);

        expect(find.byType(FollowChildPage), findsOneWidget);
        expect(find.text('粉丝'), findsNothing);
        expect(requests.single.path, Api.followings);
        expect(requests.single.queryParameters['vmid'], 1001);

        await tester.tap(find.text('已关注 UP'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(FollowChildPage), findsNothing);
        expect(find.text('3003'), findsOneWidget);
        expect(selectedMids(), {2002, 3003});
        expect(otherMids(), {2002});
        expect(cache.get(LocalCacheKey.blackMids), {9999});
        // The same uploader can belong to both lists independently.
        if (filter) {
          await Pref.setCommentPlusOneUpMids({2002, 3003});
        } else {
          await FollowedUploaderCommentSettings.setTargets([2002, 3003]);
        }
        await tester.tap(
          find.descendant(
            of: find.widgetWithText(ListTile, '3003'),
            matching: find.text('移除'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('确定'));
        await tester.pumpAndSettle();
        expect(selectedMids(), {2002});
        expect(otherMids(), {2002, 3003});
      },
    );

    testWidgets(
      '${filter ? 'filter' : '+1'}: followed selection keeps duplicate checks and returns search results',
      (
        tester,
      ) async {
        await tester.pumpWidget(_app(filter: filter));
        await tester.pumpAndSettle();
        await _openFollowing(tester);
        await tester.tap(find.text('已添加 UP'));
        await tester.pumpAndSettle();
        expect(selectedMids(), {2002});
        expect(otherMids(), {2002});
        await _dismissToast(tester);

        await _openFollowing(tester);
        await tester.tap(find.byTooltip('搜索'));
        await tester.pumpAndSettle();
        final searchInput = find.descendant(
          of: find.byType(FollowSearchPage),
          matching: find.byType(TextField),
        );
        expect(searchInput, findsOneWidget);
        await tester.enterText(searchInput, '搜索关注');
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();
        final searchResult = find.descendant(
          of: find.byType(FollowSearchPage),
          matching: find.text('搜索关注 UP'),
        );
        expect(searchResult, findsOneWidget);
        await tester.tap(searchResult);
        await tester.pumpAndSettle();

        expect(requests.last.path, Api.followSearch);
        expect(requests.last.queryParameters['vmid'], 1001);
        expect(requests.last.queryParameters['name'], '搜索关注');
        expect(find.byType(AlertDialog), findsNothing);
        expect(selectedMids(), {2002, 4004});
        expect(otherMids(), {2002});
      },
    );

    testWidgets(
      '${filter ? 'filter' : '+1'}: signed out users retain manual UID entry',
      (tester) async {
        Accounts.accountMode[AccountType.main.index] = AnonymousAccount();
        await tester.pumpWidget(_app(filter: filter));
        await tester.pumpAndSettle();
        await _openFollowing(tester);

        expect(find.byType(FollowChildPage), findsNothing);
        expect(requests, isEmpty);
        expect(find.byType(AlertDialog), findsOneWidget);
        await _dismissToast(tester);
        await tester.enterText(find.byType(TextField), '5005');
        await tester.tap(find.text('确定'));
        await tester.pumpAndSettle();
        expect(selectedMids(), {2002, 5005});
        expect(otherMids(), {2002});
      },
    );

    testWidgets(
      '${filter ? 'filter' : '+1'}: cancel and account changes discard the pending selection',
      (
        tester,
      ) async {
        await tester.pumpWidget(_app(filter: filter));
        await tester.pumpAndSettle();
        await _openFollowing(tester);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(selectedMids(), {2002});
        expect(otherMids(), {2002});

        await tester.tap(find.text('从已关注 UP 主中选择'));
        await tester.pumpAndSettle();
        Accounts.accountMode[AccountType.main.index] = _account(6006);
        await tester.tap(find.text('已关注 UP'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(selectedMids(), {2002});
        expect(otherMids(), {2002});

        await tester.tap(find.text('从已关注 UP 主中选择'));
        await tester.pumpAndSettle();
        expect(requests.last.queryParameters['vmid'], 6006);
      },
    );
  }
}
