import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/dynamics/result.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/additional_panel.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/rich_node_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'timeline goods can scroll to the final product at large text sizes',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
              child: SizedBox(
                width: 320,
                child: TimelineGoods(
                  items: List.generate(
                    3,
                    (i) => GoodItem(
                      name: 'Product $i',
                      price: '¥ 32.9',
                      jumpUrl: 'https://example.org',
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('Product 0').hitTestable(), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(-560, 0));
      await tester.pumpAndSettle();
      expect(find.text('Product 2').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      final context = tester.element(find.byType(TimelineGoods));
      ItemModulesModel.showDynInteraction = false;
      ItemModulesModel.showDynDispute = false;
      final post = DynamicItemModel.fromJson({
        'id_str': '1',
        'type': 'DYNAMIC_TYPE_WORD',
        'modules': {
          'module_dynamic': {
            'desc': {'text': 'a\n\n\nb'},
          },
        },
      });
      String? read(bool timeline) => richNode(
        context,
        theme: Theme.of(context),
        floor: 1,
        isDetail: !timeline,
        isSave: false,
        item: post,
        timeline: timeline,
      )?.toPlainText();
      expect(read(true), 'a\nb');
      expect(read(false), 'a\n\n\nb');
    },
  );
}
