import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/pages/webdav/webdav.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/device_utils.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late HttpOverrides? httpOverrides;
  setUpAll(() async {
    httpOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.video = await Hive.openBox('video', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('localCache', bytes: Uint8List(0));
  });
  tearDownAll(() async {
    HttpOverrides.global = httpOverrides;
    await Hive.close();
  });
  for (final failure in ['PUT', 'MOVE', 'none']) {
    testWidgets('backup preserves prior data when $failure fails', (
      tester,
    ) async {
      final files = <String, String>{};
      final requests = <String>[];
      late HttpServer server;
      late String backupPath;
      await tester.runAsync(() async {
        server = (await HttpServer.bind(InternetAddress.loopbackIPv4, 0))
          ..listen((request) async {
            requests.add('${request.method} ${request.uri.path}');
            final body = await utf8.decoder.bind(request).join();
            final source = request.uri.path;
            switch (request.method) {
              case 'PUT':
                if (failure == 'PUT') {
                  request.response.statusCode = 500;
                } else {
                  files[source] = body;
                  request.response.statusCode = 201;
                }
              case 'MOVE':
                expect(request.headers.value('overwrite'), 'T');
                if (failure == 'MOVE') {
                  request.response.statusCode = 405;
                } else {
                  final destination = Uri.parse(
                    request.headers.value('destination')!,
                  ).path;
                  files[destination] = files.remove(source)!;
                  request.response.statusCode = 204;
                }
              case 'GET':
                if (files.containsKey(source)) {
                  request.response.statusCode = 200;
                  request.response.write(files[source]);
                } else {
                  request.response.statusCode = 404;
                }
              case 'OPTIONS':
                request.response.statusCode = 200;
              case 'DELETE':
                files.remove(source);
                request.response.statusCode = 204;
              default:
                request.response.statusCode = 201;
            }
            await request.response.close();
          });
        await GStorage.setting.putAll({
          SettingBoxKey.webdavUri: 'http://127.0.0.1:${server.port}',
          SettingBoxKey.webdavDirectory: '/backups',
        });
        expect((await WebDav().init()).first, isTrue);
      });
      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: FlutterSmartDialog.init(),
          home: const Scaffold(),
        ),
      );
      backupPath =
          '/backups/Yuri/Yuri_settings_${DeviceUtils.platformName}.json';
      await tester.runAsync(() async {
        files[backupPath] = 'previous backup';
        await WebDav().backup();
      });
      expect(requests.any((r) => r.startsWith('PUT ')), isTrue);
      expect(requests.any((r) => r.startsWith('MOVE ')), failure != 'PUT');
      expect(
        requests
            .where((r) => r.startsWith('DELETE '))
            .every((r) => r.endsWith('.tmp')),
        isTrue,
      );
      if (failure != 'none') {
        expect(files[backupPath], 'previous backup');
      } else {
        expect(requests.any((r) => r.startsWith('MOVE ')), isTrue);
        expect(jsonDecode(files[backupPath]!)['setting'], isA<Map>());
        await tester.runAsync(() async {
          files.remove(backupPath);
          final legacyPath =
              '/backups/ExPiliplus/ExPiliplus_settings_${DeviceUtils.platformName}.json';
          files[legacyPath] = '{"setting":{"legacy":true}}';
          expect(await WebDav().readSettingsBackup(), files[legacyPath]);
        });
      }
      expect(files.keys.any((name) => name.endsWith('.tmp')), isFalse);
      if (failure == 'none') {
        final count = requests.length;
        await tester.runAsync(() async {
          // A restored snapshot can change the target without calling init().
          await GStorage.importAllJsonSettings({
            'setting': {SettingBoxKey.webdavUri: ''},
          });
          await WebDav().backup();
          await expectLater(WebDav().readSettingsBackup(), throwsA(anything));
        });
        expect(requests, hasLength(count));
      }
      await tester.runAsync(() async {
        await server.close(force: true);
      });
      SmartDialog.dismiss(status: SmartStatus.allToast);
      await tester.pumpAndSettle();
      Get.reset();
    });
  }
}
