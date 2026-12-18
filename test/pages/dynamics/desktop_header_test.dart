import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/desktop_dynamics_header.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _MemoryBox implements Box<dynamic> {
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => defaultValue;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() => GStorage.setting = _MemoryBox());

  for (final width in [360.0, 535.0, 1350.0]) {
    testWidgets('publish stays immediately before global search at $width', (
      tester,
    ) async {
      final controller = TextEditingController();
      final focus = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);
      tester.view.physicalSize = const Size(1600, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var createCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: DesktopDynamicsHeader(
                  searchController: controller,
                  searchFocus: focus,
                  onCreate: () => createCount++,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final publish = find.byIcon(Icons.add);
      final search = find.byType(TextField);
      expect(
        tester.getRect(publish).right,
        lessThan(tester.getRect(search).left),
      );
      expect(find.byType(TabBar), findsNothing);
      expect(find.text('动态'), findsOneWidget);
      await tester.tap(publish);
      expect(createCount, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
