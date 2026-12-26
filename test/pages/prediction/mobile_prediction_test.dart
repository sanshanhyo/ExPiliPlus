import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/prediction/prediction_snapshot.dart';
import 'package:ex_piliplus/pages/prediction/mobile_prediction.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const item = PredictionItem(
    title: '测试题目',
    metadata: '参与人数 24',
    status: '已开奖',
    options: [
      PredictionOption(label: '这是一个比较长的选项名称', percent: 37.5),
      PredictionOption(label: '选项 B', percent: 62.5, isCorrect: true),
    ],
  );

  Widget app(VoidCallback? onOpen) => MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
        child: SingleChildScrollView(
          child: SizedBox(
            width: 280,
            child: MobilePredictionCard(item: item, onOpen: onOpen),
          ),
        ),
      ),
    ),
  );

  testWidgets(
    'mobile prediction card wraps and opens detail without submitting',
    (tester) async {
      var opened = 0;
      await tester.pumpWidget(app(() => opened++));
      expect(find.text('已开奖'), findsOneWidget);
      expect(find.text('37.5%'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_outline_rounded), findsOneWidget);
      expect(
        tester
            .widgetList<GlassProgress>(find.byType(GlassProgress))
            .map((v) => v.value),
        [.375, .625],
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('测试题目'));
      expect(opened, 1);
    },
  );

  testWidgets('detail header does not duplicate interactive options', (
    tester,
  ) async {
    await tester.pumpWidget(app(null));
    expect(find.text(item.title), findsOneWidget);
    expect(find.text(item.metadata), findsOneWidget);
    expect(find.byType(GlassProgress), findsNothing);
    expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
  });
}
