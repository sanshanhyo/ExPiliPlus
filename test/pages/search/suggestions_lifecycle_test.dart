import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/pages/search/controller.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';

class _Suggestions implements HttpClientAdapter {
  final requests = <String, Completer<ResponseBody>>{};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? body,
    Future<void>? cancelFuture,
  ) {
    return (requests[options.queryParameters['term'] as String] = Completer())
        .future;
  }

  void finish(String term, List<String> results) {
    requests
        .remove(term)!
        .complete(
          ResponseBody.fromString(
            jsonEncode({
              'code': 0,
              'data': {
                'result': {
                  'tag': [
                    for (final value in results) {'term': value, 'name': value},
                  ],
                },
              },
            }),
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          ),
        );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Suggestions adapter;
  late SSearchController search;
  setUpAll(() async {
    GStorage.setting = await Hive.openBox(
      'suggest-settings',
      bytes: Uint8List(0),
    );
    GStorage.historyWord = await Hive.openBox(
      'suggest-history',
      bytes: Uint8List(0),
    );
    GStorage.localCache = await Hive.openBox(
      'suggest-cache',
      bytes: Uint8List(0),
    );
    await GStorage.setting.putAll({
      SettingBoxKey.enableHttp2: false,
      SettingBoxKey.enableHotKey: false,
      SettingBoxKey.enableSearchRcmd: false,
    });
    await GStorage.localCache.putAll({
      LocalCacheKey.mixinKey: '01234567890123456789012345678901',
      LocalCacheKey.timeStamp: DateTime.now().millisecondsSinceEpoch,
    });
    Request();
    Request.dio.interceptors.clear();
  });
  setUp(() {
    Get.testMode = true;
    adapter = _Suggestions();
    Request.dio.httpClientAdapter = adapter;
    search = Get.put(SSearchController('audit-suggestion'));
  });
  tearDown(Get.reset);
  tearDownAll(() async {
    await Hive.close();
  });

  Future<void> waitFor(String term) async {
    for (var attempt = 0; attempt < 100; attempt++) {
      if (adapter.requests.containsKey(term)) return;
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    fail('No request for $term');
  }

  test('disabled suggestions ignore direct result-edit callbacks', () async {
    Get.reset();
    await GStorage.setting.put(SettingBoxKey.searchSuggestion, false);
    final disabled = Get.put(SSearchController('suggestions-disabled'));
    disabled.controller.text = 'edited';
    await disabled.onValueChanged('edited');
    expect(adapter.requests, isEmpty);
    Get.reset();
    await GStorage.setting.put(SettingBoxKey.searchSuggestion, true);
  });

  test(
    'newest response wins and empty results clear old suggestions',
    () async {
      search.controller.text = 'old';
      final old = search.onValueChanged('old');
      await waitFor('old');
      search.controller.text = 'new';
      final newer = search.onValueChanged('new');
      await waitFor('new');
      adapter.finish('new', ['new result']);
      await newer;
      adapter.finish('old', ['old result']);
      await old;
      expect(search.searchSuggestList.single.term, 'new result');
      final empty = search.onValueChanged('new');
      await waitFor('new');
      adapter.finish('new', []);
      await empty;
      expect(search.searchSuggestList, isEmpty);
    },
  );

  test('clear invalidates an in-flight request', () async {
    search.controller.text = 'pending';
    final pending = search.onValueChanged('pending');
    await waitFor('pending');
    search.onClear();
    adapter.finish('pending', ['late']);
    await pending;
    expect(search.searchSuggestList, isEmpty);
  });
  test('pending debounce cannot repopulate after clearing', () async {
    search.controller.text = 'debounced';
    search
      ..onChange('debounced')
      ..onClear();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(adapter.requests, isEmpty);
    expect(search.searchSuggestList, isEmpty);
  });

  test('closing ignores a late response', () async {
    search.controller.text = 'closing';
    final pending = search.onValueChanged('closing');
    await waitFor('closing');
    Get.delete<SSearchController>();
    adapter.finish('closing', ['late']);
    await pending;
    expect(search.searchSuggestList, isEmpty);
  });
}
