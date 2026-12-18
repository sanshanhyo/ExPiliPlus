import 'dart:async';
import 'dart:typed_data';

import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/rcmd_source.dart';
import 'package:ex_piliplus/models/model_video.dart';
import 'package:ex_piliplus/pages/onboarding/view.dart';
import 'package:ex_piliplus/pages/rcmd/controller.dart';
import 'package:ex_piliplus/pages/root/view.dart';
import 'package:ex_piliplus/router/desktop_page_route.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _FeedItem extends BaseVideoItemModel {
  _FeedItem(int id) {
    aid = id;
  }
}

void main() {
  setUpAll(() async {
    GStorage.setting = await Hive.openBox<dynamic>(
      'setting',
      bytes: Uint8List(0),
    );
    GStorage.localCache = await Hive.openBox<dynamic>(
      'localCache',
      bytes: Uint8List(0),
    );
  });
  setUp(() async {
    await GStorage.setting.clear();
    await GStorage.localCache.clear();
  });
  tearDown(Get.reset);
  tearDownAll(Hive.close);

  Widget app(Widget Function(bool guiding) home) => AppMaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    initialRoute: '/',
    getPages: [
      GetPage(
        name: '/',
        page: () => RootPage(homeBuilder: home),
      ),
    ],
  );

  testWidgets(
    'first launch keeps the same protected home mounted beneath one route',
    (tester) async {
      final scroll = ScrollController(initialScrollOffset: 180);
      addTearDown(scroll.dispose);
      var taps = 0;
      var guiding = false;
      final revision = ValueNotifier(0);
      addTearDown(revision.dispose);
      await tester.pumpWidget(
        app((busy) {
          guiding = busy;
          return Material(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
              child: ValueListenableBuilder(
                valueListenable: revision,
                builder: (context, value, _) => ListView.builder(
                  controller: scroll,
                  itemCount: 60,
                  itemExtent: 60,
                  itemBuilder: (_, index) => Text('Feed $value $index'),
                ),
              ),
            ),
          );
        }),
      );
      await tester.pumpAndSettle();
      expect(guiding, isTrue);
      expect(find.byType(OnboardingPage), findsOneWidget);
      expect(
        tester.widget<OnboardingPage>(find.byType(OnboardingPage)).overlay,
        isTrue,
      );
      expect(find.text('Feed 0 4'), findsOneWidget);
      final originalPosition = scroll.position;
      revision.value++;
      await tester.pumpAndSettle();
      expect(find.text('Feed 1 4'), findsOneWidget);
      await tester.tapAt(const Offset(4, 190));
      await tester.pumpAndSettle();
      expect(taps, 0);
      expect(find.byType(OnboardingPage), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('guide-skip')));
      await tester.pumpAndSettle();
      expect(GStorage.localCache.get(LocalCacheKey.onboardingVersion), 1);
      expect(find.byType(OnboardingPage), findsNothing);
      expect(guiding, isFalse);
      expect(scroll.position, same(originalPosition));
      expect(scroll.offset, 180);
      await tester.tapAt(const Offset(4, 190));
      expect(taps, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'back first retreats a step then finishes without duplicating setup',
    (tester) async {
      await tester.pumpWidget(app((_) => const Text('Feed')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('guide-continue')));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('guide-transfer')), findsOneWidget);
      expect(find.byType(OnboardingPage), findsOneWidget);
      expect(GStorage.localCache.get(LocalCacheKey.onboardingVersion), isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(OnboardingPage), findsNothing);
      expect(find.text('Feed'), findsOneWidget);
      expect(GStorage.localCache.get(LocalCacheKey.onboardingVersion), 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('upgrading an existing account starts home directly', (
    tester,
  ) async {
    await GStorage.localCache.put(LocalCacheKey.onboardingVersion, 1);
    await tester.pumpWidget(app((guiding) => Text('Home $guiding')));
    await tester.pumpAndSettle();
    expect(find.text('Home false'), findsOneWidget);
    expect(find.byType(OnboardingPage), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test(
    'cached feed and previous requests are discarded after setup imports',
    () async {
      final first = Completer<LoadingState<List<BaseVideoItemModel>>>();
      final calls = <(RcmdSource, int)>[];
      final controller = RcmdController(
        source: RcmdSource.app,
        minUpFollowerCount: 0,
        useDesktopFeed: true,
        lookupFollowers: (mids, {timeout}) async => {},
        fetchPage: (source, page) async {
          calls.add((source, page));
          if (calls.length == 1) return first.future;
          return Success(List.generate(30, (index) => _FeedItem(index + 50)));
        },
      )..enableSaveLastData = true;
      addTearDown(controller.onClose);
      final old = controller.onRefresh();
      await GStorage.setting.put(
        SettingBoxKey.rcmdSource,
        RcmdSource.web.index,
      );
      final reload = controller.reloadAfterSetup();
      first.complete(Success([_FeedItem(1)]));
      await Future.wait([old, reload]);
      expect(calls, [(RcmdSource.app, 0), (RcmdSource.web, 0)]);
      expect(controller.loadingState.value.dataOrNull?.first.aid, 50);
      expect(controller.desktopCanGoBack.value, isFalse);
    },
  );
}
