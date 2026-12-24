import 'dart:typed_data';

import 'package:ex_piliplus/pages/search/widgets/home_search_flight.dart';
import 'package:ex_piliplus/utils/settings_import_schema.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GStorage.setting = await Hive.openBox(
      'search-home-entry',
      bytes: Uint8List(0),
    );
  });
  tearDownAll(Hive.close);

  testWidgets('tap browses, hold types, setting takes effect without remount', (
    tester,
  ) async {
    final choices = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: HomeSearchTrigger(
            borderRadius: BorderRadius.circular(25),
            splashColor: Colors.transparent,
            onOpen: choices.add,
            child: const Text('Search'),
          ),
        ),
      ),
    );
    final field = find.byType(HomeSearchTrigger);
    await tester.tap(field);
    await tester.longPress(field);
    expect(choices, [false, true]);
    await GStorage.setting.put(SettingBoxKey.homeSearchAutoFocus, true);
    await tester.tap(field);
    expect(choices, [false, true, true]);
  });

  test('home search keyboard preference accepts only a boolean', () {
    SettingsImportSchema.validateSettings({
      SettingBoxKey.homeSearchAutoFocus: true,
    });
    expect(
      () => SettingsImportSchema.validateSettings({
        SettingBoxKey.homeSearchAutoFocus: 1,
      }),
      throwsFormatException,
    );
  });
}
