import 'dart:typed_data';
import 'dart:ui' show SemanticsAction;

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/common/widgets/video_card/video_card_v.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/models/common/home_tab_type.dart';
import 'package:yuri/models/common/rcmd_source.dart';
import 'package:yuri/models/model_rec_video_item.dart';
import 'package:yuri/models/user/info.dart';
import 'package:yuri/pages/home/view.dart';
import 'package:yuri/pages/hot/controller.dart';
import 'package:yuri/pages/hot/view.dart';

import '../hot/desktop_hot_page_test.dart' show FixtureHotController;

import 'package:yuri/pages/home/widgets/desktop_home_modules.dart';
import 'package:yuri/pages/main/controller.dart';
import 'package:yuri/pages/rcmd/controller.dart';
import 'package:yuri/pages/rcmd/view.dart';
import 'package:yuri/pages/search/widgets/home_search_flight.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/services/account_service.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';

class _Phone extends MainController {
  _Phone() : super(useDesktopNavigation: false, deferStartupActions: true);
  @override
  bool get usePhoneNavigation => true;
  // Exercise both avatar states without querying the live unread-count API.
  @override
  void onChangeAccount(bool isLogin) {}
}

void main() {
  setUp(() async {
    Get.testMode = true;
    Accounts.account = await Hive.openBox('phone-account', bytes: Uint8List(0));
    GStorage.setting = await Hive.openBox('phone-home', bytes: Uint8List(0));
    GStorage.userInfo = await Hive.openBox<UserInfoData>(
      'phone-user',
      bytes: Uint8List(0),
    );
    GStorage.video = await Hive.openBox('phone-video', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox(
      'phone-cache',
      bytes: Uint8List(0),
    );
    await GStorage.setting.putAll({
      SettingBoxKey.tabBarSort: [HomeTabType.rcmd.index],
      SettingBoxKey.hideTopBar: true,
      SettingBoxKey.showRefreshFAB: false,
      SettingBoxKey.dynamicBadgeMode: 0,
      SettingBoxKey.msgBadgeMode: 0,
    });
    StudioLayout.attach(
      GStorage.setting,
      mobile: true,
      tablet: false,
      landscape: false,
    );
    Get
      ..put<AccountService>(AccountService())
      ..put<MainController>(_Phone());
  });
  void registerFeed() {
    Get.put<RcmdController>(
      RcmdController(
          source: RcmdSource.web,
          useDesktopFeed: false,
          minUpFollowerCount: 0,
          fetchPage: (_, page) async => Success(
            List.generate(
              8,
              (i) => RcmdVideoItemModel.fromJson({
                'id': 8 * page + i + 1,
                'goto': 'av',
                'pic': '',
                'title': 'video $page $i',
                'duration': 2,
                'pubdate': 1700000000,
                'owner': {'mid': 8, 'name': 'viewer'},
                'stat': {'view': 1, 'danmaku': 1},
              }),
            ),
          ),
        )
        ..enableSaveLastData = false
        ..savedRcmdTip = true,
    );
  }

  tearDown(() async {
    Get.reset();
    StudioLayout.attach(GStorage.setting, mobile: false);
    await Hive.close();
  });
  testWidgets(
    'hidden recommendations host modules on the first visible channel',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 820);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await GStorage.setting.putAll({
        SettingBoxKey.tabBarSort: [HomeTabType.hot.index],
        SettingBoxKey.showHotRcmd: false,
      });
      await StudioLayout.current.withItems(.home, [
        'header',
        'quick',
        'feed',
        'search',
      ]).save();
      Get.put<HotController>(FixtureHotController([]));
      await tester.pumpWidget(
        const GetMaterialApp(
          locale: Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: HomePage()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(RcmdPage), findsNothing);
      expect(find.byType(HotPage), findsOneWidget);
      expect(find.byKey(const ValueKey<Object>('quick')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(HotPage),
          matching: find.byType(HomeSearchTrigger),
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(find.byIcon(Icons.person_rounded)).dx,
        lessThan(48),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      'phone home retains chrome and scrolls custom rows on $platform',
      (tester) async {
        registerFeed();
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 820);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          GetMaterialApp(
            theme: ThemeData(platform: platform),
            locale: const Locale('zh'),
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: HomePage()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        final avatar = find.byIcon(Icons.person_rounded);
        final field = find.byType(HomeSearchTrigger);
        final cards = find.byType(VideoCardV);
        final original = tester.getTopLeft(avatar);
        final me = tester.getSemantics(find.bySemanticsLabel('我的').first);
        expect(me.rect.width, lessThanOrEqualTo(48));
        expect(me.rect.height, lessThanOrEqualTo(48));
        expect(me.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        final scroll = Get.find<RcmdController>().scrollController;
        expect(original.dx, lessThan(48));
        expect(tester.getTopLeft(field).dx, greaterThan(original.dx));
        expect(find.byType(BackdropFilter), findsWidgets);
        final top = tester.getTopLeft(cards.first).dy;
        await StudioLayout.current.withGap(.home, 5).save();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.getTopLeft(avatar), original);
        expect(find.byType(DesktopHomeModules), findsNothing);
        await StudioLayout.current.withItems(.home, [
          'header',
          'quick',
          'feed',
          'divider',
        ]).save();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.getTopLeft(avatar), original);
        expect(tester.getTopLeft(cards.first).dy, greaterThan(top + 40));
        final before = find.byKey(const ValueKey<Object>('quick'));
        final after = find.byKey(const ValueKey<Object>('divider'));
        final firstTop = tester.getTopLeft(before).dy;
        scroll.jumpTo(35);
        await tester.pump();
        expect(tester.getTopLeft(before).dy, closeTo(firstTop - 35, .01));
        scroll.jumpTo(400);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.getTopLeft(after).dy, lessThan(820));
        scroll.jumpTo(0);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await StudioLayout.current.withItems(.home, [
          'header',
          'search',
          'feed',
        ]).save();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.getTopLeft(avatar), original);
        expect(
          find.descendant(of: find.byType(RcmdPage), matching: field),
          findsOneWidget,
        );
        for (final count in [1, 2, 3, 4]) {
          await StudioLayout.current.withHomeColumns(count).save();
          await tester.pump();
          final firstRow = tester.getTopLeft(cards.first).dy;
          expect(tester.getTopLeft(cards.at(count - 1)).dy, firstRow);
          expect(tester.getTopLeft(cards.at(count)).dy, greaterThan(firstRow));
        }
        Get.find<AccountService>().isLogin.value = true;
        await tester.pump();
        expect(find.byIcon(Icons.notifications_none), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
