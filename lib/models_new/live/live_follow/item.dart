import 'package:ex_piliplus/utils/parse_int.dart';

class LiveFollowItem {
  int? uid;
  String? face;
  int? roomid;
  String? uname;
  String? title;
  String? areaName;
  String? textSmall;
  String? roomCover;

  LiveFollowItem({
    this.uid,
    this.face,
    this.roomid,
    this.uname,
    this.title,
    this.areaName,
    this.textSmall,
    this.roomCover,
  });

  factory LiveFollowItem.fromJson(Map<String, dynamic> json) => LiveFollowItem(
    uid: safeToInt(json['uid'] ?? json['mid']),
    face: json['face'] as String?,
    roomid: safeToInt(json['roomid'] ?? json['room_id']),
    uname: json['uname'] as String?,
    title: json['title'] as String?,
    areaName: json['area_name'] as String?,
    textSmall: json['text_small'] as String?,
    roomCover: json['room_cover'] as String?,
  );
}
