import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:yuri/http/fav.dart';
import 'package:yuri/http/follow.dart';
import 'package:yuri/http/user.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/utils/accounts.dart';

/// Bind only after account bootstrap. The local scope is never sent to Lua.
void bindLuaLibrary() {
  if (!LuaService.supported) return;
  Accounts.libraryRevision.removeListener(_refreshLibrary);
  Accounts.libraryRevision.addListener(_refreshLibrary);
  _refreshLibrary();
}

void _refreshLibrary() {
  LuaLibrary.instance.clear();
  final scope = sha256
      .convert(
        utf8.encode(
          'library-v1:${Accounts.main.mid}:${Accounts.heartbeat.mid}',
        ),
      )
      .toString();
  LuaService.instance.bindLibrary(scope: scope, read: LuaLibrary.instance.read);
}

typedef LuaLibraryRows = List<Map<String, Object?>>;
typedef LuaLibraryFetch = Future<LuaLibraryRows> Function(
  String resource,
  bool Function() current,
);

/// Script-supplied strings, URLs, account IDs and pagination never reach
/// service APIs. Each permission maps to one bounded projection of page one.
final class LuaLibrary {
  LuaLibrary._(this._fetch, this._now);

  @visibleForTesting
  factory LuaLibrary.forTesting(
    LuaLibraryFetch fetch,
    DateTime Function() now,
  ) => LuaLibrary._(fetch, now);

  static final instance = LuaLibrary._(_load, DateTime.now);
  static const _limit = 20;
  static const _ttl = Duration(minutes: 1);
  static const _deadline = Duration(seconds: 5);
  final DateTime Function() _now;
  final LuaLibraryFetch _fetch;
  final _cache = <String, (DateTime, Future<LuaLibraryRows>)>{};
  int _revision = 0;

  void clear() {
    _revision++;
    _cache.clear();
  }

  Future<Map<String, Object?>> read(List<String> permissions) async {
    final rev = _revision;
    final resources = [
      for (final name in const ['history', 'favorites', 'following'])
        if (permissions.contains('$name.read')) name,
    ];
    final values = await Future.wait(resources.map(_rows));
    if (rev != _revision) return const {};
    return Map.fromIterables(resources, values);
  }

  Future<LuaLibraryRows> _rows(String name) {
    final existing = _cache[name];
    final now = _now();
    if (existing != null && now.isBefore(existing.$1)) return existing.$2;
    final rev = _revision;
    final deadline = now.add(_deadline);
    bool current() => rev == _revision && _now().isBefore(deadline);
    Future<LuaLibraryRows> request() async {
      try {
        final rows = await _fetch(name, current).timeout(_deadline);
        if (current()) return rows.take(_limit).toList(growable: false);
      } catch (_) {
        // Never forward private HTTP errors or request headers into Lua.
      }
      return const [];
    }

    final result = request();
    _cache[name] = (now.add(_ttl), result);
    return result;
  }

  static String _text(String? text) =>
      String.fromCharCodes((text ?? '').runes.take(128));

  static Future<LuaLibraryRows> _load(
    String name,
    bool Function() current,
  ) async {
    final main = Accounts.main;
    final history = Accounts.heartbeat;
    if (!current()) return const [];
    if (name == 'history') {
      // Never fall back to the main login during an anonymous session.
      if (!history.isLogin) return const [];
      final data = (await UserHttp.historyList(
        type: 'all',
        account: history,
        ps: _limit,
      )).dataOrNull?.list;
      if (!current() || data == null) return const [];
      return [
        for (final row in data.take(_limit))
          if (row.history.business == 'archive' ||
              row.history.business == 'pgc')
            {
              'title': _text(row.title),
              'author': _text(row.authorName),
              'duration': row.duration ?? 0,
              'progress': row.progress ?? 0,
              'viewAt': row.viewAt ?? 0,
            },
      ];
    }
    if (!main.isLogin) return const [];
    if (name == 'following') {
      final data = (await FollowHttp.followings(
        vmid: main.mid,
        pn: 1,
        ps: _limit,
      )).dataOrNull?.list;
      if (!current() || data == null) return const [];
      return [
        for (final row in data.take(_limit)) {'name': _text(row.uname)},
      ];
    }
    if (name != 'favorites') return const [];
    final folders = (await FavHttp.userfavFolder(
      pn: 1,
      ps: _limit,
      mid: main.mid,
    )).dataOrNull?.list;
    if (!current() || folders == null) return const [];
    final selected = folders
        .take(_limit)
        .where((f) => f.mediaCount > 0 && f.id > 0)
        .firstOrNull;
    final videos = <Map<String, Object?>>[];
    if (selected != null) {
      try {
        final data = (await FavHttp.userFavFolderDetail(
          mediaId: selected.id,
          pn: 1,
          ps: _limit,
        )).dataOrNull?.medias;
        if (!current()) return const [];
        if (data != null) {
          for (final row in data.take(_limit)) {
            if (row.type != 2 && row.type != 24) continue;
            videos.add({
              'title': _text(row.title),
              'author': _text(row.upper?.name),
              'duration': row.duration ?? 0,
            });
          }
        }
      } catch (_) {
        // The folder list remains useful if the preview request fails.
      }
    }
    return [
      for (final folder in folders.take(_limit))
        {
          'title': _text(folder.title),
          'count': folder.mediaCount,
          'videos': identical(folder, selected) ? videos : const [],
        },
    ];
  }
}
