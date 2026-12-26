import 'package:ex_piliplus/models_new/dynamic/dyn_topic_top/topic_item.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:material_ui/material_ui.dart';

class MobileTopicRow extends StatelessWidget {
  const MobileTopicRow({
    super.key,
    required this.topic,
    required this.onTap,
    this.rank,
    this.keyword = '',
  });
  final TopicItem topic;
  final VoidCallback onTap;
  final int? rank;
  final String keyword;

  static List<TextSpan> highlight(String name, String query, Color color) {
    if (query.trim().isEmpty) return [TextSpan(text: name)];
    final regex = RegExp(RegExp.escape(query.trim()), caseSensitive: false);
    final spans = <TextSpan>[];
    var offset = 0;
    for (final match in regex.allMatches(name)) {
      if (offset < match.start) {
        spans.add(TextSpan(text: name.substring(offset, match.start)));
      }
      spans.add(
        TextSpan(
          text: match[0],
          style: TextStyle(color: color, fontWeight: FontWeight.w700),
        ),
      );
      offset = match.end;
    }
    if (offset < name.length) spans.add(TextSpan(text: name.substring(offset)));
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final c = ColorScheme.of(context);
    final tint = switch (rank) {
      1 => const Color(0xffe65458),
      2 => const Color(0xffe38231),
      3 => const Color(0xffbf9135),
      null => c.primary,
      _ => c.onSurfaceVariant,
    };
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 16, 0),
        child: Row(
          children: [
            SizedBox(
              width: 38,
              child: rank == null
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: Icon(Icons.tag_rounded, color: tint, size: 25),
                    )
                  : Text(
                      rank.toString().padLeft(2, '0'),
                      style: TextStyle(
                        fontSize: 18,
                        color: tint,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: c.outlineVariant.withValues(alpha: .42),
                      width: .5,
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text.rich(
                              TextSpan(
                                children: highlight(
                                  topic.name,
                                  keyword,
                                  c.primary,
                                ),
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: c.onSurface,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              context.l10n.topicStats(
                                NumUtils.numFormat(topic.view),
                                NumUtils.numFormat(topic.discuss),
                              ),
                              style: TextStyle(
                                fontSize: 13,
                                color: c.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (rank != null)
                        Icon(
                          Icons.chevron_right_rounded,
                          color: c.outline,
                          size: 20,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
