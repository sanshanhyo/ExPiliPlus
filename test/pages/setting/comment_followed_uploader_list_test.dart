import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/setting/models/comment_author_filter_settings.dart';
import 'package:ex_piliplus/pages/setting/pages/comment_followed_uploader_list.dart';
import 'package:ex_piliplus/services/followed_uploader_comment_settings.dart';
import 'package:ex_piliplus/utils/settings_backup.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Box implements Box<dynamic> {
  final entriesByKey = <dynamic, dynamic>{};

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      entriesByKey[key] ?? defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async =>
      entriesByKey[key] = value;

  @override
  Stream<BoxEvent> watch({dynamic key}) => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RouteObserver extends NavigatorObserver {
  Route<dynamic>? lastRoute;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    lastRoute = route;
  }
}

void main() {
  final box = _Box();
  setUpAll(() => GStorage.setting = box);
  setUp(box.entriesByKey.clear);
  tearDown(Get.reset);

  test('empty, invalid and missing lists safely disable the filter', () async {
    for (final value in [null, '', false, 42, <dynamic>[]]) {
      box.entriesByKey[FollowedUploaderCommentSettings.storageKey] = value;
      expect(FollowedUploaderCommentSettings.targets, isEmpty);
    }
    box.entriesByKey[FollowedUploaderCommentSettings.storageKey] = [
      0,
      -1,
      '42',
      42,
      42,
    ];
    expect(FollowedUploaderCommentSettings.targets, {42});
    await FollowedUploaderCommentSettings.setTargets([43, 42, 43, -1]);
    expect(box.entriesByKey[FollowedUploaderCommentSettings.storageKey], [
      42,
      43,
    ]);
  });

  test(
    'setting backup preserves selected UIDs and older backups disable it',
    () {
      final exported = SettingsBackup.prepareExPiliPlusForExport({
        SettingBoxKey.replyFollowedUploaderMids: [42, 43],
      }, {});
      final imported = SettingsBackup.prepareForImport(
        {},
        exPiliPlus: exported,
      );
      expect(imported[SettingBoxKey.replyFollowedUploaderMids], [42, 43]);
      expect(
        SettingsBackup.prepareForImport(
          {},
        )[SettingBoxKey.replyFollowedUploaderMids],
        isEmpty,
      );
      expect(
        SettingsBackup.prepareForImport({
          SettingBoxKey.replyFollowedUploaderMids: [0, -1, '42', 43, 43],
        })[SettingBoxKey.replyFollowedUploaderMids],
        [43],
      );
    },
  );

  test('debug setting defaults off and round trips through backups', () {
    expect(Pref.replyFollowedUploaderDebug, isFalse);
    final exported = SettingsBackup.prepareExPiliPlusForExport({
      SettingBoxKey.replyFollowedUploaderDebug: true,
    }, {});
    expect(
      SettingsBackup.prepareForImport(
        {},
        exPiliPlus: exported,
      )[SettingBoxKey.replyFollowedUploaderDebug],
      isTrue,
    );
    for (final value in [null, 'true', 1, false]) {
      expect(
        SettingsBackup.prepareForImport({
          SettingBoxKey.replyFollowedUploaderDebug: value,
        })[SettingBoxKey.replyFollowedUploaderDebug],
        isFalse,
      );
    }
  });

  testWidgets('debug switch persists across reopening the page', (
    tester,
  ) async {
    Widget page() => const MaterialApp(
      locale: Locale('zh'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: CommentFollowedUploaderListPage(),
    );
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    await tester.tap(find.text('显示过滤统计（调试）'));
    await tester.pumpAndSettle();
    expect(Pref.replyFollowedUploaderDebug, isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    await tester.tap(find.text('显示过滤统计（调试）'));
    await tester.pumpAndSettle();
    expect(Pref.replyFollowedUploaderDebug, isFalse);
  });

  testWidgets('manual UID management validates, deduplicates and removes', (
    tester,
  ) async {
    await tester.pumpWidget(
      GetMaterialApp(
        navigatorObservers: [FlutterSmartDialog.observer],
        builder: FlutterSmartDialog.init(),
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const CommentFollowedUploaderListPage(),
      ),
    );
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CommentFollowedUploaderListPage)),
    );
    expect(
      find.text(l10n.settingsReplyFollowedUploaderFilterHelp),
      findsNothing,
    );
    expect(
      find.text(l10n.settingsReplyFollowedUploaderDebugHelp),
      findsNothing,
    );
    await tester.tap(find.byTooltip('添加 UP 主'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '0');
    await tester.tap(find.text('确定'));
    await tester.pump();
    expect(find.text('请输入有效的正整数 UID'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '42');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(FollowedUploaderCommentSettings.targets, {42});
    expect(find.text('42'), findsOneWidget);
    await tester.tap(find.byTooltip('添加 UP 主'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '42');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.text('42'), findsOneWidget);
    final dismiss = SmartDialog.dismiss(status: SmartStatus.allToast);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await dismiss;
    await tester.tap(find.text('移除'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(FollowedUploaderCommentSettings.targets, {42});
    await tester.tap(find.text('移除'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(FollowedUploaderCommentSettings.targets, isEmpty);
  });

  testWidgets(
    'shared author settings expose the same list without a separate switch',
    (tester) async {
      await FollowedUploaderCommentSettings.setTargets([42]);
      final observer = _RouteObserver();
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [observer],
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) {
                final settings = commentAuthorFilterSettings(context);
                expect(settings, hasLength(3));
                return settings.last.widget;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('按作者关注的 UP 主过滤评论'));
      await tester.pumpAndSettle();
      expect(find.byType(CommentFollowedUploaderListPage), findsOneWidget);
      final route = observer.lastRoute! as PageRoute<dynamic>;
      expect(route, isA<CupertinoPageRoute<void>>());
      expect(route.transitionDuration, greaterThan(Duration.zero));
      expect(route.reverseTransitionDuration, greaterThan(Duration.zero));
      expect(find.text('42'), findsOneWidget);
    },
  );
  testWidgets('iOS entry preserves edge swipe without zoom transition', (
    tester,
  ) async {
    final observer = _RouteObserver();
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.iOS),
        navigatorObservers: [observer],
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) =>
                commentAuthorFilterSettings(context).last.widget,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('按作者关注的 UP 主过滤评论'));
    await tester.pumpAndSettle();
    expect(observer.lastRoute, isA<CupertinoPageRoute<void>>());
    expect(
      (observer.lastRoute! as PageRoute<void>).transitionDuration,
      greaterThan(Duration.zero),
    );
    await tester.dragFrom(const Offset(1, 300), const Offset(700, 0));
    await tester.pumpAndSettle();
    expect(find.byType(CommentFollowedUploaderListPage), findsNothing);
  });
}
