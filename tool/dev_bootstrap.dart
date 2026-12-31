// Used only by the isolated macOS Dev build, before any network or download
// services are started. The regular application does not import this file.
import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';

const _bundle = 'io.github.sanshanhyo.expiliplus.dev';

Future<void> prepareDevContainer(String support) async {
  if (!Platform.isMacOS ||
      !const bool.fromEnvironment('YURI_DEV') ||
      !support.endsWith(
        '/Containers/$_bundle/Data/Library/Application Support/$_bundle',
      )) {
    throw StateError('Unexpected Dev container');
  }
  if (Platform.environment['YURI_PREPARE_CONTAINER'] == '1') {
    await Directory(support).create(recursive: true);
    exit(0);
  }
}

Future<void> finishDevSeed(String support) async {
  final pending = File(path.join(support, '.dev-seed'));
  if (!pending.existsSync()) return;
  await GStorage.setting.deleteAll([
    SettingBoxKey.downloadPath,
    SettingBoxKey.webdavUri,
    SettingBoxKey.webdavDirectory,
    SettingBoxKey.webdavUsername,
    SettingBoxKey.webdavPassword,
  ]);
  await GStorage.setting.put(SettingBoxKey.autoUpdate, false);
  await GStorage.setting.flush();
  await GStorage.setting.compact();
  await pending.delete();
}
