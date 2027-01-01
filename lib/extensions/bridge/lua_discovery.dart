import 'package:yuri/extensions/bridge/lua_media.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/common/account_type.dart';
import 'package:yuri/models/dynamics/result.dart';
import 'package:yuri/models/dynamics/up.dart';
import 'package:yuri/models_new/fav/fav_detail/data.dart';
import 'package:yuri/models_new/fav/fav_detail/media.dart';
import 'package:yuri/models_new/follow/data.dart';
import 'package:yuri/models_new/history/data.dart';
import 'package:yuri/models_new/history/list.dart';
import 'package:yuri/models_new/later/data.dart';
import 'package:yuri/models_new/later/list.dart';
import 'package:yuri/models_new/live/live_feed_index/card_data.dart';
import 'package:yuri/models_new/live/live_feed_index/card_data_item.dart';
import 'package:yuri/models_new/live/live_feed_index/card_list.dart';
import 'package:yuri/models_new/live/live_feed_index/card_data_list_item.dart';
import 'package:yuri/models_new/live/live_feed_index/data.dart';
import 'package:yuri/models_new/live/live_follow/data.dart';
import 'package:yuri/models_new/live/live_follow/item.dart';
import 'package:yuri/models_new/live/live_second_list/data.dart';
import 'package:yuri/pages/common/common_list_controller.dart';
import 'package:yuri/extensions/bridge/lua_content.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/accounts/account.dart';

typedef LuaDiscoveryFields = Map<String, Object?>;

/// Project only display responses. Library snapshots, statistics, queues,
/// mutations and account-management requests must retain their original data.
abstract final class LuaDiscovery {
  static final _serverOrder = Expando<int>();
  static final _pages = Expando<({int removed, Object? tail})>();

  static int removed(Object response) => _pages[response]?.removed ?? 0;

  static HistoryItemModel? historyTail(HistoryData response) =>
      _pages[response]?.tail as HistoryItemModel? ?? response.list?.lastOrNull;

  static Map<String, String>? _actor(int? id, String? name) =>
      (id == null || id <= 0) && (name == null || name.isEmpty)
      ? null
      : {
          if (id != null && id > 0) 'id': id.toString(),
          if (name != null && name.isNotEmpty) 'name': name,
        };

  static LuaDiscoveryFields _entry(
    String type,
    Object? id,
    int? mid,
    String? name, {
    String? title,
    String? avatar,
    String? cover,
    int? publishedAt,
    int? duration,
    int? progress,
  }) {
    final author = _actor(mid, name);
    if (author != null) LuaMedia.link(author, avatar: avatar);
    return LuaMedia.link(<String, Object?>{
      'type': type,
      if (id != null && id != 0 && id != '') 'id': id.toString(),
      'author': ?author,
      'owner': ?author,
      'title': ?title,
      if (publishedAt != null && publishedAt > 0) 'publishedAt': publishedAt,
      'duration': ?duration,
      'progress': ?progress,
    }, cover: cover);
  }

  static LuaDiscoveryFields dynamicPost(DynamicItemModel item) {
    final module = item.modules.moduleDynamic;
    final author = item.modules.moduleAuthor;
    final original = item.orig;
    final owner = original?.modules.moduleAuthor;
    final major = module?.major;
    final stats = item.modules.moduleStat;
    return LuaMedia.link(
      <String, Object?>{
        ..._entry(
          'dynamic',
          item.idStr,
          author?.mid,
          author?.name,
          avatar: author?.face,
          title:
              major?.archive?.title ??
              major?.opus?.title ??
              major?.ugcSeason?.title ??
              major?.pgc?.title ??
              major?.courses?.title,
          publishedAt: author?.pubTs,
        ),
        'text': ?(module?.desc?.text ?? major?.opus?.summary?.text),
        'category': ?item.type,
        'isPinned': ?author?.isTop,
        if (major?.archive case final archive?)
          'resource': {
            'type': 'video',
            'id': ?archive.aid?.toString(),
            if (archive.bvid?.startsWith('BV') == true) 'bvid': archive.bvid,
            'title': ?archive.title,
          },
        if (original != null)
          'parent': _entry(
            'dynamic',
            original.idStr,
            owner?.mid,
            owner?.name,
            avatar: owner?.face,
            publishedAt: owner?.pubTs,
          ),
        if (stats != null)
          'stats': {
            'likes': ?stats.like?.count,
            'shares': ?stats.forward?.count,
            'comments': ?stats.comment?.count,
          },
      },
      cover:
          major?.archive?.cover ?? major?.pgc?.cover ?? major?.ugcSeason?.cover,
      images: major?.opus?.pics?.map((p) => p.url ?? p.src),
    );
  }

  static LuaDiscoveryFields room(CardLiveItem item) =>
      LuaMedia.link(<String, Object?>{
        ..._entry(
          'live',
          item.roomid,
          item.uid,
          item.uname,
          title: item.title,
          avatar: item.face,
        ),
        'category': ?item.areaName,
      }, cover: item.cover);

  static LuaDiscoveryFields _followRoom(LiveFollowItem item) =>
      LuaMedia.link(<String, Object?>{
        ..._entry(
          'live',
          item.roomid,
          item.uid,
          item.uname,
          title: item.title,
          avatar: item.face,
        ),
        'category': ?item.areaName,
      }, cover: item.roomCover);

  static LuaDiscoveryFields author(UpItem item) => item is LiveUserItem
      ? _entry(
          'live',
          item.roomId,
          item.mid,
          item.uname,
          title: item.title,
          avatar: item.face,
        )
      : _entry('user', item.mid, item.mid, item.uname, avatar: item.face);

  static LuaDiscoveryFields? watched(HistoryItemModel item) {
    final business = item.history.business;
    final type = switch (business) {
      'archive' || 'pgc' => 'video',
      'article' => 'article',
      'live' => 'live',
      _ => null,
    };
    if (type == null) return null;
    return LuaMedia.link(
      <String, Object?>{
        ..._entry(
          type,
          item.history.bvid ?? item.history.oid,
          item.authorMid,
          item.authorName,
          title: item.title,
          duration: item.duration,
          progress: item.progress,
        ),
        'bvid': ?item.history.bvid,
        'cid': ?item.history.cid?.toString(),
        'viewedAt': ?item.viewAt,
        'category': ?item.tagName,
      },
      cover: item.cover,
      images: item.covers,
    );
  }

  static LuaDiscoveryFields? favorite(FavDetailItemModel item) {
    if ((item.type != 2 && item.type != 24) ||
        item.attr == 1 ||
        item.attr == 9) {
      return null;
    }
    return LuaMedia.link(<String, Object?>{
      ..._entry(
        'video',
        item.bvid ?? item.id,
        item.upper?.mid,
        item.upper?.name,
        avatar: item.upper?.face,
        title: item.title,
        duration: item.duration,
      ),
      'bvid': ?item.bvid,
      'cid': ?item.ugc?.firstCid?.toString(),
      'favoritedAt': ?item.favTime,
      'publishedAt': ?item.pubtime,
      'stats': {
        'views': ?item.cntInfo?.play,
        'danmaku': ?item.cntInfo?.danmaku,
      },
    }, cover: item.cover);
  }

  static LuaDiscoveryFields later(LaterItemModel item) =>
      LuaMedia.link(<String, Object?>{
        ..._entry(
          'video',
          item.bvid ?? item.aid,
          item.owner?.mid,
          item.owner?.name,
          avatar: item.owner?.face,
          title: item.title,
          publishedAt: item.pubdate,
          duration: item.duration,
          progress: item.progress,
        ),
        'bvid': ?item.bvid,
        'cid': ?item.cid?.toString(),
        'stats': {'views': ?item.stat?.view, 'danmaku': ?item.stat?.danmaku},
      }, cover: item.pic);

  // The following rail in live-feed is fetched with the recommendation
  // account. Do not disclose it to scripts authorised by a different login.
  static Future<LoadingState<LiveIndexData>> liveRail(
    Future<LoadingState<LiveIndexData>> request, {
    LuaService? service,
  }) {
    if (!LuaContent.has('following', service: service) ||
        !Accounts.main.isLogin ||
        !identical(Accounts.get(AccountType.recommend), Accounts.main)) {
      return request;
    }
    return display(request, 'following', service: service);
  }

  static Future<LoadingState<R>> display<R extends Object>(
    Future<LoadingState<R>> request,
    String source, {
    Account? historyAccount,
    LuaService? service,
  }) {
    if (!LuaContent.has(source, service: service)) return request;
    if (source == 'history') {
      if (!Accounts.heartbeat.isLogin ||
          !identical(historyAccount, Accounts.heartbeat)) {
        return request;
      }
    } else if (source != 'live' && !Accounts.main.isLogin) {
      return request;
    }
    // Capture before awaiting the network. An in-flight request from A must
    // never be projected into scripts which have just been authorised by B.
    final revision = Accounts.libraryRevision.value;
    final main = Accounts.mainRevision.value;
    final recommend = Accounts.recommendRevision.value;
    bool current() =>
        revision == Accounts.libraryRevision.value &&
        main == Accounts.mainRevision.value &&
        ((source != 'live' && R != LiveIndexData) ||
            recommend == Accounts.recommendRevision.value);
    return request.then((result) async {
      if (!current()) return const Error(null);
      if (result case Success(:final response)) {
        await _process(response, source, current, service);
      }
      return current() ? result : const Error(null);
    });
  }

  static Future<void> _process(
    Object data,
    String source,
    bool Function() current,
    LuaService? service,
  ) async {
    Future<List<T>?> apply<T>(
      List<T>? rows,
      LuaDiscoveryFields? Function(T) describe, {
      bool track = true,
    }) async {
      if (rows == null || rows.isEmpty || !current()) return rows;
      final result = await LuaContent.process<T>(
        rows,
        source: source,
        describe: describe,
        stillCurrent: current,
        service: service,
        allowSort:
            data is! DynamicsDataModel ||
            !(data.items?.any(
                  (e) =>
                      e.modules.moduleFold != null ||
                      e.modules.moduleAuthor?.isTop == true,
                ) ??
                false),
      );
      if (!current() || identical(result, rows)) return rows;
      if (track && (data is HistoryData || result.length != rows.length)) {
        _pages[data] = (removed: rows.length - result.length, tail: rows.last);
      }
      return result.toList();
    }

    switch (data) {
      case HistoryData() when source == 'history':
        data.list = await apply(data.list, watched);
      case LaterData() when source == 'watchLater':
        data.list = await apply(data.list, later);
      case FavDetailData() when source == 'favorites':
        data.medias = await apply(data.medias, favorite);
      case FollowData() when source == 'following':
        data.list = await apply(data.list, author);
      case FollowUpModel() when source == 'following':
        data.upList = await apply(data.upList, author);
        final live = data.liveUsers;
        if (live != null) {
          live.items = await apply(live.items, author, track: false);
        }
      case LiveFollowData() when source == 'following':
        data.list = await apply(data.list, _followRoom);
      case LiveSecondData() when source == 'live':
        data.cardList = await apply(data.cardList, room);
      case LiveIndexData() when source == 'following':
        final follow = data.followItem;
        final idol = follow?.cardData?.myIdolV1;
        if (idol != null &&
            identical(Accounts.main, Accounts.get(AccountType.recommend))) {
          final visible = await apply(idol.list, room, track: false);
          if (!identical(visible, idol.list)) {
            data.followItem = LiveCardList(
              cardType: follow?.cardType,
              cardData: CardData(
                myIdolV1: CardDataItem(
                  list: visible,
                  extraInfo: idol.extraInfo,
                ),
              ),
            );
          }
        }
      case LiveIndexData() when source == 'live':
        data.cardList = await apply(data.cardList, (item) {
          final model = item.cardData?.smallCardV1;
          return model == null ? null : room(model);
        });
        for (final card in data.cardList ?? const []) {
          final model = card.cardData?.smallCardV1;
          if (model != null) LuaContent.copyBadge(card, model);
        }
      case DynamicsDataModel() when source == 'dynamics':
        final original = data.items;
        final rows = await apply(original, dynamicPost);
        if (rows != null && !identical(rows, original)) {
          // The fold control reveals consecutive rows by position. Keep a
          // fold atomic rather than letting a score reveal unrelated posts.
          data.items = orderPosts(original!, rows);
        }
    }
  }

  // Update probes and reading markers compare server order, not a script's
  // score. Keep only the rank on each retained row, never a second page.
  static List<DynamicItemModel> chronology(List<DynamicItemModel> items) {
    if (items.isEmpty || _serverOrder[items.first] == null) return items;
    return [...items]
      ..sort((a, b) => (_serverOrder[a] ?? 0).compareTo(_serverOrder[b] ?? 0));
  }

  static List<DynamicItemModel> orderPosts(
    List<DynamicItemModel> original,
    List<DynamicItemModel> visible,
  ) {
    final keep = visible.toSet();
    var hasFold = false;
    for (var i = 0; i < original.length; i++) {
      final item = original[i];
      if (keep.contains(item)) _serverOrder[item] = i;
      final fold = item.modules.moduleFold;
      if (fold == null) continue;
      hasFold = true;
      // When any member of a fold is filtered, dissolve it. The UI expands
      // children by position, so leaving stale IDs could reveal another post.
      final length = fold.ids?.length ?? 0;
      final children = original.skip(i + 1).take(length).toList();
      if (!keep.contains(item) ||
          children.length != length ||
          !children.every(keep.contains)) {
        item.modules.moduleFold = null;
        for (final child in children.where(keep.contains)) {
          child.visible = true;
        }
      }
    }
    return hasFold ? original.where(keep.contains).toList() : visible;
  }
}

/// If a whole page is filtered, advance the *server* cursor, not the visible
/// row count. Allow at most two extra pages per gesture, never a second fetch
/// after a superseding refresh / account change.
mixin LuaDiscoveryPaging<R, T> on CommonListController<R, T> {
  bool _filteredEmpty = false;
  int _hidden = 0;

  List<T>? discoveryRows(Object data, List<T>? rows) {
    final removed = LuaDiscovery.removed(data);
    _hidden += removed;
    _filteredEmpty = removed > 0 && rows != null && rows.isEmpty;
    return rows;
  }

  int serverLength(int visible) => visible + _hidden;

  @override
  bool get endIfNullOrEmpty => !_filteredEmpty && super.endIfNullOrEmpty;

  @override
  Future<void> queryData([bool isRefresh = true]) async {
    if (isClosed || (!isRefresh && (isLoading || isEnd))) return;
    if (isRefresh) _hidden = 0;
    final revision = Accounts.libraryRevision.value;
    final main = Accounts.mainRevision.value;
    final recommend = Accounts.recommendRevision.value;
    for (int attempt = 0; attempt <= 2; attempt++) {
      _filteredEmpty = false;
      final pending = super.queryData(attempt == 0 && isRefresh);
      final generation = requestGeneration;
      await pending;
      if (isClosed ||
          generation != requestGeneration ||
          revision != Accounts.libraryRevision.value ||
          main != Accounts.mainRevision.value ||
          recommend != Accounts.recommendRevision.value) {
        return;
      }
      if (!_filteredEmpty) {
        // Preserve a manual retry when an automatic continuation failed.
        if (attempt > 0 && filteredPagePending) loadingState.refresh();
        return;
      }
      checkIsEnd(loadingState.value.dataOrNull?.length ?? 0);
      if (isEnd) return;
      // CommonListController normally increments page only on non-empty rows.
      page++;
      // An existing list may still be in the viewport's load-more zone.
      // Pause automatic calls until an explicit gesture, including on error.
      filteredPagePending = true;
      if (attempt == 2) loadingState.refresh();
    }
  }
}
