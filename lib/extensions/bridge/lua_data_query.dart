part of 'lua_data.dart';

final class _Request {
  _Request(LuaInvocation call, LuaRow args) {
    final name = args['source'];
    if (name is! String ||
        !luaDataSources.containsKey(name) ||
        !call.permissions.contains(luaDataSources[name])) {
      throw StateError('source permission');
    }
    if (args.keys.any(
      (k) => !luaDataOperations['data.query']!.args.containsKey(k),
    )) {
      throw const FormatException('query key');
    }
    source = name;
    final idx = args['page'] ?? 1;
    if (idx is! int || idx < 1 || idx > luaDataLimits['maxPages']!) {
      throw const FormatException('page');
    }
    page = idx;

    final user = args['mid'], video = args['bvid'];
    if (source == 'profile' && page != 1) throw const FormatException('page');
    if (source == 'space' || source == 'profile') {
      if (user is! String || !RegExp(r'^[1-9][0-9]{0,17}$').hasMatch(user)) {
        throw const FormatException('mid');
      }
      mid = int.parse(user);
    } else if (user != null) {
      throw const FormatException('mid');
    }
    if (source == 'video') {
      if (video is! String ||
          !RegExp(r'^BV[0-9A-Za-z]{10}$').hasMatch(video) ||
          page != 1) {
        throw const FormatException('bvid');
      }
      bvid = video;
    } else if (video != null) {
      throw const FormatException('bvid');
    }
    final fid = args['folder'];
    if (source == 'favoriteVideos') {
      if (fid is! int ||
          fid < 1 ||
          fid > luaDataLimits['maxPages']! * luaDataLimits['pageSize']!) {
        throw const FormatException('folder');
      }
      folder = fid;
    } else if (fid != null) {
      throw const FormatException('folder');
    }
    final select = args['fields'] ?? const [];
    final keys = source == 'favorites'
        ? const ['title', 'count', 'folder']
        : luaContentItemFields.keys;
    if (select is! List ||
        select.length > keys.length ||
        select.any((f) => !keys.contains(f))) {
      throw const FormatException('fields');
    }
    fields = List<String>.from(select);
  }
  late final String source;
  late final int page;
  late final List<String> fields;
  int? folder, mid;
  String? bvid;
}

typedef _Page = ({List<LuaRow> rows, bool more});

/// Keep a short-lived, account-scoped window for private opaque server
/// cursors and folder handles. Scripts can never supply an arbitrary ID.
final class _Session {
  final history = <int, (int, int)>{};
  final folders = <int, int>{};
  final resetAt = DateTime.now().add(const Duration(minutes: 5));
  final cache =
      <(String, int, int?, int?, String?), (DateTime, Future<_Page>)>{};
}

final _sessions = <String, _Session>{};
final _requests = <DateTime>[];

void _throttle() {
  final now = DateTime.now();
  _requests.removeWhere((v) => !now.isBefore(v));
  if (_requests.length >= luaDataLimits['networkPerMinute']!) {
    throw StateError('rate limit');
  }
  _requests.add(now.add(const Duration(minutes: 1)));
}

Future<Object?> _query(LuaInvocation call, {LuaRow? input}) async {
  final batch = call.method == 'data.batch';
  final queries = batch ? call.args['queries'] : [input ?? call.args];
  if (queries is! List ||
      queries.isEmpty ||
      queries.length > luaDataLimits['batchQueries']!) {
    throw const FormatException('queries');
  }
  // Preflight all entries before initiating even the first request.
  final plans = <_Request>[
    for (final args in queries)
      if (args is Map)
        _Request(call, Map<String, Object?>.from(args))
      else
        throw const FormatException('query'),
  ];
  final revision = Accounts.libraryRevision.value;
  final mainRevision = Accounts.mainRevision.value;
  final now = DateTime.now();
  _sessions.removeWhere((k, v) => !now.isBefore(v.resetAt));
  final key = '${call.scope}:$revision:$mainRevision';
  if (!_sessions.containsKey(key) && _sessions.length >= 16) {
    _sessions.remove(_sessions.keys.first);
  }
  final session = _sessions.putIfAbsent(key, _Session.new);
  bool active() =>
      call.active &&
      revision == Accounts.libraryRevision.value &&
      mainRevision == Accounts.mainRevision.value;
  Future<LuaRow> one(_Request request) async {
    if (!active()) throw StateError('stale');
    final source = request.source, page = request.page;
    final cacheKey = (source, page, request.folder, request.mid, request.bvid);
    final hit = session.cache[cacheKey];
    final Future<_Page> pending;
    if (hit != null && now.isBefore(hit.$1)) {
      pending = hit.$2;
    } else {
      _throttle();
      if (session.cache.length >= 8) {
        session.cache.remove(session.cache.keys.first);
      }
      final deadline = now.add(const Duration(seconds: 5));
      pending = _fetch(
        request,
        session,
        () => active() && DateTime.now().isBefore(deadline),
      ).timeout(const Duration(seconds: 5));
      session.cache[cacheKey] = (now.add(const Duration(seconds: 30)), pending);
    }
    final _Page response;
    try {
      response = await pending;
    } catch (_) {
      if (identical(session.cache[cacheKey]?.$2, pending)) {
        session.cache.remove(cacheKey);
      }
      throw StateError('query unavailable');
    }
    if (!active()) throw StateError('stale');
    final fields = request.fields;
    return {
      'source': source,
      'page': page,
      'items': [
        for (final row in response.rows)
          if (source == 'favorites')
            {
              for (final e in row.entries)
                if (fields.isEmpty || fields.contains(e.key)) e.key: e.value,
            }
          else
            projectLuaContentItem(
              LuaMedia.project(
                row,
                scope: call.scope,
                permissions: call.permissions,
                fields: fields,
              ),
              source == 'favoriteVideos' ? 'favorites' : source,
              fields,
              permissions: call.permissions,
            ),
      ],
      if (response.more && page < luaDataLimits['maxPages']!)
        'nextPage': page + 1,
    };
  }

  final rows = await Future.wait(plans.map(one));
  if (!active()) throw StateError('stale');
  return batch ? rows : rows.first;
}

Future<_Page> _fetch(
  _Request request,
  _Session session,
  bool Function() current,
) async {
  final page = request.page;
  final count = luaDataLimits['pageSize']!;
  final start = (page - 1) * count;
  final main = Accounts.main;
  if (!current()) throw StateError('stale');
  switch (request.source) {
    case 'profile':
      final user = (await MemberHttp.memberInfo(mid: request.mid!)).data;
      if (user.mid != request.mid) throw StateError('profile');
      final author = LuaMedia.link(<String, Object?>{
        'id': request.mid.toString(),
        'name': ?user.name,
        'level': ?user.level,
      }, avatar: user.face);
      return (
        rows: [
          <String, Object?>{
            'type': 'user',
            'id': request.mid.toString(),
            'author': author,
          },
        ],
        more: false,
      );
    case 'space':
      final result = (await MemberHttp.searchArchive(
        mid: request.mid!,
        ps: count,
        pn: page,
      )).data;
      final rows = result.list?.vlist ?? const [];
      return (
        rows: [
          for (final item in rows.take(count))
            ?LuaPublicVideo.describe(item, spaceId: request.mid),
        ],
        more: result.page?.count == null
            ? rows.length == count
            : start + rows.length < result.page!.count!,
      );
    case 'video':
      final video = (await VideoHttp.videoIntro(bvid: request.bvid!)).data;
      final author = LuaMedia.link(<String, Object?>{
        'id': ?video.owner?.mid?.toString(),
        'name': ?video.owner?.name,
      }, avatar: video.owner?.face);
      final row = LuaMedia.link(<String, Object?>{
        'type': 'video',
        'bvid': ?video.bvid,
        'id': video.bvid ?? request.bvid,
        'title': ?video.title,
        'text': ?video.desc,
        'cid': ?video.cid?.toString(),
        'duration': ?video.duration,
        'createdAt': ?video.ctime,
        'publishedAt': ?video.pubdate,
        'author': author,
        'owner': author,
        if (video.stat case final stats?)
          'stats': {
            'views': ?stats.view,
            'likes': stats.like,
            'coins': stats.coin.toInt(),
            'favorites': stats.favorite,
            'replies': ?stats.reply,
            'shares': ?stats.share,
            'danmaku': ?stats.danmaku,
          },
      }, cover: video.pic);
      return (rows: [row], more: false);
    case 'popular':
    case 'rank':
      final rank = request.source == 'rank';
      final rows = rank
          ? (await VideoHttp.getRankVideoList(0, forDisplay: false)).data
          : (await VideoHttp.hotVideoList(pn: page, ps: count)).data;
      final first = rank ? start : 0;
      return (
        rows: [
          for (final row in rows.skip(first).take(count))
            ?LuaPublicVideo.describe(row),
        ],
        more: rank ? rows.length > first + count : rows.isNotEmpty,
      );
    case 'history':
      final account = Accounts.heartbeat;
      if (!account.isLogin) throw StateError('login');
      final cursor = session.history[page];
      if (page != 1 && cursor == null) throw StateError('cursor');
      final rows =
          (await UserHttp.historyList(
            type: 'all',
            account: account,
            max: cursor?.$1,
            viewAt: cursor?.$2,
            ps: count,
          )).data.list ??
          const [];
      final tail = rows.lastOrNull;
      final id = tail?.history.oid, time = tail?.viewAt;
      final more = id != null && time != null && cursor != (id, time);
      if (current() && more) session.history[page + 1] = (id, time);
      return (
        rows: [
          for (final item in rows.take(count)) ?LuaDiscovery.watched(item),
        ],
        more: more,
      );
    default:
      if (!main.isLogin) throw StateError('login');
  }
  switch (request.source) {
    case 'favorites':
      final data = (await FavHttp.userfavFolder(
        pn: page,
        ps: count,
        mid: main.mid,
      )).data;
      final folders = data.list ?? const [];
      final rows = <LuaRow>[];
      for (final (index, f) in folders.take(count).indexed) {
        if (f.id <= 0 || f.mid != main.mid || !current()) continue;
        final n = start + index + 1;
        session.folders[n] = f.id;
        rows.add({
          'folder': n,
          'title': String.fromCharCodes(f.title.runes.take(160)),
          'count': f.mediaCount,
        });
      }
      return (rows: rows, more: data.hasMore ?? folders.length == count);
    case 'favoriteVideos':
      final id = session.folders[request.folder];
      if (id == null) throw StateError('folder');
      final data = (await FavHttp.userFavFolderDetail(
        mediaId: id,
        pn: page,
        ps: count,
      )).data;
      if (data.info?.mid != main.mid || data.info?.id != id) {
        throw StateError('folder');
      }
      final videos = data.medias ?? const [];
      return (
        rows: [
          for (final row in videos.take(count)) ?LuaDiscovery.favorite(row),
        ],
        more: data.hasMore ?? videos.length == count,
      );
    case 'watchLater':
      final data = (await UserHttp.seeYouLater(page: page, ps: count)).data;
      final rows = data.list ?? const [];
      return (
        rows: [for (final row in rows.take(count)) LuaDiscovery.later(row)],
        more: data.count == null
            ? rows.length == count
            : start + rows.length < data.count!,
      );
    case 'following':
      final data = (await FollowHttp.followings(
        vmid: main.mid,
        pn: page,
        ps: count,
      )).data;
      final rows = data.list ?? const [];
      return (
        rows: [for (final row in rows.take(count)) LuaDiscovery.author(row)],
        more: data.total == null
            ? rows.length == count
            : start + rows.length < data.total!,
      );
    default:
      throw StateError('unsupported');
  }
}

/// Searching sends script-controlled text outside the app. Confirm the exact
/// term for each foreground request, with no background or batch route.
Future<LuaRow> _search(LuaInvocation call) async {
  final term = call.args['keyword'];
  if (term is! String ||
      term.trim().isEmpty ||
      term.runes.length > 80 ||
      RegExp(r'[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]').hasMatch(term)) {
    throw const FormatException('keyword');
  }
  final plan = _Request(call, {
    'source': 'popular',
    'page': ?call.args['page'],
    'fields': ?call.args['fields'],
  });
  if (_picking) throw StateError('busy');
  final context = Get.context;
  if (context == null || !context.mounted) throw StateError('not visible');
  _picking = true;
  try {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('在哔哩哔哩搜索视频？'),
        content: Text(term),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('搜索'),
          ),
        ],
      ),
    );
    if (ok != true || !call.active) return {'cancelled': true};
  } finally {
    _picking = false;
  }
  _throttle();
  final result = (await SearchHttp.searchByType<SearchVideoData>(
    searchType: .video,
    keyword: term,
    page: plan.page,
    onSuccess: (_) {},
  ).timeout(const Duration(seconds: 5))).data;
  if (!call.active) throw StateError('stale');
  final count = luaDataLimits['pageSize']!;
  final rows = result.list ?? const [];
  final more = result.numResults == null
      ? rows.length == count
      : plan.page * count < result.numResults!;
  return {
    'source': 'search',
    'page': plan.page,
    'cancelled': false,
    'items': [
      for (final row in rows.take(count))
        if (LuaPublicVideo.describe(row) case final value?)
          projectLuaContentItem(
            LuaMedia.project(
              value,
              scope: call.scope,
              permissions: call.permissions,
              fields: plan.fields,
            ),
            'search',
            plan.fields,
            permissions: call.permissions,
          ),
    ],
    if (more && plan.page < luaDataLimits['maxPages']!)
      'nextPage': plan.page + 1,
  };
}

/// The object layer reuses the data provider's account epoch, throttling,
/// projection and short-lived folder handles. It never follows script links.
Future<LuaRow> _resolveObject(LuaInvocation call) async {
  final args = call.args;
  final ref = args['ref'];
  final relation = args['relation'] ?? 'self';
  if (ref is! Map || ref.length != 2 || relation is! String) {
    throw const FormatException('ref');
  }
  final type = ref['type'];
  final id = ref['id'];
  final source = luaObjectResolvers[type]?[relation];
  if (source == null ||
      id is! String ||
      id.isEmpty ||
      id.length > 96 ||
      relation != 'videos' && args.containsKey('page')) {
    throw const FormatException('reference');
  }
  if (!call.permissions.contains(luaDataSources[source]) ||
      (relation == 'avatar' || relation == 'cover') &&
          !call.permissions.contains('media.read')) {
    throw StateError('permission');
  }
  final resultType = switch (relation) {
    'author' || 'owner' => 'User',
    'stats' => 'LuaContentStats',
    'cover' || 'avatar' => 'Image',
    'videos' => 'Video',
    _ => type as String,
  };
  final fields = args['fields'] ?? const [];
  final allowed = describeLuaObject(resultType)!['fields'] as Map;
  if (fields is! List ||
      fields.length > allowed.length ||
      fields.any((field) => !allowed.containsKey(field))) {
    throw const FormatException('fields');
  }
  final query = <String, Object?>{
    'source': source,
    if (type == 'Video') 'bvid': id,
    if (type == 'User') 'mid': id,
    if (type == 'Folder') 'folder': int.tryParse(id),
    'page': ?args['page'],
    'fields': switch (source) {
      'profile' => ['author'],
      'video' when relation != 'self' => [relation],
      _ => fields,
    },
  };
  final raw = await _query(call, input: query) as LuaRow;
  if (!call.active) throw StateError('stale');
  final result = <LuaRow>[];
  for (final item in (raw['items'] as List).cast<LuaRow>()) {
    Object? projected = item;
    if (source == 'profile') {
      projected = item['author'];
      if (relation == 'avatar' && projected is Map) {
        projected = projected['avatar'];
      }
    } else if (source == 'video' && relation != 'self') {
      projected = item[relation];
    }
    if (projected is! Map) continue;
    result.add({
      for (final field in allowed.keys.cast<String>())
        if (fields.isEmpty ||
            fields.contains(field) ||
            resultType == 'Video' && (field == 'type' || field == 'source'))
          field: ?projected[field],
    });
  }
  return {'type': resultType, 'items': result, 'nextPage': ?raw['nextPage']};
}
