import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:ex_piliplus/models/common/app_font_family.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/config_archive.dart';
import 'package:ex_piliplus/utils/path_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as path;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temporary;
  setUpAll(() async {
    temporary = await Directory.systemTemp.createTemp('archive-async-');
    appSupportDirPath = temporary.path;
    Hive.init(path.join(temporary.path, 'hive'));
    GStorage.regAdapter();
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');
    GStorage.historyWord = await Hive.openBox('historyWord');
    GStorage.reply = null;
    Accounts.account = await Hive.openBox<LoginAccount>('account');
  });
  tearDownAll(() async {
    await Hive.close();
    await temporary.delete(recursive: true);
  });

  test(
    'background export snapshots settings and preserves selected font',
    () async {
      const font = AppFontFamily.sourceHanSerifCn;
      final dir = Directory(path.join(temporary.path, PathUtils.appFontDir));
      await dir.create();
      final source = File('build/test-fonts/SourceHanSerifCN-Regular.otf');
      await source.copy(path.join(dir.path, font.fileName!));
      await GStorage.setting.putAll({
        SettingBoxKey.appFontFamily: font.name,
        'snapshot-test': 'before',
      });
      var eventLoopRan = false;
      Timer.run(() {
        eventLoopRan = true;
      });
      final operation = ConfigArchive.exportBytes();
      await GStorage.setting.put('snapshot-test', 'after');
      final bytes = await operation;
      expect(eventLoopRan, isTrue);
      final archive = ZipDecoder().decodeBytes(bytes, verify: true);
      final settings = jsonDecode(
        utf8.decode(archive.find('setting.json')!.content),
      );
      expect(settings['setting']['snapshot-test'], 'before');
      expect(
        archive.find('fonts/${font.fileName}')!.content,
        source.readAsBytesSync(),
      );
      final meta = jsonDecode(utf8.decode(archive.find('meta.json')!.content));
      expect(meta['files'], contains('fonts/${font.fileName}'));
      final result = await ConfigArchive.import(
        bytes,
        onWarning: (_) async => true,
      );
      expect(result!.settingsApplied, isTrue);
      expect(GStorage.setting.get('snapshot-test'), 'before');
      expect(result.fontsApplied, isTrue);
    },
  );
}
