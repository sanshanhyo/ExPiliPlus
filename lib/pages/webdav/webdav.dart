import 'dart:convert';
import 'dart:math';

import 'package:yuri/common/constants.dart';
import 'package:yuri/common/widgets/pair.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/services/app_locale_controller.dart';
import 'package:yuri/utils/device_utils.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:webdav_client/webdav_client.dart' as webdav;

typedef _Target = ({
  String uri,
  String user,
  String password,
  String directory,
});
typedef _Connection = ({_Target target, webdav.Client client});

class WebDav {
  AppLocalizations get _l10n => AppLocalizations.of(Get.context!);
  _Connection? _connection;
  int _generation = 0;

  WebDav._internal() {
    GStorage.importRevision.addListener(invalidate);
  }
  static final WebDav _instance = WebDav._internal();
  factory WebDav() => _instance;

  static _Target get _target {
    final base = Pref.webdavDirectory;
    return (
      uri: Pref.webdavUri.trim(),
      user: Pref.webdavUsername,
      password: Pref.webdavPassword,
      directory: base.endsWith('/') ? base : '$base/',
    );
  }

  void invalidate() {
    _generation++;
    _connection = null;
  }

  Future<Pair<bool, String?>> init() async {
    invalidate();
    final target = _target;
    final generation = _generation;
    if (target.uri.isEmpty) return Pair(first: false, second: null);

    try {
      final client =
          webdav.newClient(
              target.uri,
              user: target.user,
              password: target.password,
            )
            ..setHeaders({'accept-charset': 'utf-8'})
            ..setConnectTimeout(12000)
            ..setReceiveTimeout(12000)
            ..setSendTimeout(12000);
      await client.mkdirAll('${target.directory}${Constants.appName}');
      if (generation != _generation || target != _target) {
        return Pair(first: false, second: null);
      }
      _connection = (target: target, client: client);
      return Pair(first: true, second: null);
    } catch (e) {
      return Pair(first: false, second: e.toString());
    }
  }

  Future<_Connection> _connect() async {
    final existing = _connection;
    if (existing != null && existing.target == _target) return existing;
    final result = await init();
    final current = _connection;
    if (!result.first || current == null || current.target != _target) {
      throw _l10n.webDavCheckConfiguration(result.second ?? '');
    }
    return current;
  }

  void _requireCurrent(_Connection connection) {
    if (_connection != connection || connection.target != _target) {
      throw _l10n.webDavCheckConfiguration('');
    }
  }

  String _getFileName() {
    return '${Constants.appName}_settings_${DeviceUtils.platformName}.json';
  }

  String _getLegacyFileName(String appName) =>
      '${appName}_settings_${DeviceUtils.platformName}.json';

  Future<void> backup() async {
    final _Connection connection;
    try {
      connection = await _connect();
      _requireCurrent(connection);
    } catch (e) {
      SmartDialog.showToast(_l10n.webDavBackupConfigurationFailed('$e'));
      return;
    }
    final client = connection.client;
    try {
      final data = GStorage.exportAllSettings();
      final path =
          '${connection.target.directory}${Constants.appName}/${_getFileName()}';
      final temporaryPath =
          '$path.${DateTime.now().microsecondsSinceEpoch}.${Random.secure().nextInt(1 << 32)}.tmp';
      try {
        await client.write(temporaryPath, utf8.encode(data));
        _requireCurrent(connection);
        await client.rename(temporaryPath, path, true);
      } finally {
        try {
          await client.remove(temporaryPath);
        } catch (_) {}
      }
      SmartDialog.showToast(_l10n.webDavBackupSucceeded);
    } catch (e) {
      SmartDialog.showToast(_l10n.webDavBackupFailed('$e'));
    }
  }

  Future<void> restore() async {
    try {
      final data = await readSettingsBackup();
      await GStorage.importAllSettings(data);
      AppLocaleController.syncFromStorage();
      SmartDialog.showToast(_l10n.webDavRestoreSucceeded);
    } catch (e) {
      SmartDialog.showToast(_l10n.webDavRestoreFailed('$e'));
    }
  }

  Future<String> readSettingsBackup({
    Iterable<String> appNames = const [
      Constants.appName,
      Constants.legacyAppName,
      'ExPiliPlus',
      'PiliPlus',
    ],
  }) async {
    final connection = await _connect();
    Object? lastError;
    final names = appNames.toSet();
    for (final appName in names) {
      for (final fileName in {
        _getFileName(),
        _getLegacyFileName(appName),
        _getLegacyFileName(Constants.legacyAppName),
        _getLegacyFileName('ExPiliPlus'),
        _getLegacyFileName('piliplus'),
      }) {
        _requireCurrent(connection);
        final path = '${connection.target.directory}$appName/$fileName';
        try {
          final contents = await connection.client.read(path);
          _requireCurrent(connection);
          return utf8.decode(contents);
        } catch (e) {
          lastError = e;
        }
      }
    }
    throw lastError ?? _l10n.webDavBackupNotFound;
  }
}
