import 'package:ex_piliplus/models_new/video/video_play_info/subtitle.dart';

class SubtitleInfo {
  List<Subtitle>? subtitles;

  SubtitleInfo.fromJson(Map<String, dynamic> json) {
    if (json['subtitles'] case final List list when list.isNotEmpty) {
      subtitles = [
        for (var index = 0; index < list.length; index++)
          Subtitle.fromJson({
            ...list[index] as Map<String, dynamic>,
            'source_index': index,
          }),
      ]..sort();
    }
  }
}
