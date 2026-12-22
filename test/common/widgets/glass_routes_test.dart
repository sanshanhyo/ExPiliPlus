import 'dart:ui' show PointerDeviceKind;
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('glass dialogs, menus and floating sheets preserve results', (
    t,
  ) async {
    late BuildContext anchor;
    int? result;
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              anchor = context;
              return glassPopupButton<int>(
                onSelected: (x) => result = x,
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 1, child: Text('first')),
                  PopupMenuDivider(),
                  PopupMenuItem(value: 2, child: Text('second')),
                ],
                child: const Text('menu'),
              );
            },
          ),
        ),
      ),
    );
    await t.tap(find.text('menu'));
    await t.pumpAndSettle();
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: t.getCenter(find.text('first')));
    await t.pumpAndSettle();
    await mouse.moveTo(t.getCenter(find.text('second')));
    await t.pumpAndSettle();
    expect(find.byType(AnimatedPositioned), findsOneWidget);
    await mouse.removePointer();
    await t.tap(find.text('second'));
    await t.pumpAndSettle();
    expect(result, 2);
    final dialog = showConfirmDialog(
      context: anchor,
      title: const Text('title'),
      content: const Text('body'),
    );
    await t.pumpAndSettle();
    await t.tap(find.byType(TextButton).last);
    await t.pumpAndSettle();
    expect(await dialog, isTrue);
    for (final kind in SheetKind.values) {
      final sheet = showGlassSheet<int>(
        context: anchor,
        kind: kind,
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).pop(3),
          child: const Text('ok'),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('ok'));
      await t.pumpAndSettle();
      expect(await sheet, 3);
    }
  });
}
