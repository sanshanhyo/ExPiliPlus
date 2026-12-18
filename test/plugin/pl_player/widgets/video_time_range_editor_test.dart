import 'package:ex_piliplus/common/widgets/pair.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/plugin/pl_player/widgets/video_time_range_editor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'animated screenshot range still supports current and video bounds',
    (
      tester,
    ) async {
      final range = Pair(first: 5.0, second: 10.0);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: Scaffold(
            body: VideoTimeRangeEditor(
              range: range,
              currentPos: () => 12.5,
              videoDuration: 60,
            ),
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.first_page));
      await tester.pump();
      expect(range.first, 0);
      expect(range.second, 10);

      await tester.tap(find.byIcon(Icons.last_page));
      await tester.pump();
      expect(range.second, 60);

      await tester.tap(find.byIcon(Icons.my_location).first);
      await tester.pump();
      expect(range.first, 12.5);
      expect(range.second, 60);

      await tester.tap(find.byIcon(Icons.my_location).last);
      await tester.pump();
      expect(range.second, 12.5);
      expect(tester.takeException(), isNull);
    },
  );
}
