import 'dart:async';

import 'package:yuri/common/widgets/desktop_side_panel.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/models/common/member/archive_order_type_app.dart';
import 'package:yuri/models_new/space/space_archive/data.dart';
import 'package:yuri/models_new/space/space_archive/item.dart';
import 'package:yuri/pages/video/member/desktop_uploads.dart';
import 'package:yuri/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Settings extends Fake implements Box<dynamic> {
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => defaultValue;
}

LoadingState<SpaceArchiveData> _page(
  int newest,
  int oldest, {
  bool newer = false,
  bool older = false,
}) => Success(
  SpaceArchiveData(
    count: 100,
    hasPrev: newer,
    hasNext: older,
    item: [
      for (int i = newest; i >= oldest; i--)
        SpaceArchiveItem.fromJson({
          'title': 'Upload $i',
          'param': '$i',
          'bvid': 'BV$i',
          'first_cid': i,
        }),
    ],
  ),
);

Widget _app({required int current, required UploaderPageLoader load}) =>
    GetMaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDesktopSidePanel(
              context,
              routeName: '/video/uploader',
              halfWidth: true,
              builder: (context) => DesktopUploaderArchive(
                aid: '$current',
                bvid: 'BV$current',
                load: load,
                buildRow: (item, active) => Center(
                  child: Text(
                    item.title,
                    key: active ? const ValueKey('current') : null,
                  ),
                ),
              ),
            ),
            child: const Text('Open uploader'),
          ),
        ),
      ),
    );

Future<void> _open(
  WidgetTester tester,
  int current,
  UploaderPageLoader load,
) async {
  await tester.pumpWidget(_app(current: current, load: load));
  await tester.tap(find.text('Open uploader'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GStorage.setting = _Settings());
  tearDown(Get.reset);

  testWidgets('half-window panel centres video without changing newest order', (
    tester,
  ) async {
    final requests = <String?>[];
    await _open(tester, 90, (
      order, {
      aid,
      newer = false,
      inclusive = false,
    }) async {
      expect(order, equals(ArchiveOrderTypeApp.pubdate));
      requests.add(aid);
      return _page(100, 81, older: true);
    });
    expect(requests, [null]);
    final list = find.byType(CustomScrollView);
    final bounds = tester.getRect(list);
    expect(bounds.left, 400);
    expect(bounds.width, 400);
    final sort = find.ancestor(
      of: find.byIcon(Icons.sort),
      matching: find.byWidgetPredicate((widget) => widget is TextButton),
    );
    expect(tester.getRect(sort).right, closeTo(bounds.right - 6, 1));
    expect(
      tester.getCenter(find.text('Upload 90')).dy,
      closeTo(bounds.center.dy, 1),
    );
    expect(
      tester.getCenter(find.text('Upload 91')).dy,
      lessThan(bounds.center.dy),
    );
    expect(
      tester.getCenter(find.text('Upload 89')).dy,
      greaterThan(bounds.center.dy),
    );
    await tester.tap(find.byIcon(Icons.vertical_align_top));
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(find.text('Upload 100')).dy,
      closeTo(bounds.top + 56, 1),
    );
    await tester.tap(find.byIcon(Icons.my_location_outlined));
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(find.text('Upload 90')).dy,
      closeTo(bounds.center.dy, 1),
    );
    await tester.tapAt(const Offset(30, 150));
    await tester.pumpAndSettle();
    expect(find.byType(DesktopUploaderArchive), findsNothing);
  });

  testWidgets(
    'deep link fetches adjacent newer posts, can still go to latest',
    (tester) async {
      final calls = <(String?, bool, bool)>[];
      await _open(tester, 30, (
        order, {
        aid,
        newer = false,
        inclusive = false,
      }) async {
        calls.add((aid, newer, inclusive));
        if (aid == null) return _page(100, 81, older: true);
        if (inclusive) return _page(30, 11, newer: true, older: true);
        return _page(50, 30, newer: true, older: true);
      });
      expect(calls, [
        (null, false, false),
        ('30', false, true),
        ('30', true, false),
      ]);
      final list = find.byType(CustomScrollView);
      expect(
        tester.getCenter(find.text('Upload 30')).dy,
        closeTo(tester.getCenter(list).dy, 1),
      );
      expect(find.text('Upload 31'), findsOneWidget);
      expect(find.text('Upload 29'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.vertical_align_top));
      await tester.pumpAndSettle();
      expect(find.text('Upload 100'), findsOneWidget);
      expect(calls.last, (null, false, false));
    },
  );

  testWidgets(
    'when first page ends on current video, older page fills viewport',
    (tester) async {
      final calls = <String?>[];
      await _open(tester, 81, (
        order, {
        aid,
        newer = false,
        inclusive = false,
      }) async {
        calls.add(aid);
        return aid == null
            ? _page(100, 81, older: true)
            : _page(81, 61, older: true);
      });
      expect(calls, [null, '81']);
      expect(
        tester.getCenter(find.text('Upload 81')).dy,
        closeTo(tester.getCenter(find.byType(CustomScrollView)).dy, 1),
      );
      expect(find.text('Upload 80'), findsOneWidget);
    },
  );

  testWidgets(
    'failed anchor lookup falls back to latest instead of hiding posts',
    (tester) async {
      await _open(
        tester,
        30,
        (order, {aid, newer = false, inclusive = false}) async => aid == null
            ? _page(100, 81, older: true)
            : const Error('not found'),
      );
      expect(find.text('Upload 100'), findsOneWidget);
      expect(find.byKey(const ValueKey('current')), findsNothing);
      await tester.tap(find.text('Newest'));
      await tester.pumpAndSettle();
      expect(find.text('Most viewed'), findsOneWidget);
      expect(find.byIcon(Icons.my_location_outlined), findsNothing);
    },
  );

  testWidgets(
    'pagination keeps the visible row while prepending, and late pages cannot replace a new sort',
    (tester) async {
      final next = Completer<LoadingState<SpaceArchiveData>>();
      final latest = Completer<LoadingState<SpaceArchiveData>>();
      var backwards = 0;
      await _open(tester, 30, (
        order, {
        aid,
        newer = false,
        inclusive = false,
      }) async {
        if (order == .click) return _page(50, 31);
        if (aid == null) return _page(100, 81, older: true);
        if (inclusive) return _page(30, 11, newer: true, older: true);
        if (newer) {
          backwards++;
          return backwards == 1 ? _page(50, 31, newer: true) : latest.future;
        }
        return next.future;
      });
      final list = find.byType(CustomScrollView);
      final scroll = tester.widget<CustomScrollView>(list).controller!
        ..jumpTo(0);
      await tester.pump();
      final originalY = tester.getCenter(find.text('Upload 50')).dy;
      latest.complete(_page(70, 50, newer: true));
      await tester.pumpAndSettle();
      expect(backwards, 2);
      expect(
        tester.getCenter(find.text('Upload 50')).dy,
        closeTo(originalY, 1),
      );
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pump();
      await tester.tap(find.text('Newest'));
      await tester.pumpAndSettle();
      next.complete(_page(10, 1));
      await tester.pumpAndSettle();
      expect(find.text('Most viewed'), findsOneWidget);
      expect(find.text('Upload 50'), findsOneWidget);
      expect(scroll.offset, 0);
    },
  );
}
