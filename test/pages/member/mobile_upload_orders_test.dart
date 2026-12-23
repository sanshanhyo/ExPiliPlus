import 'dart:async';

import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/member/archive_order_type_app.dart';
import 'package:ex_piliplus/models_new/space/space/tab2.dart';
import 'package:ex_piliplus/models_new/space/space_archive/data.dart';
import 'package:ex_piliplus/models_new/space/space_archive/item.dart';
import 'package:ex_piliplus/pages/member_contribute/view.dart';
import 'package:ex_piliplus/pages/member_video/controller.dart';
import 'package:ex_piliplus/pages/member_video/mobile_upload_orders.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Feed extends MemberVideoCtr {
  _Feed(ArchiveOrderTypeApp value)
    : super(type: .video, mid: 1001, seasonId: null, seriesId: null) {
    order = value;
    page = 0;
  }
  final calls = <Completer<LoadingState<SpaceArchiveData>>>[];
  @override
  Future<LoadingState<SpaceArchiveData>> customGetData() {
    calls.add(Completer<LoadingState<SpaceArchiveData>>());
    return calls.last.future;
  }

  void succeed(int next) {
    calls.last.complete(
      Success(
        SpaceArchiveData(
          next: next,
          count: 75,
          hasNext: true,
          item: [
            SpaceArchiveItem.fromJson({
              'title': 'video-$next',
              'param': '$next',
            }),
          ],
        ),
      ),
    );
  }
}

void main() {
  testWidgets(
    'rapid order switching coalesces and retains per-feed pagination',
    (tester) async {
      final latest = _Feed(.pubdate);
      final popular = _Feed(.click);
      final orders = MobileUploadOrders(
        latest,
        (_) => popular,
        onFailure: () => fail('unexpected failure'),
      );
      addTearDown(orders.dispose);
      final init = latest.ensureFirstPage();
      latest.succeed(20);
      await init;
      final more = latest.onLoadMore();
      final first = orders.select(.click);
      await tester.pump(const Duration(milliseconds: 249));
      expect(orders.showLoading, isFalse);
      expect(orders.visible, latest);
      await tester.pump(const Duration(milliseconds: 1));
      expect(orders.showLoading, isTrue);
      await orders.select(.pubdate);
      expect(orders.showLoading, isFalse);
      final second = orders.select(.click);
      expect(popular.calls.length, 1);
      popular.succeed(25);
      await Future.wait([first, second]);
      expect(orders.visible, popular);
      latest.succeed(40);
      await more;
      expect(orders.visible.next, 25);
      await orders.select(.pubdate);
      expect(orders.visible.lastAid, '40');
      expect(orders.visible.page, 2);
      expect(orders.visible.loadingState.value.dataOrNull, hasLength(2));
      await orders.select(.click);
      expect(orders.visible.page, 1);
      expect(popular.calls.length, 1);
      expect(latest.calls.length, 2);
    },
  );
  testWidgets('failed target does not replace the displayed list and retries', (
    tester,
  ) async {
    var failures = 0;
    final latest = _Feed(.pubdate);
    final popular = _Feed(.click);
    final orders = MobileUploadOrders(
      latest,
      (_) => popular,
      onFailure: () => failures++,
    );
    addTearDown(orders.dispose);
    final first = orders.select(.click);
    popular.calls.last.complete(const Error('offline'));
    await first;
    expect(orders.visible, latest);
    expect(orders.selected, ArchiveOrderTypeApp.pubdate);
    expect(failures, 1);
    final retry = orders.select(.click);
    popular.succeed(20);
    await retry;
    expect(orders.visible, popular);
    expect(popular.calls.length, 2);
  });
  testWidgets(
    'category picker shows current count and opens the full list of choices',
    (tester) async {
      int? choice;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 155,
              child: MemberUploadPicker(
                items: const [
                  SpaceTab2Item(title: 'Videos', param: 'video'),
                  SpaceTab2Item(title: 'Articles', param: 'article'),
                  SpaceTab2Item(title: 'Series', param: 'series'),
                ],
                index: 0,
                count: 70,
                onSelected: (index) => choice = index,
              ),
            ),
          ),
        ),
      );
      expect(find.text('70'), findsOneWidget);
      await tester.tap(find.text('Videos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Series'));
      await tester.pumpAndSettle();
      expect(choice, 2);
    },
  );
}
