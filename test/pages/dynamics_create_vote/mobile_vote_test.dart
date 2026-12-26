import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/dynamics/vote_model.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/vote.dart';
import 'package:ex_piliplus/pages/dynamics_create_vote/controller.dart';
import 'package:ex_piliplus/pages/dynamics_create_vote/mobile_vote_editor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: MediaQuery(
    data: const MediaQueryData(
      size: Size(320, 760),
      textScaler: TextScaler.linear(1.25),
    ),
    child: child,
  ),
);

void main() {
  test('validation follows pictures, moves whole option and clamps multiple choices', () {
    final c = CreateVoteController(null);
    c.title.value = 'Poll';
    c.options.first.optDesc = 'A';
    c.options.last.optDesc = 'B';
    c.updateCanCreate();
    expect(c.canCreate.value, isTrue);
    c.type.value = 1;
    c.updateCanCreate();
    expect(c.canCreate.value, isFalse);
    c.options.first.imgUrl = 'first.png';
    c.options.last.imgUrl = 'last.png';
    c
      ..reorder(0, 1)
      ..updateCanCreate();
    expect(c.options.first.imgUrl, 'last.png');
    expect(c.options.first.optDesc, 'B');
    expect(c.canCreate.value, isTrue);
    c.options.add(Option(optDesc: 'C', imgUrl: 'c.png'));
    c.choiceCnt.value = 3;
    c.onDel(2);
    expect(c.choiceCnt.value, 2);
    c.onDel(1);
    expect(c.options.length, 2);
    c.options.first.optDesc = '   ';
    c.updateCanCreate();
    expect(c.canCreate.value, isFalse);
  });

  testWidgets(
    'mobile editor adds focused rows and toggles type and multiple choices',
    (tester) async {
      tester.view.physicalSize = const Size(320, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = CreateVoteController(null)..onInit();
      await tester.pumpWidget(
        _app(MobileVoteEditor(controller: controller, pickImage: (_) {})),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Image poll'));
      await tester.pumpAndSettle();
      expect(controller.type.value, 1);
      expect(find.byIcon(Icons.add_photo_alternate_outlined), findsNWidgets(2));
      await tester.tap(find.text('Add option'));
      await tester.pumpAndSettle();
      expect(controller.options.length, 3);
      final input = tester.widget<EditableText>(find.byType(EditableText).last);
      expect(input.focusNode.hasFocus, isTrue);
      await Scrollable.ensureVisible(
        tester.element(find.text('Allow multiple choices')),
        alignment: .45,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Allow multiple choices'));
      await tester.pumpAndSettle();
      expect(controller.choiceCnt.value, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'poll results use the supplied fraction, without sending a vote',
    (tester) async {
      await tester.pumpWidget(
        _app(
          const Scaffold(
            body: SizedBox(
              width: 190,
              child: MobilePollOption(
                label: 'First option in a long list',
                selected: true,
                percentage: .375,
              ),
            ),
          ),
        ),
      );
      expect(find.text('38%'), findsOneWidget);
      expect(
        tester.widget<GlassProgress>(find.byType(GlassProgress)).value,
        .375,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
