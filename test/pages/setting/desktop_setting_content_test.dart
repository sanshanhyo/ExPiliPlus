import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/enum_with_label.dart';
import 'package:ex_piliplus/pages/setting/desktop/desktop_setting_content.dart';
import 'package:ex_piliplus/pages/setting/desktop/desktop_setting_number.dart';
import 'package:ex_piliplus/pages/setting/desktop/desktop_setting_surfaces.dart';
import 'package:ex_piliplus/pages/setting/desktop/desktop_settings_catalog.dart';
import 'package:ex_piliplus/pages/setting/models/model.dart';
import 'package:ex_piliplus/pages/setting/models/setting_preference_reset.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _SettingsBox implements Box<dynamic> {
  final valuesByKey = <dynamic, dynamic>{};

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      valuesByKey[key] ?? defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async {
    valuesByKey[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

enum _ReadingLayout implements EnumWithLabel {
  standard('Standard'),
  compact('Compact'),
  ;

  const _ReadingLayout(this.label);

  @override
  final String label;
}

Widget _app(Widget body, {double textScale = 1}) => MaterialApp(
  locale: const Locale('en'),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: appLocalizationsDelegates,
  theme: ThemeData.dark(),
  home: Scaffold(
    body: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: body,
        ),
      ),
    ),
  ),
);

void main() {
  final store = _SettingsBox();
  setUpAll(() => GStorage.setting = store);
  setUp(store.valuesByKey.clear);

  testWidgets(
    'a precise control previews edits and rejects out of range input',
    (
      tester,
    ) async {
      final writes = <double>[];
      await tester.pumpWidget(
        _app(
          DesktopSettingNumber(
            label: 'Opacity',
            value: .55,
            min: 0,
            max: 1,
            factor: 100,
            suffix: '%',
            onChanged: writes.add,
            preview: (_, value) => Text('Sample $value'),
          ),
        ),
      );
      final field = find.byType(TextField);
      await tester.enterText(field, '82');
      await tester.pump();
      expect(find.text('Sample 0.82'), findsOneWidget);
      expect(writes, isEmpty);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(writes, [.82]);

      await tester.enterText(field, '140');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(writes, [.82]);
      expect(
        tester.widget<TextField>(field).controller?.text,
        '82',
      );
    },
  );

  testWidgets(
    'a revealed advanced row is visible and category reset confirms',
    (
      tester,
    ) async {
      var resets = 0;
      final category = DesktopSettingsCategory(
        id: .general,
        group: .application,
        title: 'General',
        icon: Icons.tune,
        sections: [
          DesktopSettingsSection(
            id: 'test',
            title: 'Network',
            entries: [
              DesktopSettingsEntry(
                id: 'test-advanced',
                title: 'Retry delay',
                subtitle: 'How long to wait before retrying',
                isAdvanced: true,
                builder: (_) => const Text('500 ms'),
                reset: SettingPreferenceReset(
                  isModified: () => resets == 0,
                  restore: (_) async => resets++,
                ),
              ),
            ],
          ),
        ],
      );
      Widget host({String? reveal}) => _app(
        DesktopSettingContent(
          category: category,
          rowKey: ValueKey.new,
          revealedEntryId: reveal,
        ),
      );
      await tester.pumpWidget(host());
      expect(find.text('Retry delay'), findsNothing);
      await tester.pumpWidget(host(reveal: 'test-advanced'));
      await tester.pumpAndSettle();
      expect(find.text('Retry delay'), findsOneWidget);
      expect(find.text('How long to wait before retrying'), findsOneWidget);
      expect(find.text('500 ms'), findsOneWidget);
      await tester.tap(find.text('Restore defaults in this category'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(resets, 0);
      await tester.tap(find.text('Restore defaults in this category'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(resets, 1);
    },
  );

  testWidgets('a short enum shares the inline segmented control', (
    tester,
  ) async {
    var selected = _ReadingLayout.standard;
    await tester.pumpWidget(
      _app(
        DesktopSettingCard(
          children: [
            DesktopSettingRow(
              entry: DesktopSettingsEntry(
                id: 'readingLayout',
                title: 'Reading layout',
                model: PopupModel<_ReadingLayout>(
                  title: 'Reading layout',
                  value: () => selected,
                  items: _ReadingLayout.values,
                  labelBuilder: (option) => '${option.label} mode',
                  onSelected: (option, refresh) {
                    selected = option;
                    refresh();
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
    expect(
      find.byWidgetPredicate((item) => item is SegmentedButton),
      findsOneWidget,
    );
    await tester.tap(find.text('Compact mode'));
    await tester.pumpAndSettle();
    expect(selected, _ReadingLayout.compact);
  });

  testWidgets(
    'the motion preview renders within a narrow scaled setting page',
    (
      tester,
    ) async {
      final defaultTransition = Get.defaultTransition;
      Get.rootController.defaultTransition = Transition.cupertino;
      addTearDown(() {
        Get.rootController.defaultTransition = defaultTransition;
      });
      await tester.binding.setSurfaceSize(const Size(270, 500));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _app(
          const DesktopSettingCard(
            children: [
              DesktopSettingRow(
                entry: DesktopSettingsEntry(
                  id: SettingBoxKey.pageTransition,
                  title: 'Page transitions',
                ),
              ),
            ],
          ),
          textScale: 1.5,
        ),
      );
      expect(find.byType(DropdownButton<Transition>), findsOneWidget);
      await tester.tap(find.byTooltip('Preview'));
      await tester.pump(const Duration(milliseconds: 160));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
