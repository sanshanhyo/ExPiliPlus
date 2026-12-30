import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/pages/login/account_switch_dialog.dart';

void main() {
  Future<void> open(
    WidgetTester tester,
    List<int> initial,
    ValueChanged<List<int>?> saved,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => saved(
                await showDialog<List<int>>(
                  context: context,
                  builder: (_) => AccountSwitchDialog(
                    assignments: initial,
                    ids: const [101, 202, 0],
                    mainName: 'First',
                  ),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('mixed roles require an explicit quick choice', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 560));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final initial = [101, 0, 202, 101];
    List<int>? result;
    await open(tester, initial, (value) => result = value);
    expect(find.byType(DropdownButtonFormField<int>), findsNWidgets(4));
    await tester.tap(find.text('Quick'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.tap(find.byKey(const ValueKey(202)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(result, [202, 202, 202, 202]);
    expect(initial, [101, 0, 202, 101]);
  });

  testWidgets('cancel discards the edited draft', (tester) async {
    final initial = [101, 101, 101, 101];
    List<int>? result = [];
    await open(tester, initial, (value) => result = value);
    expect(find.text('First  (UID 101)'), findsOneWidget);
    await tester.tap(find.text('Anonymous'));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(initial, [101, 101, 101, 101]);
  });
}
