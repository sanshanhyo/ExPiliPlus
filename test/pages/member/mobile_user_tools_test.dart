import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models_new/live/live_fans_medal/item.dart';
import 'package:ex_piliplus/models_new/member_guard/guard_top_list.dart';
import 'package:ex_piliplus/pages/fans_medal/view.dart';
import 'package:ex_piliplus/pages/member_guard/view.dart';
import 'package:ex_piliplus/pages/member_profile/view.dart';
import 'package:ex_piliplus/pages/member/widget/medal_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget content) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
      child: Center(child: SizedBox(width: 320, child: content)),
    ),
  ),
);

FansMedalItem _medal(int index, {bool equipped = false}) =>
    FansMedalItem.fromJson({
      'medal': {
        'wearing_status': equipped ? 1 : 0,
        'intimacy': 90,
        'next_intimacy': 200,
      },
      'anchor_info': {'nick_name': '主播的长名字 $index'},
      'uinfo_medal': {
        'name': '勋章$index',
        'level': 23,
        'id': index,
        'ruid': 1000 + index,
        'v2_medal_color_start': '#f0b236ff',
        'v2_medal_color_text': '#151515',
      },
    });

void main() {
  testWidgets(
    'User profile has a single tappable avatar when no image is available',
    (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _app(MobileProfileAvatar(url: '', onTap: () => tapped = true)),
      );
      await tester.tap(find.byIcon(Icons.camera_alt_rounded));
      expect(tapped, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Fan medals show the worn badge once and preserve tile targets', (
    tester,
  ) async {
    final entries = [_medal(1), _medal(2, equipped: true), _medal(3)];
    FansMedalItem? selected, managed, profile;
    await tester.pumpWidget(
      _app(
        CustomScrollView(
          slivers: [
            MobileMedalShelf(
              items: entries,
              onLoadMore: () {},
              onWear: (v) => selected = v,
              onManage: (v) => managed = v,
              onOpen: (v) => profile = v,
            ),
          ],
        ),
      ),
    );
    expect(find.byType(MedalWidget), findsNWidgets(3));
    expect(find.text('佩戴中'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('主播的长名字 2')).dy,
      lessThan(tester.getTopLeft(find.text('主播的长名字 1')).dy),
    );
    await tester.tap(find.text('主播的长名字 2'));
    expect(profile, same(entries[1]));
    expect(selected, isNull);
    await tester.tap(find.byType(MedalWidget).at(1));
    expect(selected, same(entries[0]));
    await tester.longPress(find.byType(MedalWidget).last);
    expect(managed, same(entries[2]));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Guard podium centers first place with narrow and long names', (
    tester,
  ) async {
    final users = List.generate(
      3,
      (i) => GuardItem(uid: i, username: '用户名非常长 $i', face: '', guardLevel: 1),
    );
    GuardItem? selected;
    await tester.pumpWidget(
      _app(
        MobileGuardPodium(
          leaders: users,
          avatar: (url, size, level) => SizedBox.square(dimension: size),
          onOpen: (item) => selected = item,
        ),
      ),
    );
    final first = tester.getCenter(find.text(users[0].username)).dx;
    expect(tester.getCenter(find.text(users[1].username)).dx, lessThan(first));
    expect(
      tester.getCenter(find.text(users[2].username)).dx,
      greaterThan(first),
    );
    await tester.tap(find.text(users[0].username));
    expect(selected, same(users.first));
    expect(tester.takeException(), isNull);
  });
}
