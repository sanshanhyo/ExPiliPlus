import 'package:yuri/extensions/bridge/lua_media.dart';
import 'package:yuri/models_new/video/video_detail/data.dart';

/// Immutable public subject fields captured from the active request. Never
/// derive the creator from the signed-in viewer, a reply author or a DM hash.
final class LuaTextResource {
  const LuaTextResource({
    required this.type,
    this.id,
    this.ownerId,
    this.ownerName,
    this.ownerFace,
    this.cover,
    this.title,
    this.bvid,
    this.cid,
    this.publishedAt,
  });

  final String type;
  final int? id;
  final int? ownerId;
  final String? ownerName, ownerFace, cover;
  final String? title;
  final String? bvid;
  final int? cid;
  final int? publishedAt;

  factory LuaTextResource.video({
    required int aid,
    required String bvid,
    required int cid,
    VideoDetailData? detail,
  }) {
    // Intro data and play URLs load in parallel; the previous episode can
    // still be in the controller while a new CID is already playing.
    if (aid <= 0 ||
        detail?.aid != aid ||
        (detail?.bvid?.isNotEmpty == true && detail?.bvid != bvid)) {
      detail = null;
    }
    return LuaTextResource(
      type: 'video',
      id: aid,
      bvid: bvid,
      cid: cid,
      title: detail?.title,
      ownerId: detail?.owner?.mid,
      ownerName: detail?.owner?.name,
      ownerFace: detail?.owner?.face,
      cover: detail?.pic,
      publishedAt: detail?.pubdate,
    );
  }

  factory LuaTextResource.reply({
    required int type,
    required int oid,
    required int upMid,
    LuaTextResource? video,
  }) {
    final subject = switch (type) {
      1 => 'video',
      11 || 17 => 'dynamic',
      12 => 'article',
      14 || 47 => 'audio',
      27 => 'match',
      33 => 'course',
      _ => 'subject',
    };
    if (subject != 'video' ||
        video?.id != oid ||
        (upMid > 0 && (video?.ownerId ?? 0) > 0 && upMid != video?.ownerId)) {
      video = null;
    }
    return LuaTextResource(
      type: subject,
      id: oid,
      ownerId: upMid > 0 ? upMid : video?.ownerId,
      ownerName: video?.ownerName,
      ownerFace: video?.ownerFace,
      cover: video?.cover,
      title: video?.title,
      cid: video?.cid,
      bvid: video?.bvid,
      publishedAt: video?.publishedAt,
    );
  }

  Map<String, Object?> fields() {
    final owner = LuaMedia.link(<String, Object?>{
      if ((ownerId ?? 0) > 0) 'id': ownerId.toString(),
      if (ownerName?.isNotEmpty == true) 'name': ownerName,
    }, avatar: ownerFace);
    return {
      if (owner.isNotEmpty) 'owner': owner,
      if ((id ?? 0) > 0) 'resourceId': id.toString(),
      'resourceType': type,
      if ((cid ?? 0) > 0) 'cid': cid.toString(),
      if (bvid?.isNotEmpty == true) 'bvid': bvid,
      'resource': LuaMedia.link(<String, Object?>{
        'type': type,
        if ((id ?? 0) > 0) 'id': id.toString(),
        if (owner.isNotEmpty) 'owner': owner,
        if ((cid ?? 0) > 0) 'cid': cid.toString(),
        if (bvid?.isNotEmpty == true) 'bvid': bvid,
        if (title?.isNotEmpty == true) 'title': title,
        if ((publishedAt ?? 0) > 0) 'publishedAt': publishedAt,
      }, cover: cover),
    };
  }
}
