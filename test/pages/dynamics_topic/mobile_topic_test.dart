import 'dart:typed_data';

import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models_new/dynamic/dyn_topic_top/top_details.dart';
import 'package:ex_piliplus/models_new/dynamic/dyn_topic_top/topic_item.dart';
import 'package:ex_piliplus/pages/dynamics_select_topic/recent_topics.dart';
import 'package:ex_piliplus/pages/dynamics_select_topic/widgets/mobile_topic_row.dart';
import 'package:ex_piliplus/pages/dynamics_topic/mobile_topic_hero.dart';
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
  test('recent topics keep most recent valid unique ids, per account', () {
    expect(RecentTopics.key(1), isNot(RecentTopics.key(2)));
    final items = RecentTopics.decode([
      null,
      {'name': 'bad'},
      {'id': -1, 'name': 'bad'},
      {'id': 1, 'name': 'new'},
      for (var n = 1; n <= 12; n++) {'id': n, 'name': 'old'},
    ]);
    expect(items.first.name, 'new');
    expect(items.map((e) => e.id), orderedEquals([1, 2, 3, 4, 5, 6, 7, 8]));
    expect(RecentTopics.decode(false), isEmpty);
  });
  test(
    'topic cover is optional, public URL and literal highlight are handled',
    () {
      expect(TopDetails.fromJson({}).cover, isNull);
      expect(
        TopDetails.fromJson({'cover': 'file:///tmp/private'}).cover,
        isNull,
      );
      expect(
        TopDetails.fromJson({
          'topic_item': {
            'name': 'T',
            'id': 1,
            'cover': '//i0.hdslb.com/cover.png',
          },
        }).cover,
        'https://i0.hdslb.com/cover.png',
      );
      final spans = MobileTopicRow.highlight(
        'Hi C++ and c++',
        'c++',
        Colors.red,
      );
      expect(spans.where((s) => s.style != null).map((s) => s.text), [
        'C++',
        'c++',
      ]);
      expect(spans.map((s) => s.text).join(), 'Hi C++ and c++');
    },
  );
  testWidgets(
    'narrow mobile topic rows and hero keep full titles and work without a creator',
    (tester) async {
      final item = TopicItem.fromJson({
        'name': 'topic name ' * 7,
        'id': 9,
        'description': 'Details',
        'view': 122,
        'discuss': 33,
        'fav': 2,
        'like': 5,
      });
      int tapped = 0;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 750),
                textScaler: TextScaler.linear(1.45),
              ),
              child: SizedBox(
                width: 320,
                child: ListView(
                  children: [
                    MobileTopicRow(topic: item, onTap: () => tapped++, rank: 1),
                    MobileTopicHero(
                      detail: TopDetails(topicItem: item),
                      name: item.name,
                      liked: false,
                      saved: false,
                      onLike: () {},
                      onFavorite: () {},
                      onCreator: (_) {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('01'));
      expect(tapped, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
