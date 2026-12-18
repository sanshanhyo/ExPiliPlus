import 'package:dio/dio.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/http/api.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/account_type.dart';
import 'package:ex_piliplus/models/user/info.dart';
import 'package:ex_piliplus/pages/download/download/view.dart';
import 'package:ex_piliplus/pages/fan/view.dart';
import 'package:ex_piliplus/pages/follow/view.dart';
import 'package:ex_piliplus/pages/follow_search/view.dart';
import 'package:ex_piliplus/pages/main/widgets/desktop_account_menu_actions.dart';
import 'package:ex_piliplus/pages/my_reply/view.dart';
import 'package:ex_piliplus/services/account_service.dart';
import 'package:ex_piliplus/services/download/download_service.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/global_data.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _MemoryBox<T> implements Box<T> {
  final entries = <dynamic, T>{};

  @override
  T? get(dynamic key, {T? defaultValue}) => entries[key] ?? defaultValue;

  @override
  Future<void> put(dynamic key, T value) async => entries[key] = value;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PendingRequest {
  const _PendingRequest(this.options, this.handler);

  final RequestOptions options;
  final RequestInterceptorHandler handler;

  int? get mid => (options.extra['account'] as Account?)?.mid;

  void respond(Object data) {
    handler.resolve(
      Response(
        requestOptions: options,
        statusCode: 200,
        data: {'code': 0, 'data': data},
      ),
    );
  }
}

class _EmptyDownloadService extends DownloadService {
  @override
  void initDownloadList() {
    waitForInitialization = Future.value();
  }
}

LoginAccount _login(int mid) => LoginAccount(
  BiliCookieJar.fromJson({'DedeUserID': '$mid', 'bili_jct': 'test-only'}),
  null,
  null,
);

Map<String, dynamic> _profileJson(int mid, String name, {int level = 4}) => {
  'mid': mid,
  'isLogin': true,
  'uname': name,
  'money': mid.toDouble(),
  'level_info': {
    'current_level': level,
    'current_min': 1200,
    'current_exp': 2400,
    'next_exp': 3600,
  },
};

Map<String, dynamic> _contact(int mid, String name) => {
  'mid': mid,
  'uname': name,
  'attribute': 2,
};

Widget _app(Widget body) => GetMaterialApp(
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: const TextScaler.linear(1.5)),
    child: child!,
  ),
  home: Scaffold(
    body: Center(child: SizedBox(width: 240, child: body)),
  ),
  getPages: [
    for (final route in [
      'member',
      'loginPage',
      'colorSetting',
      'prediction',
      'setting',
    ])
      GetPage(
        name: '/$route',
        page: () => Scaffold(
          body: Text(
            '$route:${Get.parameters['mid'] ?? Get.arguments?['mid'] ?? ''}',
          ),
        ),
      ),
  ],
);

void main() {
  final storage = _MemoryBox<UserInfoData>();
  final requests = <_PendingRequest>[];

  _PendingRequest request(int mid, String path) => requests.singleWhere(
    (candidate) => candidate.mid == mid && candidate.options.path == path,
  );

  Future<void> pumpAccountRequests(WidgetTester tester, int mid) async {
    // Dio invokes request interceptors from a zero-delay event, so a plain
    // pump that only flushes microtasks will not deliver these requests.
    await tester.pump(const Duration(milliseconds: 1));
    expect(
      requests
          .where((request) => request.mid == mid)
          .map(
            (request) => request.options.path,
          ),
      unorderedEquals([Api.userInfo, Api.userStatOwner]),
    );
  }

  Future<_PendingRequest> waitForRequest(
    WidgetTester tester,
    String path, {
    int? page,
  }) async {
    bool matches(_PendingRequest request) =>
        request.options.path == path &&
        (page == null || request.options.queryParameters['pn'] == page);
    for (var i = 0; i < 10; i++) {
      if (requests.where(matches).firstOrNull case final found?) return found;
      await tester.pump(const Duration(milliseconds: 30));
    }
    return requests.firstWhere(matches);
  }

  Future<void> pumpContactsHeader(WidgetTester tester) async {
    Accounts.accountMode[AccountType.main.index] = _login(123);
    Get.put(AccountService());
    await tester.pumpWidget(_app(DesktopAccountMenuHeader(onDismiss: () {})));
    await pumpAccountRequests(tester, 123);
    request(123, Api.userInfo).respond(_profileJson(123, 'My account'));
    request(123, Api.userStatOwner).respond({'following': 94, 'follower': 26});
    await tester.pumpAndSettle();
  }

  setUpAll(() {
    GStorage.setting = _MemoryBox<dynamic>();
    GStorage.localCache = _MemoryBox<dynamic>();
    GStorage.userInfo = storage;
    GStorage.reply = null;
    Request();
    Request.dio.interceptors
      ..clear()
      ..add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests.add(_PendingRequest(options, handler));
          },
        ),
      );
  });

  setUp(() {
    Get.testMode = true;
    requests.clear();
    storage.entries.clear();
    Accounts.accountMode[AccountType.main.index] = AnonymousAccount();
  });

  tearDown(Get.reset);

  testWidgets('shows account routes and hides the level-six progress bar', (
    tester,
  ) async {
    Accounts.accountMode[AccountType.main.index] = _login(123);
    await storage.put(
      'userInfoCache',
      UserInfoData.fromJson(_profileJson(123, 'Cached name', level: 6)),
    );
    Get.put(AccountService());
    var dismissals = 0;
    await tester.pumpWidget(
      _app(DesktopAccountMenuHeader(onDismiss: () => dismissals++)),
    );
    expect(find.text('Cached name'), findsOneWidget);
    await pumpAccountRequests(tester, 123);
    request(123, Api.userInfo).respond(
      _profileJson(123, 'Fresh profile with a long account name', level: 6),
    );
    request(123, Api.userStatOwner).respond({'following': 94, 'follower': 26});
    await tester.pumpAndSettle();

    expect(find.text('Fresh profile with a long account name'), findsOneWidget);
    expect(find.text('Lv.6'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(tester.takeException(), isNull);
    expect(find.text('94'), findsOneWidget);
    expect(find.text('26'), findsOneWidget);
    await tester.tap(find.text('Fresh profile with a long account name'));
    await tester.pumpAndSettle();
    expect(find.text('member:123'), findsOneWidget);
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(dismissals, 1);
  });

  testWidgets('opens following in a panel and preserves the selected group', (
    tester,
  ) async {
    await pumpContactsHeader(tester);
    await GStorage.localCache.put(
      LocalCacheKey.timeStamp,
      DateTime.now().millisecondsSinceEpoch,
    );
    await GStorage.localCache.put(LocalCacheKey.mixinKey, 'test-wbi-key');

    await tester.tap(find.text('94'));
    (await waitForRequest(tester, Api.followUpTag)).respond([
      {'tagid': 8, 'name': 'Art', 'count': 1},
    ]);
    final following = await waitForRequest(tester, Api.followings, page: 1);
    expect(following.options.queryParameters['vmid'], 123);
    following.respond({
      'list': [_contact(501, 'First contact')],
      'total': 1,
    });
    await tester.pumpAndSettle();
    final page = find.byType(FollowPage);
    expect(page, findsOneWidget);
    expect(
      find.ancestor(of: page, matching: find.byType(DesktopSidePanelScope)),
      findsOneWidget,
    );

    final artTab = find.descendant(
      of: find.byType(TabBar),
      matching: find.textContaining(RegExp(r'^Art\(1\)\s*$')),
    );
    await tester.sendEventToBinding(
      PointerScrollEvent(
        kind: PointerDeviceKind.mouse,
        position: tester.getCenter(find.byType(TabBar)),
        scrollDelta: const Offset(0, 360),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(artTab.hitTestable());
    final group = await waitForRequest(tester, Api.followUpGroup, page: 1);
    expect(group.options.queryParameters['tagid'], 8);
    group.respond([_contact(502, 'Art contact')]);
    (await waitForRequest(tester, Api.followUpGroup, page: 2)).respond([]);
    await tester.pumpAndSettle();
    expect(find.text('Art contact'), findsOneWidget);

    final l10n = AppLocalizations.of(tester.element(page));
    await tester.tap(find.byTooltip(l10n.commonSearch));
    await tester.pumpAndSettle();
    expect(find.byType(FollowSearchPage), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'sample');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    final search = await waitForRequest(tester, Api.followSearch, page: 1);
    expect(search.options.queryParameters['name'], 'sample');
    search.respond({
      'list': [_contact(503, 'Search result')],
      'total': 1,
    });
    (await waitForRequest(tester, Api.followSearch, page: 2)).respond({
      'list': [],
      'total': 1,
    });
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search result'));
    await tester.pumpAndSettle();
    expect(find.text('member:503'), findsOneWidget);
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(find.text('sample'), findsOneWidget);
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(find.text('Art contact'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('filters followers already loaded and can fetch another page', (
    tester,
  ) async {
    await pumpContactsHeader(tester);
    await tester.tap(find.text('26'));
    final first = await waitForRequest(tester, Api.fans, page: 1);
    expect(first.options.queryParameters['vmid'], 123);
    first.respond({
      'list': [_contact(601, 'Alpha')],
      'total': 2,
    });
    await tester.pumpAndSettle();
    final page = find.byType(FansPage);
    expect(page, findsOneWidget);
    final l10n = AppLocalizations.of(tester.element(page));
    expect(
      find.ancestor(of: page, matching: find.byType(DesktopSidePanelScope)),
      findsOneWidget,
    );
    expect(find.text('Alpha'), findsOneWidget);
    await tester.tap(find.byTooltip(l10n.searchFilter));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'beta');
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsNothing);
    await tester.tap(find.text(l10n.commonSeeMore));
    (await waitForRequest(tester, Api.fans, page: 2)).respond({
      'list': [_contact(602, 'Beta')],
      'total': 2,
    });
    await tester.pumpAndSettle();
    expect(find.text('Beta'), findsOneWidget);
    await tester.tap(find.byTooltip(l10n.commonRemove));
    await tester.pumpAndSettle();
    expect(find.text(l10n.followRemoveFollowerConfirm('Beta')), findsOneWidget);
    await tester.tap(find.text(l10n.commonCancel));
    await tester.pumpAndSettle();
    expect(find.text('Beta'), findsOneWidget);
    expect(find.text('beta'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ignores the previous account when switching during a request', (
    tester,
  ) async {
    Accounts.accountMode[AccountType.main.index] = _login(123);
    await storage.put(
      'userInfoCache',
      UserInfoData.fromJson(_profileJson(123, 'First account')),
    );
    final service = Get.put(AccountService());
    await tester.pumpWidget(_app(DesktopAccountMenuHeader(onDismiss: () {})));
    expect(find.text('First account'), findsOneWidget);
    await pumpAccountRequests(tester, 123);

    Accounts.accountMode[AccountType.main.index] = _login(345);
    service.isLogin.refresh();
    await pumpAccountRequests(tester, 345);
    expect(find.text('First account'), findsNothing);
    request(345, Api.userInfo).respond(_profileJson(345, 'Second account'));
    request(345, Api.userStatOwner).respond({'following': 32, 'follower': 17});
    await tester.pumpAndSettle();

    request(123, Api.userInfo).respond(_profileJson(123, 'Late profile'));
    request(123, Api.userStatOwner).respond({'following': 99, 'follower': 88});
    await tester.pumpAndSettle();

    expect(find.text('Second account'), findsOneWidget);
    expect(find.text('Late profile'), findsNothing);
    expect(find.text('32'), findsOneWidget);
    expect(find.text('99'), findsNothing);
    expect(storage.get('userInfoCache')?.mid, 345);
    expect(GlobalData().coins, 345);
    final progress = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(progress.value, .5);
  });

  testWidgets('opens existing screens and opens local lists in a panel', (
    tester,
  ) async {
    Accounts.accountMode[AccountType.main.index] = _login(123);
    Get.put<DownloadService>(_EmptyDownloadService());
    late BuildContext anchor;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) {
            anchor = context;
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    for (final (action, route) in [
      (DesktopAccountMenuAction.theme, 'colorSetting'),
      (DesktopAccountMenuAction.prediction, 'prediction'),
      (DesktopAccountMenuAction.settings, 'setting'),
    ]) {
      DesktopAccountMenuActions.invoke(anchor, action);
      await tester.pumpAndSettle();
      expect(find.text('$route:'), findsOneWidget);
      expect(find.byType(DesktopSidePanelScope), findsNothing);
      Get.back<void>();
      await tester.pumpAndSettle();
    }

    for (final (action, type) in [
      (DesktopAccountMenuAction.offline, DownloadPage),
      (DesktopAccountMenuAction.comments, MyReply),
    ]) {
      DesktopAccountMenuActions.invoke(anchor, action);
      await tester.pumpAndSettle();
      final page = find.byType(type);
      expect(page, findsOneWidget);
      expect(
        find.ancestor(of: page, matching: find.byType(DesktopSidePanelScope)),
        findsOneWidget,
      );
      if (action == DesktopAccountMenuAction.comments) {
        final l10n = AppLocalizations.of(tester.element(page));
        expect(
          find.text('${l10n.settingsSaveComments} · ${l10n.commonDisabled}'),
          findsOneWidget,
        );
      }
      Get.back<void>();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('routes the signed-out account actions to login', (tester) async {
    late BuildContext anchor;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) {
            anchor = context;
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    for (final action in [
      DesktopAccountMenuAction.subscription,
      DesktopAccountMenuAction.favorites,
      DesktopAccountMenuAction.history,
    ]) {
      DesktopAccountMenuActions.invoke(anchor, action);
      await tester.pumpAndSettle();
      expect(find.text('loginPage:'), findsOneWidget);
      expect(find.byType(DesktopSidePanelScope), findsNothing);
      Get.back<void>();
      await tester.pumpAndSettle();
    }
    expect(requests, isEmpty);
  });

  testWidgets('offers sign-in without fetching data for a guest', (
    tester,
  ) async {
    Get.put(AccountService());
    await tester.pumpWidget(_app(DesktopAccountMenuHeader(onDismiss: () {})));
    await tester.pumpAndSettle();
    expect(requests, isEmpty);
    final context = tester.element(find.byType(DesktopAccountMenuHeader));
    await tester.tap(
      find.text(AppLocalizations.of(context).accountTapToSignIn),
    );
    await tester.pumpAndSettle();
    expect(find.text('loginPage:'), findsOneWidget);
  });
}
