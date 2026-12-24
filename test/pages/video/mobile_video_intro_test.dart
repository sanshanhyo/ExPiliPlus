import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/video/introduction/ugc/widgets/action_item.dart';
import 'package:ex_piliplus/pages/video/introduction/ugc/widgets/mobile_intro_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

void main() {
  testWidgets(
    'mobile description opens below player, expands, copies and closes',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 680));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var copies = 0;
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showMobileIntroSheet(
                context,
                playerHeight: 210,
                title: 'Description',
                onCopy: () => copies++,
                children: List.generate(
                  40,
                  (i) => SizedBox(height: 44, child: Text('line $i')),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final header = find.text('Description');
      expect(tester.getTopLeft(header).dy, greaterThan(210));
      await tester.drag(find.text('line 1'), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(header).dy, lessThan(120));
      await tester.tap(find.byIcon(Icons.copy_rounded));
      expect(copies, 1);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(header, findsNothing);
    },
  );

  testWidgets(
    'borderless actions keep tap, triple and long press distinct',
    (tester) async {
      var selected = 0;
      var started = 0;
      var held = 0;
      await tester.pumpWidget(
        _app(
          SizedBox(
            width: 120,
            child: MobileVideoActions(
              actions: [
                ActionItem(
                  mobile: true,
                  icon: const Icon(Icons.thumb_up),
                  semanticsLabel: 'Like',
                  text: '123',
                  onStartTriple: () => started++,
                  onCancelTriple: ([bool up = false]) {
                    if (up) selected++;
                  },
                ),
                ActionItem(
                  mobile: true,
                  icon: const Icon(Icons.star),
                  semanticsLabel: 'Favorite',
                  text: '456',
                  onLongPress: () => held++,
                  onTap: () => selected++,
                ),
                const ActionItem(
                  mobile: true,
                  icon: Icon(Icons.share),
                  semanticsLabel: 'Share',
                  text: 'Share',
                ),
              ],
            ),
          ),
        ),
      );
      expect(
        tester.getCenter(find.byIcon(Icons.thumb_up)).dy,
        lessThan(tester.getCenter(find.text('123')).dy),
      );
      expect(
        find.descendant(
          of: find.byType(MobileVideoActions),
          matching: find.byType(AnimatedContainer),
        ),
        findsNothing,
      );
      await tester.tap(find.text('123'));
      await tester.pumpAndSettle();
      expect(started, 1);
      expect(selected, 1);
      await tester.longPress(find.text('456'));
      await tester.pumpAndSettle();
      expect(held, 1);
      expect(selected, 1);
      await tester.drag(find.text('123'), const Offset(-120, 0));
      await tester.pumpAndSettle();
      expect(selected, 1);
    },
  );
}
