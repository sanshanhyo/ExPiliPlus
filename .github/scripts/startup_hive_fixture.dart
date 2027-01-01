import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:yuri/models/user/info.dart';

import 'package:hive_ce/hive.dart';

// CI-only DTOs use the on-disk encodings of BiliCookieJarAdapter (8) and
// LoginAccountAdapter (9). The synthetic account has no selected account roles,
// so it cannot authenticate a request. No credentials from a user are read.
class CookieData {
  CookieData(this.values);
  final Map values;
}

class AccountData {
  AccountData(this.cookie, this.access, this.refresh, this.types, this.buvid);
  final CookieData cookie;
  final String? access;
  final String? refresh;
  final List types;
  final String? buvid;
  Map get json => {
    'cookie': cookie.values,
    'access': access,
    'refresh': refresh,
    'types': types,
    'buvid': buvid,
  };
}

class CookieAdapter extends TypeAdapter<CookieData> {
  @override
  int get typeId => 8;
  @override
  CookieData read(BinaryReader r) => CookieData(r.readMap());
  @override
  void write(BinaryWriter w, CookieData o) => w.writeMap(o.values);
}

class AccountAdapter extends TypeAdapter<AccountData> {
  @override
  int get typeId => 9;
  @override
  AccountData read(BinaryReader r) {
    final count = r.readByte();
    final f = <int, dynamic>{
      for (var i = 0; i < count; i++) r.readByte(): r.read(),
    };
    return AccountData(
      f[0] as CookieData,
      f[1] as String?,
      f[2] as String?,
      f[3] as List,
      f[4] as String?,
    );
  }

  @override
  void write(BinaryWriter w, AccountData o) {
    w.writeByte(5);
    for (final e in <int, dynamic>{
      0: o.cookie,
      1: o.access,
      2: o.refresh,
      3: o.types,
      4: o.buvid,
    }.entries) {
      w
        ..writeByte(e.key)
        ..write(e.value);
    }
  }
}

Future<Map<String, Object?>> inspect(String directory) async {
  Hive.init(directory);
  final values = <String, Object?>{};
  for (final name in [
    'setting',
    'account',
    'historyword',
    'watchprogress',
    'reply',
    'userinfo',
    'localcache',
    'video',
  ]) {
    final box = await Hive.openBox<dynamic>(name);
    if (name == 'userinfo') {
      final info = box.get('__profile') as UserInfoData?;
      values[name] = [info?.mid, info?.uname];
      continue;
    }
    if (name == 'localcache' || name == 'video') {
      values[name] = box.get('__startup_sentinel');
      continue;
    }
    values[name] = {
      for (final key in box.keys)
        '$key': box.get(key) is AccountData
            ? (box.get(key) as AccountData).json
            : box.get(key),
    };
  }
  await Hive.close();
  return values;
}

Future<void> main(List<String> args) async {
  if (args.length < 2 ||
      !['seed', 'poison', 'verify'].contains(args[0]) ||
      (args[0] == 'verify' && args.length != 3)) {
    throw ArgumentError(
      'Use seed DIR, poison DIR, or verify GOOD_DIR ACTUAL_DIR',
    );
  }
  Hive
    ..registerAdapter(UserInfoDataAdapter())
    ..registerAdapter(LevelInfoAdapter())
    ..registerAdapter(CookieAdapter())
    ..registerAdapter(AccountAdapter());
  final command = args[0];
  if (command == 'verify') {
    final before = await inspect(args[1]);
    final after = await inspect(args[2]);
    final protected = [
      'account',
      'historyword',
      'watchprogress',
      'reply',
      'userinfo',
      'localcache',
      'video',
    ].every((key) => jsonEncode(before[key]) == jsonEncode(after[key]));
    final setting = after['setting'] as Map;
    final okay =
        protected &&
        setting['uiScale'] is double &&
        setting['uiScale'] == 1.25 &&
        setting['__startup_sentinel'] == 'preserve-synthetic';
    stdout.writeln(
      jsonEncode({
        'preserved': protected,
        'scale': setting['uiScale'],
        'scaleType': setting['uiScale'].runtimeType.toString(),
        'settingSentinel': setting['__startup_sentinel'],
        'passed': okay,
      }),
    );
    if (!okay) exitCode = 1;
    return;
  }
  Hive.init(args[1]);
  final setting = await Hive.openBox<dynamic>('setting');
  if (command == 'seed') {
    await setting.putAll({
      'uiScale': 1.25,
      'appLanguage': 'en',
      '__startup_sentinel': 'preserve-synthetic',
    });
    final localCache = await Hive.openBox<dynamic>('localcache');
    await localCache.put('onboardingVersion', 1);
    await localCache.put('__startup_sentinel', 'retained-cache');
    final profiles = await Hive.openBox<dynamic>('userinfo');
    await profiles.put(
      '__profile',
      UserInfoData(mid: 999999999, uname: 'Fixture'),
    );
    final replies = await Hive.openBox<dynamic>('reply');
    await replies.put('1234567890123', Uint8List.fromList([0, 1, 42, 255]));
    final video = await Hive.openBox<dynamic>('video');
    await video.put('__startup_sentinel', 'retained-player-settings');
    final account = await Hive.openBox<dynamic>('account');
    await account.put(
      '999999999',
      AccountData(
        CookieData({
          'DedeUserID': '999999999',
          'bili_jct': 'synthetic-csrf',
          'SESSDATA': 'synthetic-not-a-real-session',
          'buvid3': 'synthetic-buvid',
        }),
        'synthetic-access',
        'synthetic-refresh',
        [],
        'synthetic-buvid',
      ),
    );
    final history = await Hive.openBox<dynamic>('historyword');
    await history.put('cacheList', ['synthetic-search-history']);
    final progress = await Hive.openBox<dynamic>('watchprogress');
    await progress.put('1234567890123', 42);
  } else if (command == 'poison') {
    await setting.put('uiScale', 'invalid-test-value');
  } else {
    throw ArgumentError(command);
  }
  await Hive.close();
  stdout.writeln(jsonEncode({'command': command, 'done': true}));
}
