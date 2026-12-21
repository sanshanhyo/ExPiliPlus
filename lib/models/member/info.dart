import 'package:ex_piliplus/models/model_avatar.dart';
import 'package:ex_piliplus/models_new/live/live_feed_index/watched_show.dart';

class MemberInfoModel {
  MemberInfoModel({
    this.mid,
    this.name,
    this.sex,
    this.face,
    this.sign,
    this.level,
    this.isFollowed,
    this.topPhoto,
    this.official,
    this.vip,
    this.liveRoom,
    this.isSeniorMember,
  });

  int? mid;
  String? name;
  String? sex;
  String? face;
  String? sign;
  int? level;
  bool? isFollowed;
  String? topPhoto;
  BaseOfficialVerify? official;
  Vip? vip;
  LiveRoom? liveRoom;
  int? isSeniorMember;

  MemberInfoModel.fromJson(Map<String, dynamic> json) {
    mid = json['mid'];
    name = json['name'];
    sex = json['sex'];
    face = json['face'];
    sign = json['sign'];
    level = json['level'];
    isFollowed = json['is_followed'];
    final cover = webSpaceCover(json)?.trim();
    topPhoto =
        cover != null && (cover.startsWith('bfs/') || cover.startsWith('/bfs/'))
        ? 'https://i0.hdslb.com/${cover.replaceFirst(RegExp('^/'), '')}'
        : cover;
    official = json['official'] == null
        ? null
        : BaseOfficialVerify.fromJson(json['official']);
    if (json['vip'] != null) vip = Vip.fromJson(json['vip']);
    liveRoom = json['live_room'] != null
        ? LiveRoom.fromJson(json['live_room'])
        : null;
    isSeniorMember = json['is_senior_member'];
  }
}

class LiveRoom {
  LiveRoom({
    this.roomStatus,
    this.liveStatus,
    this.url,
    this.title,
    this.cover,
    this.roomId,
    this.roundStatus,
    this.watchedShow,
  });

  int? roomStatus;
  int? liveStatus;
  String? url;
  String? title;
  String? cover;
  int? roomId;
  int? roundStatus;
  WatchedShow? watchedShow;

  LiveRoom.fromJson(Map<String, dynamic> json) {
    roomStatus = json['roomStatus'];
    liveStatus = json['liveStatus'];
    url = json['url'];
    title = json['title'];
    cover = json['cover'];
    roomId = json['roomid'];
    roundStatus = json['roundStatus'];
    watchedShow = json['watched_show'] == null
        ? null
        : WatchedShow.fromJson(json['watched_show']);
  }
}

// The desktop space uses the 200px header rendition, including a distinct
// artwork set for legacy numbered themes. The app decoration is independent.
String? webSpaceCover(Map<String, dynamic> data) {
  const themes = {
    1: 'spring',
    2: 'bike',
    3: 'starry_sky',
    4: 'star_cluster',
    5: 'become_idol',
    6: 'greenery',
    7: 'lolita',
    9: 'dark_door',
    10: 'star_war',
    11: 'universe',
    12: 'ace_agent',
    13: 'wonderland',
    14: 'sunny',
    15: 'extracurricular',
  };
  final v2 = data['top_photo_v2'];
  final theme = data['theme'];
  if (v2 is Map) {
    final wide = v2['l_200h_img'];
    if (wide is String && wide.trim().isNotEmpty) return wide;
    final name = themes[int.tryParse(v2['sid'].toString())];
    if (name != null) {
      return 'https://i0.hdslb.com/bfs/static/jinkela/long/images/fresh_space_toutu_$name.png';
    }
    final original = v2['l_img'];
    if (original is String && original.trim().isNotEmpty) return original;
  }
  if (theme is Map) {
    final url = theme['toutu'];
    if (url is String && url.trim().isNotEmpty) return url;
  }
  return data['top_photo'] as String?;
}
