import 'package:ex_piliplus/models/common/sponsor_block/segment_type.dart';
import 'package:ex_piliplus/utils/extension/iterable_ext.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

class SegmentItemModel {
  static const smartSkipDetectorVersion = 2;
  String? cid;
  String category;
  String? actionType;
  List<int> segment;
  String uuid;
  num? videoDuration;
  int? votes;
  bool autoEligible;
  String? source;
  String? server;
  int? detectorVersion;

  bool get isLocal => source == 'biliSmartSkip';

  bool get isCurrentSmartSkip =>
      isLocal && detectorVersion == smartSkipDetectorVersion;

  SegmentItemModel({
    this.cid,
    required this.category,
    this.actionType,
    required this.segment,
    required this.uuid,
    this.videoDuration,
    this.votes,
    this.autoEligible = true,
    this.source,
    this.server,
    this.detectorVersion,
  });

  factory SegmentItemModel.fromSmartSkip({
    required int cid,
    required int durationMs,
    required int startMs,
    required int endMs,
    required bool autoEligible,
  }) => SegmentItemModel(
    cid: cid.toString(),
    category: SegmentType.sponsor.name,
    actionType: 'skip',
    segment: [startMs, endMs],
    uuid: 'local:$cid:$startMs:$endMs',
    videoDuration: durationMs,
    autoEligible: autoEligible,
    source: 'biliSmartSkip',
    detectorVersion: smartSkipDetectorVersion,
  );

  factory SegmentItemModel.fromJson(Map<String, dynamic> json) =>
      SegmentItemModel(
        cid: json["cid"],
        category: json["category"],
        actionType: json["actionType"],
        segment: (json["segment"] as List)
            .map((e) => ((e as num) * 1000).round())
            .toList(),
        uuid: json["UUID"],
        videoDuration: json["videoDuration"] == null
            ? null
            : (json["videoDuration"] as num) * 1000,
        votes: json["votes"],
      );

  factory SegmentItemModel.fromPgcJson(
    Map<String, dynamic> json,
    num? videoDuration,
  ) => SegmentItemModel(
    category: switch (json['clipType']) {
      'CLIP_TYPE_OP' => SegmentType.intro.name,
      'CLIP_TYPE_ED' => SegmentType.outro.name,
      _ => SegmentType.sponsor.name,
    },
    segment: [
      ((json['start'] as num) * 1000).round(),
      ((json['end'] as num) * 1000).round(),
    ],
    uuid: '',
    videoDuration: videoDuration,
  );

  Map<String, dynamic> toJson() => {
    'cid': ?cid,
    'category': category,
    'actionType': ?actionType,
    'segment': segment,
    'UUID': uuid,
    'videoDuration': ?videoDuration,
    'votes': ?votes,
    'autoEligible': autoEligible,
    'source': ?source,
    'server': ?server,
    'detectorVersion': ?detectorVersion,
  };

  factory SegmentItemModel.fromNormalizedJson(Map<String, dynamic> json) =>
      SegmentItemModel(
        cid: json["cid"],
        category: json["category"],
        actionType: json["actionType"],
        segment: (json["segment"] as List).fromCast<int>(),
        uuid: json["UUID"],
        videoDuration: json["videoDuration"],
        votes: json["votes"],
        autoEligible:
            json['source'] == 'biliSmartSkip' &&
                json['detectorVersion'] != smartSkipDetectorVersion
            ? false
            : json['autoEligible'] as bool? ?? true,
        source: json['source'] as String?,
        server: json['server'] as String?,
        detectorVersion: json['detectorVersion'] as int?,
      );

  static List<SegmentItemModel>? fromCache(dynamic segments) {
    if (segments == null) return null;
    try {
      return (segments as List?)
          ?.map((e) => SegmentItemModel.fromNormalizedJson(e))
          .toList();
    } catch (_) {
      if (kDebugMode) rethrow;
    }
    return null;
  }
}
