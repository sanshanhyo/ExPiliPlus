import 'dart:io';

import 'package:yuri/common/widgets/glass_motion.dart';
import 'package:yuri/services/app_font_manager.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/models/common/app_font_family.dart';
import 'package:yuri/pages/setting/widgets/app_font_family_dialog.dart';
import 'package:yuri/utils/path_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late final Directory supportDir;

  setUpAll(() {
    supportDir = Directory.systemTemp.createTempSync('piliplus-font-test-');
    appSupportDirPath = supportDir.path;
  });

  tearDownAll(() {
    supportDir.deleteSync(recursive: true);
  });

  testWidgets('offers downloads before custom fonts can be selected', (
    tester,
  ) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('zh'));
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AppFontFamilyDialog(value: AppFontFamily.system),
      ),
    );

    for (final font in AppFontFamily.values) {
      expect(find.text(font.localizedLabel(l10n)), findsOneWidget);
    }
    expect(find.text('24.8 MB'), findsOneWidget);
    expect(find.text('11.1 MB'), findsOneWidget);
    expect(
      find.byTooltip(l10n.settingsDownloadFont),
      findsNWidgets(AppFontFamily.values.length - 1),
    );

    final radios = tester
        .widgetList<Radio<AppFontFamily>>(
          find.byType(Radio<AppFontFamily>),
        )
        .toList(growable: false);
    expect(
      radios.map((radio) => radio.enabled),
      [true, ...List.filled(AppFontFamily.values.length - 1, false)],
    );
  });

  testWidgets('font download uses the small ring only until total is known', (
    tester,
  ) async {
    final font = AppFontFamily.values.firstWhere((item) => !item.isSystem);
    final progress = AppFontManager.downloadProgressOf(
      font,
    ) as ValueNotifier<AppFontDownloadProgress?>;
    addTearDown(() => progress.value = null);
    progress.value = (received: 0, total: 0);
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AppFontFamilyDialog(value: AppFontFamily.system),
      ),
    );
    expect(tester.getSize(find.byType(GlassMotion)), const Size.square(22));
    progress.value = (received: 30, total: 100);
    await tester.pump();
    expect(find.byType(GlassMotion), findsNothing);
    expect(
      tester
          .widget<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          )
          .value,
      .3,
    );
    progress.value = null;
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
