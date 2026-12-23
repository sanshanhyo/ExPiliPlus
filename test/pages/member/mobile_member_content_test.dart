import 'package:ex_piliplus/models/common/member/archive_order_type_app.dart';
import 'package:ex_piliplus/models_new/space/space/tab2.dart';
import 'package:ex_piliplus/pages/member_contribute/controller.dart';
import 'package:ex_piliplus/pages/member_video/view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test(
    'collections belong to mobile root, remaining upload tabs keep their order',
    () {
      const source = [
        SpaceTab2Item(param: 'video'),
        SpaceTab2Item(param: 'ugcSeason'),
        SpaceTab2Item(param: 'article'),
        SpaceTab2Item(param: 'charging_video'),
      ];
      List<String?> tabs(List<SpaceTab2Item>? entries, {bool mobile = true}) =>
          MemberContributeCtr.resolveItems(
            entries,
            mobile: mobile,
            hasCollections: true,
            videoTitle: '视频',
            collectionTitle: '合集',
          ).map((e) => e.param).toList();
      expect(tabs(source), ['video', 'article', 'charging_video']);
      expect(tabs(null), ['video']);
      expect(tabs([source[1]]), ['video']);
      expect(tabs(source, mobile: false), source.map((e) => e.param).toList());
      expect(tabs([source.first, source.last], mobile: false), [
        'video',
        'charging_video',
        'ugcSeason',
      ]);
    },
  );

  testWidgets('in-place order picker selects most viewed and newest', (
    tester,
  ) async {
    var order = ArchiveOrderTypeApp.pubdate;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, refresh) => MemberUploadSort(
              order: order,
              onSelected: (value) => refresh(() => order = value),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Popular'));
    await tester.pumpAndSettle();
    expect(order, ArchiveOrderTypeApp.click);
    await tester.tap(find.text('Latest'));
    await tester.pumpAndSettle();
    expect(order, ArchiveOrderTypeApp.pubdate);
    expect(tester.takeException(), isNull);
  });
}
