import 'dart:typed_data';

import 'package:ex_piliplus/common/widgets/progress_bar/video_progress_indicator.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models_new/history/list.dart';
import 'package:ex_piliplus/pages/pgc/widgets/desktop_pgc_rows.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);
  testWidgets(
    'continue shelf pages horizontally and displays playback progress',
    (tester) async {
      final items = List.generate(
        9,
        (i) => HistoryItemModel.fromJson({
          'title': 'Movie $i',
          'show_title': 'Episode $i',
          'duration': 120,
          'progress': 60,
          'cover': '',
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: DesktopPgcContinueRow(items: items, inset: 16)),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<VideoProgressIndicator>(
              find.byType(VideoProgressIndicator).first,
            )
            .progress,
        .5,
      );
      final first = find.text('Movie 0').hitTestable();
      expect(first, findsOneWidget);
      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pumpAndSettle();
      expect(first, findsNothing);
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      expect(first, findsOneWidget);
    },
  );
}
