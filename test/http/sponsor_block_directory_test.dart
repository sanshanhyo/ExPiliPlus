import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:yuri/http/sponsor_block.dart';
import 'package:yuri/http/sponsor_block_catalog.dart';
import 'package:yuri/http/sponsor_block_directory.dart';
import 'package:yuri/http/sponsor_block_servers.dart';
import 'package:yuri/utils/accounts/account.dart';
import 'package:yuri/utils/settings_backup.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/storage_pref.dart';

const root = SponsorBlockServers.primary;
const peer = 'https://bsb.zengjt.com';
const other = 'https://bsb.konfan.cn';
const first = {
  'url': root,
  'role': 'primary',
  'owner': 'BilibiliSponsorBlock',
  'upstreamUrl': '',
};
const mirror = {
  'url': peer,
  'role': 'mirror',
  'upstreamUrl': root,
  'mode': 'upstream-first',
};

Map<String, Object> directory(DateTime at, List<String> servers) => {
  'schemaVersion': 1,
  'servers': servers,
  'checkedAt': at.millisecondsSinceEpoch ~/ 1000,
};

class _Adapter implements HttpClientAdapter {
  final calls = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
    if (options.uri.origin != peer) return ResponseBody.fromString('[]', 404);
    return ResponseBody.fromString(
      jsonEncode([
        {
          'cid': '123',
          'category': 'sponsor',
          'actionType': 'skip',
          'segment': [1, 2],
          'UUID': 'a',
          'server': 'https://other.invalid',
        },
      ]),
      200,
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('only reviewed HTTPS mirrors of a catalog primary can be published', () {
    final result = SponsorBlockCatalog.select({
      'schemaVersion': 4,
      'servers': [
        first,
        mirror,
        mirror,
        {...mirror, 'url': 'https://unreviewed.example'},
        {...mirror, 'url': other, 'upstreamUrl': 'https://other.invalid'},
        {...mirror, 'url': other, 'mode': 'unknown'},
        {...mirror, 'url': '$other/api'},
        {...mirror, 'url': 'http://127.0.0.1'},
      ],
    });
    expect(result, [root, peer]);
    expect(
      () => SponsorBlockCatalog.select({
        'schemaVersion': 4,
        'servers': [
          mirror,
          {...first, 'owner': 'someone'},
        ],
      }),
      throwsFormatException,
    );
    expect(
      SponsorBlockServers.builtIn.every(SponsorBlockCatalog.approved.contains),
      isTrue,
    );
  });

  test('stale, empty and untrusted catalogs do not override presets', () {
    final now = DateTime.utc(2026, 12, 31);
    for (final invalid in [
      directory(now, []),
      directory(now, [root, 'https://forged.invalid']),
      directory(now, ['$root#token']),
      directory(now, ['https://user:pass@bsb.prts.cc']),
      directory(now.add(const Duration(hours: 1)), [root]),
      directory(now.subtract(const Duration(days: 8)), [root]),
    ]) {
      expect(
        () => SponsorBlockCatalog.parse(invalid, now),
        throwsFormatException,
      );
    }
    expect(SponsorBlockCatalog.parse(directory(now, [peer, peer]), now), [
      peer,
    ]);
  });

  test(
    'lazy coalesced refresh, disk fallback, retry backoff and disable',
    () async {
      final cache = <String, Object>{};
      var now = DateTime.utc(2026, 12, 31);
      var enabled = true;
      var calls = 0;
      final result = Completer<String>();
      final list = SponsorBlockDirectory(
        read: (key) => cache[key],
        write: (key, value) async => cache[key] = value,
        enabled: () => enabled,
        now: () => now,
        fetch: () {
          if (++calls == 1) return result.future;
          throw const SocketException('offline');
        },
      );
      expect(list.candidates(), hasLength(4));
      final pending = list.refresh();
      expect(calls, 1);
      result.complete(jsonEncode(directory(now, [root, peer, other])));
      await pending;
      expect(list.current(), [root, peer, other]);
      await list.remember(peer);
      expect(list.candidates().first, peer);
      expect(calls, 1);
      now = now.add(const Duration(hours: 6));
      await list.refresh();
      await list.refresh();
      expect(calls, 2);
      expect(list.candidates().first, peer);
      now = now.add(const Duration(days: 8));
      expect(list.current(), SponsorBlockServers.builtIn);
      enabled = false;
      expect(list.candidates(), isEmpty);
      await list.refresh();
      expect(calls, 2);
    },
  );

  test(
    'real cache lookup fails over anonymously without redirecting writes',
    () async {
      final folder = await Directory.systemTemp.createTemp('yuri-mirror-test-');
      addTearDown(() async {
        await Hive.close();
        await folder.delete(recursive: true);
      });
      Hive.init(folder.path);
      GStorage.localCache = await Hive.openBox('localCache');
      GStorage.setting = await Hive.openBox('setting');
      final now = DateTime.now();
      await GStorage.localCache.putAll({
        SponsorBlockDirectory.catalogKey: directory(now, [root, peer]),
        SponsorBlockDirectory.fetchedKey: now.millisecondsSinceEpoch,
      });
      expect(SponsorBlock.directory.enabled(), isFalse);
      await GStorage.setting.put(SettingBoxKey.enableSponsorBlock, true);
      expect(SponsorBlock.directory.enabled(), isTrue);
      final adapter = _Adapter();
      final dio = Dio()..httpClientAdapter = adapter;
      addTearDown(() => dio.close(force: true));
      Future<void> lookup() async {
        final response = await SponsorBlock.getSkipSegments(
          bvid: 'BVdemo',
          cid: 123,
          client: dio,
        );
        expect(response.data.single.server, root);
        for (final request in adapter.calls) {
          expect(request.extra['account'], isA<NoAccount>());
          expect(request.followRedirects, isFalse);
          expect(request.queryParameters, {'videoID': 'BVdemo', 'cid': 123});
          expect(
            request.headers.keys.map((key) => key.toLowerCase()),
            isNot(anyOf(contains('cookie'), contains('authorization'))),
          );
        }
      }

      await lookup();
      expect(adapter.calls.first.uri.origin, root);
      expect(adapter.calls.map((o) => o.uri.origin), contains(peer));
      expect(Pref.blockServers, isNot(contains(peer)));
      adapter.calls.clear();
      await lookup();
      expect(adapter.calls.single.uri.origin, peer);
      for (final userList in [
        <String>[],
        [other],
        SponsorBlockServers.builtIn,
      ]) {
        await GStorage.setting.put(SettingBoxKey.blockServers, userList);
        expect(SponsorBlock.directory.enabled(), isFalse);
      }
      await GStorage.setting.put(SettingBoxKey.blockAutoServers, true);
      expect(SponsorBlock.directory.enabled(), isTrue);
      expect(
        SettingsBackup.prepareForImport(
          SettingsBackup.prepareForExport(
            GStorage.setting.toMap(),
          ),
        )[SettingBoxKey.blockAutoServers],
        isTrue,
      );
      await GStorage.setting.put(SettingBoxKey.blockServers, [other]);
      expect(SponsorBlock.directory.enabled(), isFalse);
    },
  );
}
