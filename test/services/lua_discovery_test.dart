import 'dart:async';
import 'dart:io';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/pages/common/filtered_page_footer.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/common/account_type.dart';
import 'package:yuri/models/dynamics/result.dart';
import 'package:yuri/models_new/fav/fav_detail/media.dart';
import 'package:yuri/models_new/history/data.dart';
import 'package:yuri/models_new/history/history.dart';
import 'package:yuri/models_new/history/list.dart';
import 'package:yuri/models_new/later/data.dart';
import 'package:yuri/models_new/later/list.dart';
import 'package:yuri/models_new/live/live_feed_index/data.dart';
import 'package:yuri/pages/common/common_list_controller.dart';
import 'package:yuri/services/lua/lua_content.dart';
import 'package:yuri/services/lua/lua_contract.dart';
import 'package:yuri/services/lua/lua_discovery.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/accounts/account.dart';

class _Pages extends CommonListController<LaterData, LaterItemModel>
    with LuaDiscoveryPaging {
  _Pages(this.host);
  final LuaService host;
  final requested = <int>[];

  @override
  Future<LoadingState<LaterData>> customGetData() {
    requested.add(page);
    return LuaDiscovery.display(
      Future.value(
        Success(LaterData(count: 6, list: [LaterItemModel(aid: page)])),
      ),
      'watchLater',
      service: host,
    );
  }

  @override
  List<LaterItemModel>? getDataList(LaterData response) =>
      discoveryRows(response, response.list);

  @override
  void checkIsEnd(int length) {
    if (serverLength(length) >= 6) isEnd = true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LuaService host;
  late Directory temp;
  final main = Accounts.main, heartbeat = Accounts.heartbeat;
  late List<Object?> Function(Map<String, Object?>) decide;
  late List<Map<String, Object?>> calls;

  setUp(() async {
    calls = [];
    temp = await Directory.systemTemp.createTemp('discovery-test-');
    host = LuaService.forTesting((name, hook, input) async {
      if (hook.isEmpty) {
        return {
          'id': name,
          'name': name,
          'api': 1,
          'hooks': ['content'],
          'contentSources': [name],
          'permissions': ['content.read', luaContentSources[name]],
        };
      }
      calls.add(input);
      return decide(input);
    });
    await host.init(temp.path);
    host.bindLibrary(
      scope: 'discovery.A',
      read: (_) async => throw StateError('Unexpected snapshot'),
    );
    final login = LoginAccount(DefaultCookieJar(), null, null);
    Accounts.accountMode[AccountType.main.index] = login;
    Accounts.accountMode[AccountType.heartbeat.index] = login;
  });
  tearDown(() async {
    Accounts.accountMode[AccountType.main.index] = main;
    Accounts.accountMode[AccountType.heartbeat.index] = heartbeat;
    await host.flush();
    host.dispose();
    await temp.delete(recursive: true);
  });
  Future<void> enable(String name) async {
    await host.save(name);
    await host.setEnabled(name, true, approved: true);
  }

  test('disabled source returns the exact original request', () {
    final raw = Future<LoadingState<LaterData>>.value(Success(LaterData()));
    expect(LuaDiscovery.display(raw, 'watchLater', service: host), same(raw));
    expect(calls, isEmpty);
  });

  test(
    'private history uses raw server tail even after filtering and scoring',
    () async {
      await enable('history');
      final rows = List.generate(
        3,
        (i) => HistoryItemModel(
          history: History(oid: i + 1, business: 'archive'),
          authorMid: 9,
          uri: 'private',
          viewAt: 100 - i,
          progress: i,
          title: 'item $i',
        ),
      );
      decide = (_) => [
        true,
        {'score': 5, 'badge': 'ok'},
        false,
      ];
      final data = (await LuaDiscovery.display(
        Future.value(Success(HistoryData(list: rows))),
        'history',
        historyAccount: Accounts.heartbeat,
        service: host,
      )).data;
      expect(data.list, [rows[1], rows[0]]);
      expect(LuaDiscovery.historyTail(data), same(rows[2]));
      expect(LuaDiscovery.removed(data), 1);
      expect(LuaContent.badge(rows[1], service: host), 'ok');
      expect(calls.single.toString(), isNot(contains('private')));
      expect((calls.single['items'] as List)[1], containsPair('viewedAt', 99));
      data.list!.remove(rows[1]);
      expect(rows, hasLength(3));
    },
  );

  test(
    'incognito history never falls back to a logged-in main account',
    () async {
      await enable('history');
      Accounts.accountMode[AccountType.heartbeat.index] = AnonymousAccount();
      final raw = Future<LoadingState<HistoryData>>.value(
        Success(HistoryData()),
      );
      expect(
        LuaDiscovery.display(
          raw,
          'history',
          historyAccount: Accounts.main,
          service: host,
        ),
        same(raw),
      );
      expect(calls, isEmpty);
    },
  );

  test('late page cannot run under a new account', () async {
    await enable('watchLater');
    final raw = Completer<LoadingState<LaterData>>();
    final result = LuaDiscovery.display(
      raw.future,
      'watchLater',
      service: host,
    );
    Accounts.libraryRevision.value++;
    raw.complete(Success(LaterData(list: [LaterItemModel(aid: 7)])));
    expect(await result, isA<Error>());
    expect(calls, isEmpty);
  });
  test(
    'filtered pages consume raw positions and have a bounded refill',
    () async {
      await enable('watchLater');
      final pager = _Pages(host);
      addTearDown(pager.onClose);
      decide = (_) => [false];
      await pager.queryData();
      expect(pager.requested, [1, 2, 3]);
      expect(pager.page, 4);
      expect(pager.isEnd, false);
      decide = (input) => [(input['items'] as List).single['id'] == '6'];
      expect(pager.filteredPagePending, isTrue);
      await pager.onLoadMore();
      expect(pager.requested, [1, 2, 3]);
      await pager.resumeFilteredPage();
      expect(pager.filteredPagePending, isFalse);
      expect(pager.requested, [1, 2, 3, 4, 5, 6]);
      expect(pager.loadingState.value.data!.single.aid, 6);
      expect(pager.isEnd, true);
    },
  );

  testWidgets('the empty private page has a working explicit continuation', (
    tester,
  ) async {
    final pager = _Pages(host);
    addTearDown(pager.onClose);
    await tester.runAsync(() async {
      await enable('watchLater');
      decide = (_) => [false];
      await pager.queryData();
    });
    expect(pager.filteredPagePending, isTrue);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              filteredPageFooter(
                pager,
                const SliverToBoxAdapter(child: Text('empty')),
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('empty'), findsNothing);
    decide = (_) => [true];
    await tester.tap(find.byType(TextButton));
    await tester.pumpAndSettle();
    expect(pager.requested, [1, 2, 3, 4]);
    expect(pager.loadingState.value.data!.single.aid, 4);
    expect(pager.filteredPagePending, isFalse);
  });

  test(
    'scores cannot invent new dynamic activity or unhide adjacent groups',
    () {
      final rows = List.generate(
        4,
        (i) => DynamicItemModel.fromJson({'id_str': '$i'}),
      );
      final ranked = LuaDiscovery.orderPosts(rows, [rows[2], rows[0]]);
      expect(ranked.first, same(rows[2]));
      expect(LuaDiscovery.chronology(ranked), [rows[0], rows[2]]);
      rows.first.modules.moduleFold = ModuleFold.fromJson({
        'ids': ['1', '2'],
      });
      rows[1].visible = rows[2].visible = false;
      final result = LuaDiscovery.orderPosts(rows, [rows[0], rows[2], rows[3]]);
      expect(result, [rows[0], rows[2], rows[3]]);
      expect(rows[0].modules.moduleFold, isNull);
      expect(rows[2].visible, true);
      expect(rows[3].visible, isNull);
    },
  );

  test('live source excludes followed rooms and feed URLs', () async {
    await enable('live');
    final data = LiveIndexData.fromJson({
      'has_more': 1,
      'card_list': [
        {
          'card_type': 'my_idol_v1',
          'card_data': {
            'my_idol_v1': {
              'list': [
                {'roomid': 9, 'uname': 'private'},
              ],
            },
          },
        },
        {
          'card_type': 'small_card_v1',
          'card_data': {
            'small_card_v1': {
              'roomid': 7,
              'uid': 5,
              'uname': 'public',
              'cover': 'secret',
            },
          },
        },
      ],
    });
    decide = (_) => [false];
    final output = await LuaDiscovery.display(
      Future.value(Success(data)),
      'live',
      service: host,
    );
    expect(output.data.cardList, isEmpty);
    expect(output.data.followItem?.cardData?.myIdolV1?.list?.single.roomid, 9);
    expect(calls.single.toString(), isNot(contains('private')));
    expect(calls.single.toString(), isNot(contains('secret')));
    expect(((calls.single['items'] as List).single['owner'] as Map)['id'], '5');
  });

  test(
    'follow rail requires its own permission and same recommendation login',
    () async {
      final original = Accounts.get(AccountType.recommend);
      addTearDown(
        () => Accounts.accountMode[AccountType.recommend.index] = original,
      );
      final data = LiveIndexData.fromJson({
        'card_list': [
          {
            'card_type': 'my_idol_v1',
            'card_data': {
              'my_idol_v1': {
                'list': [
                  {'roomid': 77, 'uid': 7},
                ],
              },
            },
          },
        ],
      });
      final request = Future<LoadingState<LiveIndexData>>.value(Success(data));
      await enable('following');
      decide = (_) => [false];
      Accounts.accountMode[AccountType.recommend.index] = LoginAccount(
        DefaultCookieJar(),
        null,
        null,
      );
      expect(LuaDiscovery.liveRail(request, service: host), same(request));
      expect(calls, isEmpty);
      Accounts.accountMode[AccountType.recommend.index] = Accounts.main;
      await LuaDiscovery.liveRail(request, service: host);
      expect(calls.single['source'], 'following');
      expect(data.followItem?.cardData?.myIdolV1?.list, isEmpty);
    },
  );

  test('publication and collection time remain distinct', () {
    final favorite = LuaDiscovery.favorite(
      FavDetailItemModel.fromJson({
        'type': 2,
        'pubtime': 20,
        'fav_time': 100,
        'cover': 'ignored',
        'bvid': 'BVx',
      }),
    );
    expect(favorite, containsPair('favoritedAt', 100));
    expect(favorite, containsPair('publishedAt', 20));
    expect(favorite, isNot(contains('cover')));
  });
}
