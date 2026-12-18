import 'dart:io';

import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/main/widgets/desktop_shortcut_help.dart';
import 'package:ex_piliplus/pages/onboarding/view.dart';
import 'package:ex_piliplus/router/desktop_page_route.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/path_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory temp;
  setUpAll(() async {
    temp = await Directory.systemTemp.createTemp('expiliplus-guide-replay-');
    appSupportDirPath = temp.path;
    downloadPath = defDownloadPath;
    Hive.init(temp.path);
    final bytes = Uint8List(0);
    GStorage.setting = await Hive.openBox('setting', bytes: bytes);
    GStorage.video = await Hive.openBox('video', bytes: bytes);
    GStorage.localCache = await Hive.openBox('localCache', bytes: bytes);
    Accounts.account = await Hive.openBox<LoginAccount>(
      'account',
      bytes: bytes,
    );
    await GStorage.localCache.put(LocalCacheKey.onboardingVersion, 1);
    await GStorage.setting.put(SettingBoxKey.horizontalScreen, false);
  });
  tearDownAll(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });

  for (final viaSearch in [false, true]) {
    testWidgets(
      'reopening from ${viaSearch ? 'search' : 'settings'} keeps the feed '
      'and dismisses the entire settings dialog',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1100, 700));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final scroll = ScrollController();
        addTearDown(scroll.dispose);
        addTearDown(Get.reset);
        const feed = ValueKey('original-feed');
        const settings = ValueKey('desktop-settings-window');
        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        var searchRequests = 0;
        final modifier = Platform.isMacOS
            ? LogicalKeyboardKey.metaLeft
            : LogicalKeyboardKey.controlLeft;
        Future<void> findShortcut() async {
          await tester.sendKeyDownEvent(modifier);
          await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
          await tester.sendKeyUpEvent(modifier);
          await tester.pumpAndSettle();
        }

        await tester.pumpWidget(
          AppMaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            initialRoute: '/',
            getPages: [
              GetPage<void>(
                name: '/',
                page: () => DesktopShortcutScope(
                  page: .home,
                  onFocusSearch: () => searchRequests++,
                  child: Scaffold(
                    body: ListView.builder(
                      key: feed,
                      controller: scroll,
                      itemCount: 100,
                      itemExtent: 48,
                      itemBuilder: (_, index) => Text('Item $index'),
                    ),
                  ),
                ),
              ),
              for (final name in ['/setting', '/settingsSearch', '/onboarding'])
                GetPage<void>(name: name, page: () => const SizedBox()),
            ],
          ),
        );
        await tester.pumpAndSettle();
        scroll.jumpTo(530);
        await tester.pumpAndSettle();
        final original = tester.element(find.byKey(feed));
        Get.toNamed<void>(viaSearch ? '/settingsSearch' : '/setting');
        await tester.pumpAndSettle();
        expect(find.byKey(settings), findsOneWidget);
        if (viaSearch) {
          await tester.enterText(
            find.byKey(const ValueKey('desktop-settings-search')),
            'welcome guide',
          );
          await tester.pumpAndSettle();
        }
        final open = find.text(l10n.settingsOpenOnboarding);
        await tester.ensureVisible(open);
        await tester.tap(open);
        await tester.pump();
        expect(find.byKey(settings), findsNothing);
        await tester.pumpAndSettle();
        expect(find.byType(OnboardingPage), findsOneWidget);
        expect(tester.element(find.byKey(feed)), same(original));
        expect(scroll.offset, 530);
        await findShortcut();
        expect(searchRequests, 0);
        expect(find.byType(OnboardingPage), findsOneWidget);
        if (viaSearch) {
          await tester.binding.handlePopRoute();
        } else {
          await tester.tap(find.byKey(const ValueKey('guide-skip')));
        }
        await tester.pumpAndSettle();
        expect(find.byType(OnboardingPage), findsNothing);
        expect(find.byKey(settings), findsNothing);
        expect(tester.element(find.byKey(feed)), same(original));
        expect(scroll.offset, 530);
        expect(Get.key.currentState!.canPop(), isFalse);
        await findShortcut();
        expect(searchRequests, 1);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
