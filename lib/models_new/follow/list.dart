import 'package:ex_piliplus/models/dynamics/up.dart';
import 'package:ex_piliplus/models/model_avatar.dart';

class FollowItemModel extends UpItem {
  int? attribute;
  bool special;
  String? sign;
  BaseOfficialVerify? officialVerify;

  FollowItemModel({
    required super.mid,
    this.attribute,
    this.special = false,
    super.uname,
    super.face,
    this.sign,
    this.officialVerify,
  });

  factory FollowItemModel.fromJson(Map<String, dynamic> json) =>
      FollowItemModel(
        mid: json['mid'] as int? ?? 0,
        attribute: json['attribute'] as int?,
        special: json['special'] == 1 || json['special'] == true,
        uname: json['uname'] as String?,
        face: json['face'] as String?,
        sign: json['sign'] as String?,
        officialVerify: json['official_verify'] == null
            ? null
            : BaseOfficialVerify.fromJson(
                json['official_verify'] as Map<String, dynamic>,
              ),
      );
}
