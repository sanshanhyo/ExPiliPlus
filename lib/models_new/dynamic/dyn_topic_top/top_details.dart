import 'package:ex_piliplus/models_new/dynamic/dyn_topic_top/topic_creator.dart';
import 'package:ex_piliplus/models_new/dynamic/dyn_topic_top/topic_item.dart';

class TopDetails {
  final String? cover;
  TopicItem? topicItem;
  TopicCreator? topicCreator;

  TopDetails({
    this.cover,
    this.topicItem,
    this.topicCreator,
  });

  factory TopDetails.fromJson(Map<String, dynamic> json) => TopDetails(
    cover: _cover(json),
    topicItem: json['topic_item'] == null
        ? null
        : TopicItem.fromJson(json['topic_item'] as Map<String, dynamic>),
    topicCreator: json['topic_creator'] == null
        ? null
        : TopicCreator.fromJson(json['topic_creator'] as Map<String, dynamic>),
  );

  static String? _cover(Map<String, dynamic> data) {
    final item = data['topic_item'];
    for (final image in [
      data['cover'],
      data['cover_url'],
      data['background_url'],
      if (item is Map) ...[
        item['cover'],
        item['cover_url'],
        item['topic_cover'],
        item['background_url'],
      ],
    ]) {
      final url = image is Map ? image['url'] : image;
      if (url is! String || url.trim().isEmpty) continue;
      final uri = Uri.tryParse(url.startsWith('//') ? 'https:$url' : url);
      if (uri != null &&
          (uri.scheme == 'https' || uri.scheme == 'http') &&
          uri.host.isNotEmpty) {
        return uri.replace(scheme: 'https').toString();
      }
    }
    return null;
  }
}
