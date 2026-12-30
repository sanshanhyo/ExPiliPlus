import 'dart:io';
import 'dart:typed_data';

import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/pages/setting/mobile_settings_panel.dart';
import 'package:yuri/pages/setting/models/model.dart';
import 'package:yuri/pages/setting/models/style_settings.dart';
import 'package:yuri/pages/setting/widgets/dual_slider_dialog.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/accounts/account.dart';
import 'package:yuri/utils/path_utils.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory directory;

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('mobile-settings-test-');
    appSupportDirPath = directory.path;
    downloadPath = defDownloadPath;
    Hive.init(directory.path);
    // Use Hive's in-memory backend so a widget callback can complete its
    // real box transaction while Flutter's fake clock advances.
    final emptyBox = Uint8List(0);
    GStorage.setting = await Hive.openBox<dynamic>('setting', bytes: emptyBox);
    GStorage.video = await Hive.openBox<dynamic>('video', bytes: emptyBox);
    GStorage.localCache = await Hive.openBox<dynamic>(
      'localCache',
      bytes: emptyBox,
    );
    Accounts.account = await Hive.openBox<LoginAccount>(
      'account',
      bytes: emptyBox,
    );
    await GStorage.setting.put(SettingBoxKey.horizontalScreen, false);
  });

  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  testWidgets('system back returns to results before clearing search', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const GetMaterialApp(
        locale: Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MobileSettingsPanel(),
      ),
    );
    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('mobile-settings-search'));
    await tester.enterText(search, '毛玻璃');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    final page = ModalRoute.of(tester.element(find.text('动画与视觉效果').first))!;
    expect(page.transitionDuration, const Duration(milliseconds: 270));
    expect(page.reverseTransitionDuration, const Duration(milliseconds: 230));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(search).controller!.text, '毛玻璃');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(search).controller!.text, isEmpty);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'phone opens and returns from settings, searches and adapts to wide view',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        const GetMaterialApp(
          locale: Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MobileSettingsPanel(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('category-appearance')));
      await tester.pumpAndSettle();
      expect(find.text('动画与视觉效果'), findsWidgets);
      await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded).first);
      await tester.pumpAndSettle();
      final search = find.byKey(const ValueKey('mobile-settings-search'));
      await tester.enterText(search, '毛玻璃');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ListTile).first);
      await tester.pumpAndSettle();
      expect(find.text('动画与视觉效果'), findsWidgets);
      await tester.binding.setSurfaceSize(const Size(1024, 768));
      await tester.pumpAndSettle();
      expect(find.byType(VerticalDivider), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'column width uses the glass dialog and cancel keeps both widths',
    (tester) async {
      await tester.pumpWidget(
        const GetMaterialApp(
          locale: Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SizedBox.shrink()),
        ),
      );
      final context = tester.element(find.byType(Scaffold));
      final width = styleSettings(context).whereType<NormalModel>().singleWhere(
        (entry) => entry.desktopId == 'cardWidthLimits',
      );
      final initial = [
        GStorage.setting.get(SettingBoxKey.recommendCardWidth),
        GStorage.setting.get(SettingBoxKey.smallCardWidth),
      ];
      var applied = false;
      width.onTap!(context, () => applied = true);
      await tester.pumpAndSettle();
      final dialog = find.byType(DualSliderDialog);
      expect(
        find.ancestor(of: dialog, matching: find.byType(BackdropFilter)),
        findsOneWidget,
      );
      final sliders = find.descendant(
        of: dialog,
        matching: find.byType(Slider),
      );
      expect(sliders, findsNWidgets(2));
      await tester.drag(sliders.first, const Offset(50, 0));
      await tester.tap(find.byType(TextButton).first);
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(applied, isFalse);
      expect([
        GStorage.setting.get(SettingBoxKey.recommendCardWidth),
        GStorage.setting.get(SettingBoxKey.smallCardWidth),
      ], initial);
    },
  );
}
