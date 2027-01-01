import 'dart:typed_data';

import 'package:flutter/material.dart' show MaterialApp;
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart' hide MaterialApp;
import 'package:yuri/common/widgets/custom_icon.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/pages/video/widgets/sponsor_segment_button.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';

void main() {
  testWidgets('desktop shield follows community opt-in even with no markers', (
    tester,
  ) async {
    final settings = await Hive.openBox<dynamic>(
      'setting',
      bytes: Uint8List(0),
    );
    GStorage.setting = settings;
    addTearDown(settings.close);
    var opens = 0;
    await settings.put(SettingBoxKey.enableBiliSmartSkip, true);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Center(child: SponsorSegmentButton(onPressed: () => opens++)),
        ),
      ),
    );
    final shield = find.byIcon(CustomIcons.shield_play_arrow);
    expect(shield, findsNothing);
    await settings.put(SettingBoxKey.enableSponsorBlock, true);
    await tester.pumpAndSettle();
    expect(shield, findsOneWidget);
    expect(tester.getSize(find.byType(IconButton)), const Size(40, 34));
    await tester.tap(shield);
    expect(opens, 1);
    await settings.put(SettingBoxKey.enableBiliSmartSkip, false);
    await tester.pumpAndSettle();
    expect(shield, findsOneWidget);
    await settings.put(SettingBoxKey.enableSponsorBlock, false);
    await tester.pumpAndSettle();
    expect(shield, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
