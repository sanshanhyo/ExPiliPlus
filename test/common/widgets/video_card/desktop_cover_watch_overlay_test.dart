import 'package:ex_piliplus/common/widgets/progress_bar/video_progress_indicator.dart';
import 'package:ex_piliplus/common/widgets/video_card/desktop_cover_watch_overlay.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/services/desktop_watch_history.dart';
import 'package:ex_piliplus/utils/desktop_browsing_preferences.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _CoverSettings extends Fake implements Box<dynamic> {
  bool? coverProgress;

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      key == SettingBoxKey.desktopCoverWatchProgress
      ? coverProgress ?? defaultValue
      : defaultValue;
}

void main() {
  final settings = _CoverSettings();
  setUpAll(() => GStorage.setting = settings);
  testWidgets('updates an existing cover and brightens it on hover', (
    tester,
  ) async {
    final history = DesktopWatchHistory(
      accountId: () => 200,
      fetch: (_, _, _) async => [],
    );
    final hovered = ValueNotifier(false);
    addTearDown(history.dispose);
    addTearDown(hovered.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: Scaffold(
          body: SizedBox(
            width: 240,
            height: 135,
            child: ValueListenableBuilder<bool>(
              valueListenable: hovered,
              builder: (_, isHovered, _) => DesktopCoverWatchOverlay(
                watchKey: 'av:100',
                cid: 90,
                hovered: isHovered,
                history: history,
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(VideoProgressIndicator), findsNothing);

    history.updateFromPlayback(
      mid: 200,
      key: 'av:100',
      cid: 90,
      progress: 28,
      duration: 70,
    );
    await tester.pump();
    final bar = find.byType(VideoProgressIndicator);
    expect(tester.widget<VideoProgressIndicator>(bar).progress, 0.4);
    expect(tester.getRect(bar).bottom, 135);
    expect(find.text('已看完'), findsNothing);

    history.updateFromPlayback(
      mid: 200,
      key: 'av:100',
      cid: 90,
      progress: -1,
      duration: 70,
    );
    await tester.pumpAndSettle();
    final dim = find.byType(AnimatedContainer);
    expect(find.text('已看完'), findsOneWidget);
    expect(
      (tester.widget<AnimatedContainer>(dim).decoration as BoxDecoration).color,
      const Color(0x56000000),
    );
    hovered.value = true;
    await tester.pumpAndSettle();
    expect(
      (tester.widget<AnimatedContainer>(dim).decoration as BoxDecoration).color,
      Colors.transparent,
    );

    settings.coverProgress = false;
    DesktopBrowsingPreferences.onChanged(false);
    await tester.pumpAndSettle();
    expect(find.byType(VideoProgressIndicator), findsNothing);
    expect(find.text('已看完'), findsNothing);

    settings.coverProgress = true;
    DesktopBrowsingPreferences.onChanged(true);
    await tester.pumpAndSettle();
    expect(find.byType(VideoProgressIndicator), findsOneWidget);
  });
}
