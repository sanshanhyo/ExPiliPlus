import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/live_room/widgets/mobile_live_stage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget host(Widget body) => MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
        child: SizedBox(width: 272, height: 312, child: body),
      ),
    ),
  );

  testWidgets(
    'narrow live panel follows swipes and rank without obscuring controls',
    (tester) async {
      var page = 0;
      var ranking = false;
      await tester.pumpWidget(
        host(
          LiveMobileConversation(
            chat: const Center(child: Text('room feed')),
            superChat: const Center(child: Text('highlight feed')),
            rank: IconButton(
              icon: const Icon(Icons.emoji_events_outlined),
              onPressed: () => ranking = true,
            ),
            like: const SizedBox.square(dimension: 44),
            onPage: (value) => page = value,
          ),
        ),
      );
      await tester.tap(find.text('醒目留言'));
      await tester.pumpAndSettle();
      expect(page, 1);
      expect(find.text('highlight feed').hitTestable(), findsOneWidget);
      await tester.drag(find.byType(TabBarView), const Offset(255, 0));
      await tester.pumpAndSettle();
      expect(page, 0);
      await tester.tap(find.byIcon(Icons.emoji_events_outlined));
      expect(ranking, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('long title and username leave back and menu tappable', (
    tester,
  ) async {
    var back = false;
    var menu = false;
    await tester.pumpWidget(
      host(
        LiveMobileAnchor(
          uid: null,
          name: '测试主播' * 12,
          title: '很长的标题' * 20,
          avatar: null,
          cover: '',
          stats: const Text('1,234'),
          follow: const SizedBox(width: 72),
          onBack: () => back = true,
          onProfile: null,
          more: IconButton(
            icon: const Icon(Icons.more_vert),
            onPressed: () => menu = true,
          ),
        ),
      ),
    );
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await tester.tap(find.byIcon(Icons.more_vert));
    expect(back && menu, isTrue);
    expect(tester.takeException(), isNull);
  });
}
