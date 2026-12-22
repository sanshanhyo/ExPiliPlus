import 'dart:async';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/common/widgets/floating_notice.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/account_type.dart';
import 'package:ex_piliplus/pages/mine/controller.dart';
import 'package:ex_piliplus/pages/mine/widgets/desktop_incognito_notice.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _MemoryBox<T> implements Box<T> {
  final entries = <dynamic, T>{};
  var writes = 0;

  @override
  bool get isEmpty => entries.isEmpty;

  @override
  bool get isNotEmpty => entries.isNotEmpty;

  @override
  T? get(dynamic key, {T? defaultValue}) => entries[key] ?? defaultValue;

  @override
  Future<void> put(dynamic key, T value) async {
    writes++;
    entries[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

LoginAccount _login(int mid, AccountType role) => LoginAccount(
  BiliCookieJar.fromJson({'DedeUserID': '$mid', 'bili_jct': 'test-only'}),
  null,
  null,
  {role},
  'test-buvid',
)..activated = true;

void main() {
  final noticeFinder = find.byType(FloatingNotice);

  Future<BuildContext> pumpApp(WidgetTester tester) async {
    late BuildContext pageContext;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Builder(
          builder: (context) {
            pageContext = context;
            return const Scaffold();
          },
        ),
      ),
    );
    return pageContext;
  }

  testWidgets('notice is compact above a menu and the menu stays interactive', (
    tester,
  ) async {
    var menuClicks = 0;
    final context = await pumpApp(tester);
    unawaited(
      showDialog<void>(
        context: context,
        barrierColor: Colors.transparent,
        builder: (_) => Align(
          alignment: Alignment.bottomLeft,
          child: Material(
            child: TextButton(
              onPressed: () => menuClicks++,
              child: const Text('Menu toggle'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    DesktopIncognitoNotice().showEntered(
      context,
      onSavePermanent: () => true,
    );
    await tester.pump();
    final rect = tester.getRect(noticeFinder);
    expect(rect.left, greaterThan(300));
    expect(rect.width, 380);
    expect(rect.bottom, 584);

    await tester.tap(find.text('Menu toggle'));
    expect(menuClicks, 1);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 16));
    expect(noticeFinder, findsNothing);
    expect(find.text('Menu toggle'), findsOneWidget);
  });

  testWidgets('rapid toggles replace the notice and restart its expiration', (
    tester,
  ) async {
    final context = await pumpApp(tester);
    final notice = DesktopIncognitoNotice();
    var saved = 0;
    bool save() {
      saved++;
      return true;
    }

    notice.showEntered(context, onSavePermanent: save);
    await tester.pump(const Duration(seconds: 1));
    notice.showExited(context);
    await tester.pump();
    expect(noticeFinder, findsOneWidget);
    expect(find.text('Incognito is off'), findsOneWidget);
    expect(find.text('Keep Incognito on'), findsNothing);

    notice.showEntered(context, onSavePermanent: save);
    await tester.pump(const Duration(seconds: 3));
    expect(noticeFinder, findsOneWidget);
    expect(find.text('Incognito is off'), findsNothing);
    expect(saved, 0);
    await tester.tap(find.text('Keep Incognito on'));
    await tester.pump();
    expect(saved, 1);
    expect(find.text('Incognito will stay on'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 16));
    expect(noticeFinder, findsNothing);
  });

  testWidgets('the temporary choice never saves a permanent setting', (
    tester,
  ) async {
    final context = await pumpApp(tester);
    final notice = DesktopIncognitoNotice();
    var saved = false;
    notice.showEntered(
      context,
      onSavePermanent: () {
        saved = true;
        return true;
      },
    );
    await tester.pump();
    await tester.tap(find.text('This session only (default)'));
    await tester.pump();
    expect(saved, isFalse);
    expect(find.text('Incognito is on for this session'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 16));
    expect(noticeFinder, findsNothing);
  });

  testWidgets(
    'desktop applies incognito immediately and saves only on request',
    (
      tester,
    ) async {
      GStorage.setting = _MemoryBox<dynamic>();
      GStorage.localCache = _MemoryBox<dynamic>();
      Request();
      Request.dio.interceptors
        ..clear()
        ..add(
          InterceptorsWrapper(
            onRequest: (options, handler) => handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'code': 0,
                  'data': {'b_3': 'test-buvid-3', 'b_4': 'test-buvid-4'},
                },
              ),
            ),
          ),
        );
      final mainAccount = _login(100, AccountType.main);
      final historyAccount = _login(200, AccountType.heartbeat);
      final accountBox = _MemoryBox<LoginAccount>()
        ..entries['100'] = mainAccount
        ..entries['200'] = historyAccount;
      Accounts.account = accountBox;
      Accounts.accountMode[AccountType.main.index] = mainAccount;
      Accounts.accountMode[AccountType.heartbeat.index] = historyAccount;
      final context = await pumpApp(tester);
      MineController.anonymity.value = false;

      MineController.onChangeAnonymity(context);
      expect(Accounts.heartbeat, isA<AnonymousAccount>());
      expect(historyAccount.type, contains(AccountType.heartbeat));
      expect(accountBox.writes, 0);
      await tester.pump(const Duration(seconds: 3));

      MineController.onChangeAnonymity(context);
      expect(Accounts.heartbeat, same(historyAccount));
      expect(mainAccount.type, isNot(contains(AccountType.heartbeat)));
      expect(accountBox.writes, 0);

      MineController.onChangeAnonymity(context);
      await tester.pump();
      await tester.tap(find.text('Keep Incognito on'));
      await tester.pump();
      expect(Accounts.heartbeat, isA<AnonymousAccount>());
      expect(historyAccount.type, isNot(contains(AccountType.heartbeat)));
      expect(accountBox.writes, 1);

      MineController.onChangeAnonymity(context);
      expect(Accounts.heartbeat, same(mainAccount));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2016));
      expect(MineController.anonymity.value, isFalse);
      expect(noticeFinder, findsNothing);
    },
  );
}
