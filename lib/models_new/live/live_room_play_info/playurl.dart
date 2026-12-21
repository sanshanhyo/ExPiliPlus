import 'package:ex_piliplus/models/common/video/base_quality.dart';
import 'package:ex_piliplus/models_new/live/live_room_play_info/stream.dart';

class Playurl {
  late List<Stream> stream;

  Playurl({
    required this.stream,
  });

  Playurl.fromJson(Map<String, dynamic> json) {
    final liveQn = (json['g_qn_desc'] as List<dynamic>?)
        ?.map((e) => LiveQuality.fromJson(e as Map<String, dynamic>))
        .toList();
    stream = (json['stream'] as List<dynamic>)
        .map((e) => Stream.fromJson(e as Map<String, dynamic>, liveQn))
        .toList();
    // The player and the source picker both index into this hierarchy.
    // A partially populated response must not expose an unusable branch.
    for (final protocol in stream) {
      for (final format in protocol.format) {
        for (final codec in format.codec) {
          codec.urlInfo.removeWhere((url) => url.host.trim().isEmpty);
        }
        format.codec.removeWhere(
          (codec) => codec.baseUrl.trim().isEmpty || codec.urlInfo.isEmpty,
        );
      }
      protocol.format.removeWhere((format) => format.codec.isEmpty);
    }
    stream.removeWhere((protocol) => protocol.format.isEmpty);
  }
}
