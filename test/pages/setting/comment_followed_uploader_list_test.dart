import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/setting/models/comment_author_filter_settings.dart';
import 'package:ex_piliplus/pages/setting/pages/comment_followed_uploader_list.dart';
import 'package:ex_piliplus/services/followed_uploader_comment_settings.dart';
import 'package:ex_piliplus/utils/settings_backup.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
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
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final box = _Box();
  setUpAll(() => GStorage.setting = box);
  setUp(box.entriesByKey.clear);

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

  testWidgets('manual UID management validates, deduplicates and removes', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CommentFollowedUploaderListPage(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('空名单关闭'), findsOneWidget);
    await tester.tap(find.byTooltip('添加 UP 主'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '0');
    await tester.tap(find.text('确定'));
    await tester.pump();
    expect(find.text('请输入有效的正整数 UID'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '42');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(FollowedUploaderCommentSettings.targets, {42});
    expect(find.text('42'), findsOneWidget);
    await tester.tap(find.byTooltip('添加 UP 主'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '42');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.text('42'), findsOneWidget);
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
      await tester.pumpWidget(
        MaterialApp(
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
      expect(find.text('42'), findsOneWidget);
    },
  );
}
