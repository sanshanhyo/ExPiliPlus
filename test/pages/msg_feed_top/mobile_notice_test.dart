import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/msg_feed_top/mobile_notice.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _fixture(List<Widget> children) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: MediaQuery(
      data: const MediaQueryData(
        size: Size(320, 760),
        textScaler: TextScaler.linear(1.5),
      ),
      child: SizedBox(width: 320, child: ListView(children: children)),
    ),
  ),
);

void main() {
  testWidgets('Adjacent notices share a calendar date across page boundaries', (
    tester,
  ) async {
    final today = DateTime.now();
    final yesterday = DateTime(today.year, today.month, today.day - 1, 22);
    await tester.pumpWidget(
      _fixture([
        MobileNotice(name: 'Ada', date: today),
        MobileNotice(name: 'Lin', date: today, previous: today),
        MobileNotice(name: 'Jo', date: yesterday, previous: today),
      ]),
    );
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Yesterday'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'On a narrow screen avatar navigation is separate and long press needs a menu selection',
    (tester) async {
      var opens = 0;
      var profile = 0;
      var deletes = 0;
      await tester.pumpWidget(
        _fixture([
          MobileNotice(
            name: 'A very long username that should wrap across two lines',
            date: DateTime.now(),
            action: 'Replied',
            content: 'Hello',
            quote: 'An older comment',
            muted: true,
            avatar: GestureDetector(
              onTap: () => profile++,
              child: const Icon(Icons.person, size: 45),
            ),
            onTap: () => opens++,
            onDelete: () => deletes++,
          ),
        ]),
      );
      await tester.tap(find.byIcon(Icons.person));
      expect(profile, 1);
      expect(opens, 0);
      await tester.tap(find.text('An older comment'));
      expect(opens, 1);
      await tester.longPress(find.text('Hello'));
      await tester.pumpAndSettle();
      expect(deletes, 0);
      expect(find.text('Copy'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(deletes, 1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('System card preserves rich content and fallback time', (
    tester,
  ) async {
    await tester.pumpWidget(
      _fixture([
        MobileNotice(
          name: 'Account',
          date: systemNoticeDate('unknown'),
          originalTime: 'pending',
          content: 'raw payload',
          systemBody: const Text('Clickable notice'),
        ),
      ]),
    );
    expect(find.text('raw payload'), findsNothing);
    expect(find.text('Clickable notice'), findsOneWidget);
    expect(find.text('pending'), findsOneWidget);
    expect(noticeDate(null), isNull);
    expect(noticeDate(0), isNull);
    expect(systemNoticeDate('2025-11-01 14:25:00')?.minute, 25);
    expect(tester.takeException(), isNull);
  });
}
