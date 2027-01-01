import 'package:yuri/extensions/bridge/lua_media.dart';
import 'package:yuri/grpc/bilibili/app/interfaces/v1.pb.dart' show Arc;
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/horizontal_video_model.dart';
import 'package:yuri/models/model_hot_video_item.dart';
import 'package:yuri/models/model_rec_video_item.dart';
import 'package:yuri/models/model_video.dart';
import 'package:yuri/models/model_owner.dart';
import 'package:yuri/models/search/result.dart';
import 'package:yuri/models_new/space/space_archive/item.dart';
import 'package:yuri/extensions/bridge/lua_content.dart';

/// Public feed allow-list. Never pass raw API maps, keywords, URLs, viewing
/// progress, recommendation reasons or relationship flags into a plugin.
abstract final class LuaPublicVideo {
  static Map<String, Object?> _author(int? mid, String? name, String? avatar) =>
      LuaMedia.link(<String, Object?>{
        if (mid != null && mid > 0) 'id': mid.toString(),
        if (name != null && name.isNotEmpty) 'name': name,
      }, avatar: avatar);

  static Map<String, Object?>? describe(
    Object? item, {
    int? spaceId,
    String? parentBvid,
  }) {
    final user = switch (item) {
      SearchUser() => (item.mid, item.uname, item.fans, item.videos, item.upic),
      SearchUserItemModel() => (
        item.mid,
        item.uname,
        item.fans,
        item.videos,
        item.upic,
      ),
      _ => null,
    };
    if (user != null) {
      final owner = _author(
        user.$1,
        user.$2?.replaceAll(RegExp(r'</?em[^>]*>'), ''),
        user.$5,
      );
      return {
        'type': 'uploader',
        'id': ?owner['id'],
        'title': ?owner['name'],
        'author': owner,
        'owner': owner,
        'stats': {'followers': ?user.$3, 'videos': ?user.$4},
      };
    }
    if (item is Arc) {
      final arc = item.archive;
      final author = _author(
        arc.author.mid.toInt() > 0 ? arc.author.mid.toInt() : spaceId,
        arc.author.name,
        arc.author.face,
      );
      return LuaMedia.link(<String, Object?>{
        'type': 'video',
        if (arc.hasAid()) 'id': arc.aid.toString(),
        'title': arc.title,
        'author': author,
        'owner': author,
        if (arc.pubdate.toInt() > 0) 'publishedAt': arc.pubdate.toInt(),
        if (arc.ctime.toInt() > 0) 'createdAt': arc.ctime.toInt(),
        if (arc.hasDuration()) 'duration': arc.duration.toInt(),
        if (arc.hasTypeName()) 'category': arc.typeName,
        if (arc.tags.isNotEmpty) 'tags': arc.tags.take(16).toList(),
        if (arc.hasStat())
          'stats': {
            if (arc.stat.hasView()) 'views': arc.stat.view,
            if (arc.stat.hasDanmaku()) 'danmaku': arc.stat.danmaku,
            if (arc.stat.hasLike()) 'likes': arc.stat.like,
            if (arc.stat.hasReply()) 'replies': arc.stat.reply,
            if (arc.stat.hasFav()) 'favorites': arc.stat.fav,
            if (arc.stat.hasShare()) 'shares': arc.stat.share,
            if (arc.stat.hasCoin()) 'coins': arc.stat.coin,
          },
      }, cover: arc.pic);
    }
    if (item is! BaseSimpleVideoItemModel ||
        (item is HorizontalVideoModel && item.isLive == true) ||
        (item is BaseRcmdVideoItemModel &&
            item.goto != null &&
            item.goto != 'av') ||
        (item is SpaceArchiveItem && item.goto != null && item.goto != 'av')) {
      return null;
    }
    final stat = item.stat;
    final owner = item.owner;
    final author = _author(
      (owner.mid ?? 0) > 0 ? owner.mid : spaceId,
      owner.name,
      owner is Owner ? owner.face : null,
    );
    final published = switch (item) {
      BaseVideoItemModel() => item.pubdate,
      SpaceArchiveItem() => item.publishedAt,
      _ => null,
    };
    final id = switch (item) {
      BaseVideoItemModel() => item.aid?.toString(),
      SpaceArchiveItem() => item.param,
      _ => null,
    };
    return LuaMedia.link(<String, Object?>{
      'type': 'video',
      'id': ?(item.bvid?.isNotEmpty == true ? item.bvid : id),
      'bvid': ?item.bvid,
      if ((item.cid ?? 0) > 0) 'cid': item.cid.toString(),
      'title': item.title,
      if (author.isNotEmpty) 'author': author,
      if (author.isNotEmpty) 'owner': author,
      if (published != null && published > 0) 'publishedAt': published,
      if (item.duration >= 0) 'duration': item.duration,
      if (item is HotVideoItemModel) ...{
        'category': ?item.tname,
        'rank': ?item.rankPosition,
        if ((item.ctime ?? 0) > 0) 'createdAt': item.ctime,
      },
      if (item is SearchVideoItemModel && item.tag?.isNotEmpty == true)
        'tags': item.tag!.split(',').take(16).toList(),
      if (parentBvid != null) 'parent': {'type': 'video', 'id': parentBvid},
      'stats': {
        'views': ?stat.view,
        'likes': ?stat.like,
        'danmaku': ?stat.danmu,
        if (stat is HotStat) ...{
          'favorites': ?stat.favorite,
          'coins': ?stat.coin,
          'shares': ?stat.share,
          'replies': ?stat.reply,
        },
        if (stat is SearchStat) ...{
          'favorites': ?stat.favorite,
          'replies': ?stat.reply,
        },
      },
    }, cover: item.cover);
  }

  static Future<List<T>> apply<T>(
    String source,
    List<T> items, {
    int? spaceId,
    String? parentBvid,
    bool Function()? stillCurrent,
  }) => LuaContent.process<T>(
    items,
    source: source,
    describe: (item) =>
        describe(item, spaceId: spaceId, parentBvid: parentBvid),
    stillCurrent: stillCurrent,
  );

  /// Consume at most two more pages when an entire nonempty page was hidden.
  /// The caller owns its normal page++ after publishing the final response.
  static Future<LoadingState<R>> page<R, T>({
    required String source,
    required int first,
    required Future<LoadingState<R>> Function(int) fetch,
    required List<T>? Function(R) rows,
    required R Function(R, List<T>) replace,
    required bool Function() current,
    required void Function(int, bool) consumed,
    int? spaceId,
    bool Function(R, int)? hasMore,
    Future<List<T>> Function(List<T>)? transform,
  }) async {
    var page = first;
    final deadline = Stopwatch()..start();
    while (true) {
      final result = await fetch(page);
      if (result is! Success<R> || !current()) return result;
      final data = result.response;
      final list = rows(data);
      if (list == null || list.isEmpty) {
        consumed(page, false);
        return result;
      }
      final filtered =
          await (transform?.call(list) ??
              apply(source, list, spaceId: spaceId, stillCurrent: current));
      if (!current()) return result;
      if (filtered.isNotEmpty ||
          page - first >= 2 ||
          deadline.elapsed >= const Duration(seconds: 3) ||
          hasMore?.call(data, page) == false) {
        consumed(page, filtered.isEmpty && hasMore?.call(data, page) != false);
        return Success(replace(data, filtered));
      }
      page++;
    }
  }
}
