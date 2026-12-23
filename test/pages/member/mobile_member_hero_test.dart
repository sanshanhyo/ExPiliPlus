import 'dart:typed_data';

import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models_new/space/space/data.dart';
import 'package:ex_piliplus/pages/member/controller.dart';
import 'package:ex_piliplus/pages/member/widget/mobile_member_hero.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.video = await Hive.openBox('video', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('localCache', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);
  test('Profile and category bar use a continuous fade in either theme', () {
    const tint = Color(0xff242f54);
    for (final surface in const [Color(0xff181b19), Color(0xfff8fbff)]) {
      final header = mobileMemberGradient(tint, surface, to: .4);
      final tabs = mobileMemberGradient(tint, surface, from: .4);
      expect(header.colors.first, tint);
      expect(header.colors.last, tabs.colors.first);
      expect(tabs.colors.last, surface);
      expect(header.colors.last, isNot(surface));
    }
  });

  testWidgets('Header and short tab strip meet across the entire viewport', (
    tester,
  ) async {
    final pin = ValueNotifier(0.0);
    addTearDown(pin.dispose);
    final controller = MemberController(mid: 125);
    final data = SpaceData.fromJson({
      'card': {'mid': '125', 'name': '海边散步日记'},
    });
    var builds = 0;
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 390,
                child: MobileMemberBackdrop(
                  collapse: pin,
                  child: Column(
                    children: [
                      MobileMemberHero(
                        controller: controller,
                        data: data,
                        onMedal: () {},
                      ),
                      MobileMemberFade(
                        child: Builder(
                          builder: (_) {
                            builds++;
                            return const Center(
                              child: SizedBox(width: 96, height: 48),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final original = builds;
      for (final t in [0.0, .25, .5, .75, 1.0]) {
        pin.value = t;
        await tester.pump();
        final fades = find.byType(MobileMemberFade);
        expect(fades, findsNWidgets(2));
        final header = fades.first;
        final bar = fades.last;
        expect(tester.getSize(header).width, 390);
        expect(tester.getSize(bar).width, 390);
        expect(tester.getBottomLeft(header), tester.getTopLeft(bar));
        List<Color> ramp(Finder fade) {
          final box = tester.widget<DecoratedBox>(
            find
                .descendant(of: fade, matching: find.byType(DecoratedBox))
                .first,
          );
          return (box.decoration as BoxDecoration).gradient!.colors;
        }

        expect(ramp(header).last, ramp(bar).first);
        if (t == 1) expect(ramp(bar).first, ramp(bar).last);
        expect(builds, original);
      }
    }
  });

  testWidgets(
    'Compact profile supports long names, biography and relation changes',
    (tester) async {
      final controller = MemberController(mid: 125);
      final bio = '个人简介与投稿内容。' * 15;
      final data = SpaceData.fromJson({
        'card': {
          'mid': '125',
          'name': '海边散步日记' * 5,
          'sign': bio,
          'vip': {'status': 1},
          'fans': 12000,
          'attention': 135,
          'likes': {'like_num': 45600},
        },
      });
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 320,
                child: Builder(
                  builder: (context) => MediaQuery(
                    data: MediaQuery.of(context)
                        .copyWith(textScaler: const TextScaler.linear(1.5)),
                    child: MobileMemberHero(
                      controller: controller,
                      data: data,
                      onMedal: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('UID 125'), findsOneWidget);
      expect(find.byIcon(Icons.add_rounded), findsOneWidget);
      expect(find.byIcon(Icons.bolt_rounded), findsOneWidget);
      expect(tester.widget<Text>(find.text(bio)).maxLines, 2);
      await tester.tap(find.text(bio));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(find.text(bio)).maxLines, isNull);
      controller.relation.value = 4;
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.swap_horiz_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
