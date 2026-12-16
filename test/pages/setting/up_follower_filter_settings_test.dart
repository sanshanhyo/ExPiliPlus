import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/setting_type.dart';
import 'package:ex_piliplus/pages/setting/models/model.dart';
import 'package:ex_piliplus/pages/setting/models/up_follower_filter_settings.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _SettingsBox implements Box<dynamic> {
  final valuesByKey = <dynamic, dynamic>{};

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      valuesByKey.containsKey(key) ? valuesByKey[key] : defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async {
    valuesByKey[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final box = _SettingsBox();
  setUpAll(() => GStorage.setting = box);
  setUp(box.valuesByKey.clear);

  test('invalid stored thresholds safely disable the filter', () {
    for (final value in [null, -1, '100', 1.5, false]) {
      box.valuesByKey[SettingBoxKey.minUpFollowerCountForRecommend] = value;
      expect(Pref.minUpFollowerCountForRecommend, 0);
    }
    box.valuesByKey[SettingBoxKey.minUpFollowerCountForRecommend] = 1000;
    expect(Pref.minUpFollowerCountForRecommend, 1000);
  });

  testWidgets('both sections share the latest threshold', (tester) async {
    late List<SettingsModel> entries;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) {
            entries = [
              for (final section in [
                SettingType.recommendSetting,
                SettingType.exPiliPlusSetting,
              ])
                section
                    .settings(context)
                    .singleWhere(
                      (entry) => entry.effectiveTitle == '推荐流设定最低 UP 粉丝数',
                    ),
            ];
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(entries.map((entry) => entry.effectiveSubtitle), ['禁用', '禁用']);
    await box.put(SettingBoxKey.minUpFollowerCountForRecommend, 1000);
    // Existing models read the shared stored value instead of a captured copy.
    expect(entries.map((entry) => entry.effectiveSubtitle), [
      '隐藏粉丝数低于 1000 的 UP 主视频',
      '隐藏粉丝数低于 1000 的 UP 主视频',
    ]);
  });

  testWidgets('custom threshold validates, saves and can be disabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => upFollowerFilterSetting(context).widget,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('推荐流设定最低 UP 粉丝数'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '');
    await tester.tap(find.text('确定'));
    await tester.pump();
    expect(find.text('请输入非负整数'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '1000');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(Pref.minUpFollowerCountForRecommend, 1000);
    expect(find.text('隐藏粉丝数低于 1000 的 UP 主视频'), findsOneWidget);
    await tester.tap(find.text('推荐流设定最低 UP 粉丝数'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextFormField>(find.byType(TextFormField)).initialValue,
      '1000',
    );
    await tester.tap(find.text('禁用'));
    await tester.pumpAndSettle();
    expect(Pref.minUpFollowerCountForRecommend, 0);
  });
}
