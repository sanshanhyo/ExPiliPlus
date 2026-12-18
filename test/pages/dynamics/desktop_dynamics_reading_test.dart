import 'dart:async';

import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/dynamics/result.dart';
import 'package:ex_piliplus/pages/dynamics/desktop_controller.dart';
import 'package:ex_piliplus/pages/dynamics/desktop_dynamics_reading.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/desktop_dynamics_feed.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _ReadingStore extends DesktopDynamicsReadingStore {
  final records = <(int, int), Map<String, Object>>{};

  @override
  DesktopDynamicsReading? read(int account, int author) =>
      DesktopDynamicsReading.fromMap(records[(account, author)]);

  @override
  Future<void> write(
    int account,
    int author,
    DesktopDynamicsReading reading,
  ) async {
    records[(account, author)] = reading.toMap();
  }
}

class _MemoryBox implements Box<dynamic> {
  final stored = <Object?, Object?>{};

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      stored[key] ?? defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async {
    stored[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _EmptyAccountBox implements Box<LoginAccount> {
  @override
  bool get isNotEmpty => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

DynamicsDataModel _page(List<int> ids, {String? next}) =>
    DynamicsDataModel.fromJson({'has_more': next != null, 'offset': next})
      ..items = ids.map((id) {
        return DynamicItemModel.fromJson({
          'id_str': '$id',
          'type': 'DYNAMIC_TYPE_WORD',
          'modules': {
            'module_author': {
              'mid': 101,
              'name': '作者$id',
              'face': '',
              'type': 'AUTHOR_TYPE_NORMAL',
              'pub_time': '3分钟前',
            },
            'module_dynamic': {
              'desc': {'text': '动态正文 $id ${'长一点的内容' * (id % 5)}'},
            },
            'module_stat': {
              'forward': {'count': 0},
              'comment': {'count': 0},
              'like': {'count': 0, 'status': false},
            },
          },
        });
      }).toList();

DesktopDynamicsController _controller(
  _ReadingStore store,
  DesktopDynamicsLoader loader, {
  int Function()? accountMid,
}) => DesktopDynamicsController(
  loader: loader,
  readingStore: store,
  accountMid: accountMid ?? () => 1,
  bannedMids: () => {},
  clearUnread: () {},
);

List<String> _ids(DesktopDynamicsController controller) => controller
    .loadingState
    .value
    .dataOrNull!
    .map((item) => item.idStr.toString())
    .toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final settings = _MemoryBox();
  setUp(() => settings.stored.clear());
  setUpAll(() {
    Accounts.account = _EmptyAccountBox();
    GStorage.setting = settings;
    GStorage.localCache = _MemoryBox();
  });

  test('stores positions independently by active account and author', () async {
    final store = _ReadingStore();
    var account = 1;
    final controller = _controller(
      store,
      (mid, offset, banned) async => Success(_page([100, 99])),
      accountMid: () => account,
    );
    addTearDown(controller.onClose);

    await controller.queryData();
    controller.rememberReadingAnchor(
      const DesktopDynamicsAnchor('99', 15, 800),
    );
    await controller.selectAuthor(11);
    controller.rememberReadingAnchor(
      const DesktopDynamicsAnchor('100', 50, 80),
    );
    await controller.selectAuthor(-1);
    expect(controller.desktopRestoreAnchor.value?.id, '99');
    expect(controller.desktopRestoreAnchor.value?.offsetInCard, 15);
    expect(controller.desktopReadingMarker.value, '99');
    expect(store.read(1, 11)?.anchor?.scrollOffset, 80);

    account = 2;
    controller.onChangeAccount(true);
    await controller.queryData();
    expect(controller.desktopReadingMarker.value, isNull);
    expect(controller.desktopRestoreAnchor.value, isNull);
    expect(store.read(2, 11), isNull);
  });

  test(
    'a check offers new updates without changing the list or cursor',
    () async {
      final store = _ReadingStore();
      var latest = 100;
      final controller = _controller(store, (mid, offset, banned) async {
        return Success(_page([latest, latest - 1, latest - 2], next: 'next'));
      });
      addTearDown(controller.onClose);

      await controller.queryData();
      await controller.checkForNewUpdates();
      expect(controller.desktopNewUpdates.value, isNull);

      latest = 102;
      controller.rememberReadingAnchor(
        const DesktopDynamicsAnchor('99', 10, 400),
      );
      await controller.checkForNewUpdates(force: true);
      expect(controller.desktopNewUpdates.value?.count, 2);
      expect(controller.desktopNewUpdates.value?.headId, '102');
      expect(_ids(controller), ['100', '99', '98']);
      expect(controller.offset, 'next');

      await controller.onRefresh();
      expect(_ids(controller), ['102', '101', '100']);
      expect(controller.desktopNewUpdates.value, isNull);
      expect(store.read(1, -1)?.anchor?.id, '102');
    },
  );

  test(
    'a late update check cannot change the notice for another author',
    () async {
      final pending = Completer<LoadingState<DynamicsDataModel>>();
      var sequence = 0;
      final controller = _controller(_ReadingStore(), (mid, offset, banned) {
        if (++sequence == 2) return pending.future;
        return Future.value(Success(_page([100])));
      });
      addTearDown(controller.onClose);

      await controller.queryData();
      final check = controller.checkForNewUpdates(force: true);
      await controller.selectAuthor(11);
      pending.complete(Success(_page([101, 100])));
      await check;

      expect(controller.selectedMid, 11);
      expect(controller.desktopNewUpdates.value, isNull);
    },
  );

  test(
    'can disable anchors and update notices without losing the saved place',
    () async {
      const lastPlace = DesktopDynamicsAnchor('98', 20, 420);
      final store = _ReadingStore();
      await store.write(
        1,
        -1,
        const DesktopDynamicsReading(
          headId: '100',
          anchor: lastPlace,
        ),
      );
      await settings.put(SettingBoxKey.desktopDynamicsReadingMemory, false);
      await settings.put(SettingBoxKey.desktopDynamicsUpdateNotice, false);
      var queries = 0;
      final controller = _controller(store, (mid, offset, banned) async {
        queries++;
        return Success(_page([105, 104, 100, 98]));
      });
      addTearDown(controller.onClose);

      await controller.queryData();
      expect(controller.desktopRestoreAnchor.value, isNull);
      expect(controller.desktopReadingMarker.value, isNull);
      await controller.checkForNewUpdates(force: true);
      expect(queries, 1);
      expect(controller.desktopNewUpdates.value, isNull);

      controller.rememberReadingAnchor(
        const DesktopDynamicsAnchor('104', 5, 80),
      );
      await controller.onRefresh();
      expect(store.read(1, -1)?.anchor?.toMap(), lastPlace.toMap());

      await settings.put(SettingBoxKey.desktopDynamicsReadingMemory, true);
      await controller.selectAuthor(11);
      await controller.selectAuthor(-1);
      expect(controller.desktopRestoreAnchor.value?.toMap(), lastPlace.toMap());
    },
  );

  testWidgets(
    'replacing a first-row card with the reading marker keeps all lanes flush',
    (tester) async {
      tester.view.physicalSize = const Size(1220, 520);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = _controller(
        _ReadingStore(),
        (mid, offset, banned) async =>
            Success(_page(List.generate(90, (index) => 200 - index))),
      );
      addTearDown(controller.onClose);
      await controller.queryData();
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: DesktopDynamicsFeed(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();
      final first = find.byKey(const ValueKey<dynamic>('200'));
      final middle = find.byKey(const ValueKey<dynamic>('199'));
      final last = find.byKey(const ValueKey<dynamic>('198'));
      final original = tester.getTopLeft(middle);
      expect(original.dy, tester.getTopLeft(first).dy);
      expect(original.dy, tester.getTopLeft(last).dy);
      controller.desktopReadingMarker.value = '199';
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(middle).dx, original.dx);
      expect(
        tester.getTopLeft(find.text('上次看到这里')).dy,
        lessThan(original.dy + 20),
      );
      expect(tester.getTopLeft(last).dy, original.dy);
      for (final y in [550.0, 950.0, 1700.0, 3200.0, 0.0]) {
        controller.scrollController.jumpTo(y);
        await tester.pumpAndSettle();
        expect(controller.scrollController.offset, closeTo(y, 1));
      }
      expect(tester.getTopLeft(middle).dx, original.dx);
      expect(tester.getTopLeft(last).dy, original.dy);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'filtered pages pause with continuation visible and save the first real post',
    (tester) async {
      final store = _ReadingStore();
      final offsets = <String?>[];
      final controller = _controller(store, (mid, offset, banned) async {
        offsets.add(offset);
        if (offset == '3') return Success(_page([97]));
        return Success(_page([], next: '${offsets.length}')..loadNext = true);
      });
      addTearDown(controller.onClose);
      await controller.queryData();
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: DesktopDynamicsFeed(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();
      expect(offsets, [null, '1', '2']);
      await tester.tap(find.text('继续加载').hitTestable());
      await tester.pumpAndSettle();
      expect(offsets, [null, '1', '2', '3']);
      expect(_ids(controller), ['97']);
      expect(store.read(1, -1)?.headId, '97');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'restores a saved post beyond the initial batch and returns to latest',
    (
      tester,
    ) async {
      tester.view.physicalSize = const Size(680, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final store = _ReadingStore();
      await store.write(
        1,
        -1,
        const DesktopDynamicsReading(
          headId: '1049',
          anchor: DesktopDynamicsAnchor('1017', -25, 650),
        ),
      );
      final requests = <String?>[];
      final controller = _controller(store, (mid, offset, banned) async {
        requests.add(offset);
        return offset == null
            ? Success(_page(List.generate(25, (i) => 1050 - i), next: 'more'))
            : Success(_page(List.generate(25, (i) => 1025 - i)));
      });
      addTearDown(controller.onClose);
      await controller.queryData();

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: DesktopDynamicsFeed(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();
      expect(requests, [null, 'more']);
      expect(controller.desktopRestoreAnchor.value, isNull);
      expect(controller.scrollController.offset, greaterThan(1500));
      expect(
        tester.getTopLeft(find.text('上次看到这里')).dy,
        inInclusiveRange(16, 55),
      );
      expect(find.text('有 1 条新动态 · 回到最新'), findsOneWidget);

      await tester.tap(find.text('有 1 条新动态 · 回到最新'));
      await tester.pumpAndSettle();
      expect(controller.scrollController.offset, 0);
      expect(find.text('有 1 条新动态 · 回到最新'), findsNothing);
      expect(store.read(1, -1)?.headId, '1050');

      controller.scrollController.jumpTo(900);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 150));
      final saved = store.read(1, -1)!.anchor!;
      expect(saved.id, isNot('1050'));
      expect(saved.scrollOffset, 900);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
