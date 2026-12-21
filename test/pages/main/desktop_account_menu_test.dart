import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/user/info.dart';
import 'package:ex_piliplus/pages/main/widgets/desktop_account_menu.dart';
import 'package:ex_piliplus/services/account_service.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _EmptyBox<T> extends Fake implements Box<T> {
  @override
  T? get(dynamic key, {T? defaultValue}) => defaultValue;

  @override
  bool get isNotEmpty => false;
}

const _avatarKey = ValueKey('account-avatar');

Future<Offset> _openMenu(WidgetTester tester, {double textScale = 1}) async {
  await tester.pumpWidget(
    GetMaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      getPages: [
        GetPage(
          name: '/setting',
          page: () => const Scaffold(body: Text('Settings destination')),
        ),
      ],
      home: Scaffold(
        body: Stack(
          children: [
            const Center(child: Text('Current feed')),
            Positioned(
              left: 10,
              bottom: 10,
              child: DesktopAccountMenuAnchor(
                childBuilder: (context, onPressed) => IconButton(
                  key: _avatarKey,
                  icon: const Icon(Icons.person),
                  onPressed: onPressed,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  final avatar = tester.getCenter(find.byKey(_avatarKey));
  await tester.tapAt(avatar);
  await tester.pumpAndSettle();
  return avatar;
}

Finder _row(String label) => find.ancestor(
  of: find.text(label),
  matching: find.byType(TextButton),
);

void main() {
  setUpAll(() {
    Accounts.account = _EmptyBox<LoginAccount>();
    GStorage.setting = _EmptyBox<dynamic>();
    GStorage.userInfo = _EmptyBox<UserInfoData>();
  });

  setUp(() => Get.put(AccountService()));
  tearDown(Get.reset);

  testWidgets('anchors above the avatar and dismisses by clicking it again', (
    tester,
  ) async {
    final avatar = await _openMenu(tester);
    expect(find.text('Current feed'), findsOneWidget);
    final labels = [
      'Subscription',
      'Favorites',
      'Downloads',
      'Watch later',
      'History',
      'Tools',
      'More features',
      'Settings',
      'Switch account',
    ];
    final rows = labels.map((label) => tester.getRect(_row(label))).toList();
    expect(rows.first.left, greaterThan(avatar.dx));
    expect(rows.last.bottom, lessThan(avatar.dy));
    expect(
      rows.map((row) => row.top),
      orderedEquals(rows.map((row) => row.top).toList()..sort()),
    );
    expect(
      tester.widgetList<ModalBarrier>(find.byType(ModalBarrier)).last.color,
      isNull,
    );

    await tester.tapAt(avatar);
    await tester.pumpAndSettle();
    expect(find.text('Tools'), findsNothing);
    expect(find.text('Current feed'), findsOneWidget);
  });

  testWidgets('opens on hover and keeps the child open across the gap', (
    tester,
  ) async {
    await _openMenu(tester);
    final tools = tester.getRect(_row('Tools'));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tools.center);
    await tester.pump(const Duration(milliseconds: 149));
    expect(find.text('Comment history'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1));

    final comments = tester.getRect(_row('Comment history'));
    expect(comments.left, greaterThan(tools.right));
    expect(find.text('Incognito'), findsOneWidget);
    expect(find.text('Theme color'), findsOneWidget);

    final gap = Offset((tools.right + comments.left) / 2, tools.center.dy);
    await mouse.moveTo(gap);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Comment history'), findsOneWidget);
    await mouse.moveTo(comments.center);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Comment history'), findsOneWidget);

    await mouse.moveTo(Offset.zero);
    await tester.pump(const Duration(milliseconds: 260));
    expect(find.text('Comment history'), findsNothing);
    expect(find.text('Tools'), findsOneWidget);
    await mouse.removePointer();
  });

  testWidgets('global Escape closes the submenu and then the main menu', (
    tester,
  ) async {
    KeyEventResult backHandler(KeyEvent event) {
      if (event is! KeyDownEvent ||
          event.logicalKey != LogicalKeyboardKey.escape) {
        return .ignored;
      }
      final navigator = Get.key.currentState!;
      if (navigator.canPop()) navigator.pop();
      return .handled;
    }

    final focus = FocusManager.instance..addEarlyKeyEventHandler(backHandler);
    addTearDown(() => focus.removeEarlyKeyEventHandler(backHandler));

    await _openMenu(tester);
    final more = tester.widget<TextButton>(_row('More features'));
    more.focusNode!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('Prediction Center'), findsOneWidget);
    expect(
      tester.widget<TextButton>(_row('Prediction Center')).focusNode!.hasFocus,
      isTrue,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Prediction Center'), findsNothing);
    expect(find.text('More features'), findsOneWidget);
    expect(more.focusNode!.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('More features'), findsNothing);
  });

  testWidgets('an outside click dismisses both menu levels together', (
    tester,
  ) async {
    await _openMenu(tester);
    await tester.tap(_row('Tools'));
    await tester.pumpAndSettle();
    expect(find.text('Comment history'), findsOneWidget);
    await tester.tapAt(const Offset(770, 35));
    await tester.pumpAndSettle();
    expect(find.text('Comment history'), findsNothing);
    expect(find.text('Tools'), findsNothing);
  });

  testWidgets('narrow windows keep tools reachable with larger text', (
    tester,
  ) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(410, 330);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _openMenu(tester, textScale: 1.6);
    await tester.ensureVisible(_row('Tools'));
    await tester.tap(_row('Tools'));
    await tester.pumpAndSettle();
    expect(find.text('Comment history'), findsOneWidget);
    expect(find.text('Downloads'), findsNothing);
    expect(tester.getRect(_row('Comment history')).right, lessThan(410));
    expect(tester.takeException(), isNull);

    await tester.tap(_row('Tools'));
    await tester.pumpAndSettle();
    expect(find.text('Downloads'), findsOneWidget);
    expect(find.text('Comment history'), findsNothing);
  });

  testWidgets('dismisses the menu before opening the existing destination', (
    tester,
  ) async {
    await _openMenu(tester);
    await tester.tap(_row('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Settings destination'), findsOneWidget);
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(find.text('Current feed'), findsOneWidget);
    expect(find.text('Downloads'), findsNothing);
  });
}
