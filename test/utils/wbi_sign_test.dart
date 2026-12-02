import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/wbi_sign.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

class _WbiAdapter implements HttpClientAdapter {
  int calls = 0;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    return ResponseBody.fromString(
      jsonEncode(
        calls == 1
            ? {}
            : {
                'data': {
                  'wbi_img': {
                    'img_url': 'https://offline.invalid/abcdefghijklmnopqrstuvwxyz012345.png',
                    'sub_url': 'https://offline.invalid/abcdefghijklmnopqrstuvwxyz012345.png',
                  },
                },
              },
      ),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test(
    'a failed WBI fetch can recover and success caches the full date',
    () async {
      GStorage.setting = await Hive.openBox('wbi-setting', bytes: Uint8List(0));
      GStorage.localCache = await Hive.openBox(
        'wbi-cache',
        bytes: Uint8List(0),
      );
      await GStorage.setting.put(SettingBoxKey.enableHttp2, false);
      final adapter = _WbiAdapter();
      Request();
      Request.dio.interceptors.clear();
      Request.dio.httpClientAdapter = adapter;
      expect(await WbiSign.getWbiKeys(), '');
      expect(GStorage.localCache.get(LocalCacheKey.timeStamp), isNull);
      final key = await WbiSign.getWbiKeys();
      expect(key.length, 32);
      expect(await WbiSign.getWbiKeys(), key);
      expect(adapter.calls, 2);
      final now = DateTime.now();
      await GStorage.localCache.put(
        LocalCacheKey.timeStamp,
        DateTime(now.year - 1, now.month, now.day).millisecondsSinceEpoch,
      );
      expect(await WbiSign.getWbiKeys(), key);
      expect(adapter.calls, 3);
      await Hive.close();
    },
  );
}
