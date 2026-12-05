import 'package:ex_piliplus/services/smart_skip/ad_signals.dart';
import 'package:ex_piliplus/services/smart_skip/pitch_model.dart';
import 'package:ex_piliplus/services/smart_skip/segment_detector.dart';

/// A timestamped chapter, subtitle, or danmaku item, in milliseconds.
class SmartSkipCue {
  const SmartSkipCue({
    required this.startMs,
    required this.text,
    this.endMs,
  });

  final int startMs;
  final String text;
  final int? endMs;
}

class SmartSkipRange {
  const SmartSkipRange({
    required this.startMs,
    required this.endMs,
    required this.autoEligible,
  });

  final int startMs;
  final int endMs;
  final bool autoEligible;
}

/// BiliSmartSkip v2.2.0's complete multi-signal detection pipeline.
///
/// Ported from wzy403/BiliSmartSkip at fc3411c7d990dc9da26ccd552b60a6b1023f1ae5.
/// The application adapter uses milliseconds. [detectRaw] retains the upstream
/// seconds and evidence fields so the port can be compared against upstream.
abstract final class SmartSkipDetector {
  static List<SmartSkipRange> detect({
    required int durationMs,
    String title = '',
    String description = '',
    List<SmartSkipCue> chapters = const [],
    List<SmartSkipCue> subtitles = const [],
    List<SmartSkipCue> danmaku = const [],
  }) {
    final results = detectRaw({
      'duration': durationMs / 1000,
      'title': title,
      'desc': description,
      'chapters': [
        for (final cue in chapters)
          {
            'from': cue.startMs / 1000,
            if (cue.endMs != null) 'to': cue.endMs! / 1000,
            'content': cue.text,
          },
      ],
      'subtitles': [
        for (final cue in subtitles)
          {
            'from': cue.startMs / 1000,
            if (cue.endMs != null) 'to': cue.endMs! / 1000,
            'content': cue.text,
          },
      ],
      'danmaku': [
        for (final cue in danmaku)
          {'time': cue.startMs / 1000, 'textContent': cue.text},
      ],
    });
    return [
      for (final result in results)
        SmartSkipRange(
          startMs: ((result['start'] as num) * 1000).round(),
          endMs: ((result['end'] as num) * 1000).round(),
          autoEligible: result['requiresConfirmation'] == false,
        ),
    ];
  }

  /// Preserve every comment: the complete algorithm also consumes reactions,
  /// landing confirmations, sponsor wording, and counter-evidence.
  static bool isDanmakuEvidence(String text) => true;

  static List<Map<String, dynamic>> detectRaw(Map<String, dynamic> inputs) {
    final value = inputs['duration'];
    final duration = value is num && value.isFinite && value > 0
        ? value
        : double.infinity;
    final proposals = [
      ..._proposalsFrom(
        () => detectLabelledSegments(
          inputs['chapters'],
          inputs['desc'],
          duration,
        ),
      ),
      ..._proposalsFrom(
        () => BiliSegmentDetector.detectSegments(
          inputs,
          getSubtitleEvidence: getSubtitleEvidence,
          extractTimeFromText: extractTimeFromText,
          getTimestampSkipCues: getTimestampSkipCues,
          getAdLabelEvidence: getAdLabelEvidence,
        ).where((item) => item['reason'] != 'explicit-ad-chapter').toList(),
      ),
      ..._proposalsFrom(
        () => BiliAdSignals.detect(inputs, model: biliPitchModel),
      ),
    ];
    return [
      for (final segment in reconcileSegments(proposals))
        {
          ...segment,
          'requiresConfirmation': segment['requiresConfirmation'] != false,
          'confidence': segment['requiresConfirmation'] == false
              ? 'high'
              : 'low',
        },
    ];
  }

  static List<Map<String, dynamic>> _proposalsFrom(
    List<Map<String, dynamic>> Function() detect,
  ) {
    try {
      return detect();
    } catch (_) {
      // Upstream isolates each evidence family so others remain available.
      return [];
    }
  }

  static int proposalRank(Map<String, dynamic> segment) {
    final trusted = segment['requiresConfirmation'] == false;
    return switch (segment['source']) {
      'chapters' || 'description' => trusted ? 0 : 6,
      'segment-detector' => trusted ? 1 : 4,
      'danmaku-time' => trusted ? 2 : 3,
      _ => 5,
    };
  }

  static List<Map<String, dynamic>> reconcileSegments(
    List<Map<String, dynamic>> proposals,
  ) {
    final usable = proposals.where((segment) {
      final start = segment['start'];
      final end = segment['end'];
      return segment['skipDecision'] != 'keep' &&
          start is num &&
          start.isFinite &&
          end is num &&
          end.isFinite &&
          start >= 0 &&
          end > start;
    }).toList();
    _stableSort(usable, (a, b) {
      final rank = proposalRank(a).compareTo(proposalRank(b));
      if (rank != 0) return rank;
      final support = ((b['support'] as num?) ?? 0).compareTo(
        (a['support'] as num?) ?? 0,
      );
      if (support != 0) return support;
      return (a['start'] as num).compareTo(b['start'] as num);
    });
    final selected = <Map<String, dynamic>>[];
    for (final proposal in usable) {
      final rivals = selected.where((segment) {
        final start = (segment['start'] as num) > (proposal['start'] as num)
            ? segment['start'] as num
            : proposal['start'] as num;
        final end = (segment['end'] as num) < (proposal['end'] as num)
            ? segment['end'] as num
            : proposal['end'] as num;
        return start < end;
      }).toList();
      if (rivals.isEmpty) {
        selected.add({...proposal});
        continue;
      }
      for (final rival in rivals) {
        if (proposalRank(rival) == 0 || rival['source'] == proposal['source']) {
          continue;
        }
        if ((proposal['boundaryEvidence'] as Map?)?['end']?['kind'] ==
                'explicit-return' &&
            (rival['end'] as num) - (proposal['end'] as num) > 5) {
          if (rivals.length == 1) {
            selected[selected.indexOf(rival)] = {
              ...proposal,
              ..._conflict(rival),
            };
          } else {
            rival.addAll(_conflict(proposal));
          }
        } else if (rival['requiresConfirmation'] == false &&
            proposal['requiresConfirmation'] == false &&
            ((rival['end'] as num) - (proposal['end'] as num)).abs() > 5) {
          rival.addAll(_conflict(proposal));
        }
      }
    }
    _stableSort(
      selected,
      (a, b) => (a['start'] as num).compareTo(b['start'] as num),
    );
    return selected;
  }

  static void _stableSort(
    List<Map<String, dynamic>> values,
    int Function(Map<String, dynamic>, Map<String, dynamic>) compare,
  ) {
    final indexed = values.indexed.toList()
      ..sort((a, b) {
        final result = compare(a.$2, b.$2);
        return result == 0 ? a.$1.compareTo(b.$1) : result;
      });
    values.setAll(0, indexed.map((item) => item.$2));
  }

  static Map<String, dynamic> _conflict(Map<String, dynamic> other) => {
    'requiresConfirmation': true,
    'autoEligible': false,
    'confidence': 'low',
    'reason': 'cross-source-boundary-conflict',
    'conflictingSegment': {
      'start': other['start'],
      'end': other['end'],
      'source': other['source'],
    },
  };

  static String _string(dynamic value) =>
      value == null || value == false || value == 0 ? '' : value.toString();

  static Map<String, dynamic>? getAdLabelEvidence(dynamic value) {
    final label = _string(value).trim().toLowerCase();
    if (RegExp(
      r'(?:无|没有|不含|不是|非|拒绝)\s*(?:任何)?(?:广告|赞助|推广|商单)|\b(?:no|without)\s+(?:ads?|sponsors?(?:hip)?)|\bad[\s-]?free\b',
      caseSensitive: false,
    ).hasMatch(label)) {
      return null;
    }
    final matched = <String>[
      for (final word in ['广告', '赞助', '商单', '恰饭', '推广'])
        if (label.contains(word)) word,
      for (final match in RegExp(
        r'\b(?:ads?|sponsor(?:ed|ship)?)\b',
      ).allMatches(label))
        match[0]!,
    ];
    if (matched.isEmpty) return null;
    final explicit =
        RegExp(
          r'^(?:广告|赞助|商单|恰饭|推广|ads?|sponsored|sponsor(?:ship)?)$',
        ).hasMatch(label) ||
        RegExp(
          r'^(?:广告(?:时间|环节|片段)|赞助(?:商介绍|环节)|商单环节|恰饭(?:时间|环节)|推广(?:时间|环节)|sponsored (?:segment|message))(?:$|\s*[:：|—–-]|\s*[（(])',
        ).hasMatch(label) ||
        RegExp(
          r'[（(]\s*(?:广告|赞助|商单|恰饭|推广|ad|sponsored)\s*[）)]$',
        ).hasMatch(label);
    return {
      'matchedKeywords': matched.toSet().toList(),
      'requiresConfirmation': !explicit,
      'reason': explicit ? 'explicit-ad-label' : 'ambiguous-ad-label',
    };
  }

  static List<Map<String, dynamic>> descriptionEntries(dynamic description) {
    final entries = <Map<String, dynamic>>[];
    final regex = RegExp(
      r'(?:^|\n)\s*(?:(\d{1,2}):)?(\d{1,2}):(\d{2})\s+(.+)',
    );
    for (final match in regex.allMatches(_string(description))) {
      final hours = int.parse(match[1] ?? '0');
      final minutes = int.parse(match[2]!);
      final seconds = int.parse(match[3]!);
      if (seconds >= 60 || (match[1] != null && minutes >= 60)) continue;
      entries.add({
        'time': hours * 3600 + minutes * 60 + seconds,
        'label': match[4]!.trim(),
      });
    }
    return entries;
  }

  static List<Map<String, dynamic>> detectLabelledSegments(
    dynamic chapters,
    dynamic description,
    num duration,
  ) {
    final segments = <Map<String, dynamic>>[];
    void add(
      dynamic start,
      dynamic end,
      dynamic label,
      String source, [
      bool endAssumed = false,
    ]) {
      final evidence = getAdLabelEvidence(label);
      if (evidence == null ||
          start is! num ||
          !start.isFinite ||
          end is! num ||
          !end.isFinite ||
          start < 0 ||
          end <= start ||
          end > duration) {
        return;
      }
      final length = end - start;
      final plausible =
          length >= 10 && length <= 300 && length <= duration * 0.6;
      segments.add({
        'start': start,
        'end': end,
        'source': source,
        'matchedKeywords': evidence['matchedKeywords'],
        'requiresConfirmation':
            evidence['requiresConfirmation'] == true ||
            !plausible ||
            endAssumed,
        'reason': endAssumed
            ? 'label-without-end'
            : plausible
            ? evidence['reason']
            : 'label-duration-needs-review',
      });
    }

    if (chapters is List) {
      for (final chapter in chapters) {
        if (chapter is Map) {
          add(chapter['from'], chapter['to'], chapter['content'], 'chapters');
        }
      }
    }
    final entries = descriptionEntries(description);
    if (entries.length >= 2) {
      for (var index = 0; index < entries.length; index++) {
        final last = index + 1 == entries.length;
        add(
          entries[index]['time'],
          last ? duration : entries[index + 1]['time'],
          entries[index]['label'],
          'description',
          last,
        );
      }
    }
    return segments;
  }

  static final _subtitlePatterns = <String, RegExp>{
    'sponsor': RegExp(
      r'(?:本期(?:视频|节目)?|本视频|本节目|这个视频|这期视频).{0,8}由.{1,24}(?:赞助|冠名)|感谢.{1,24}(?:赞助|冠名)|(?:本期|今天).{0,8}赞助商|sponsoredby',
      caseSensitive: false,
    ),
    'cta': RegExp(
      r'(?:评论区|蓝链|链接).{0,14}(?:领券|福利|优惠|下单|购买)|领券.{0,12}(?:评论区|蓝链|链接)|(?:一键|立即|现在|赶紧|快来|直接).{0,6}(?:下单|抢购|领券)',
    ),
    'route': RegExp(
      r'(?:点击|点开|扫描|(?:可以|快来|请)点).{0,12}(?:蓝链|链接|二维码)|(?:评论区|蓝链|链接).{0,14}(?:领取|下载)',
    ),
    'offer': RegExp(
      r'优惠券|优惠码|折扣码|领券|(?:新人|新用户|专属|限时).{0,8}(?:优惠|折扣|福利)|(?:免费|限时).{0,6}(?:试用|体验)|(?:购买|下单).{0,8}(?:赠送|立减|优惠)',
    ),
    'pitch': RegExp(r'优惠|折扣|福利|旗舰店|包邮|到手价'),
  };
  static final _subtitleNegative = RegExp(
    r'(?:无|没有|不含|不是|并非|拒绝).{0,4}(?:广告|赞助|推广|商单)|(?:不是|并非|没有).{0,24}(?:赞助|冠名)|(?:不要|别|切勿|请勿|禁止|无需|不必|不能|不建议).{0,12}(?:点击|下载|购买|下单|领取|领券|赞助)',
  );

  static Map<String, dynamic> getSubtitleEvidence(String content) {
    final categories = <String>{};
    final matched = <String>{};
    final clauses = content
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), '')
        .split(
          RegExp(r'[。！？!?；;，,]'),
        );
    for (final clause in clauses) {
      if (_subtitleNegative.hasMatch(clause)) continue;
      for (final entry in _subtitlePatterns.entries) {
        final match = entry.value.firstMatch(clause);
        if (match != null) {
          categories.add(entry.key);
          matched.add(match[0]!);
        }
      }
      if (_subtitlePatterns['route']!.hasMatch(clause)) {
        final commercial = RegExp(r'商品|购买|下单|会场|领券|优惠券').firstMatch(clause);
        if (commercial != null) {
          categories.add('cta');
          matched.add(commercial[0]!);
        }
      }
    }
    return {'categories': categories.toList(), 'matched': matched.toList()};
  }

  static Map<String, dynamic>? extractTimeFromText(String text) {
    final clock = BiliAdSignals.parseClock(text);
    return clock == null
        ? null
        : {
            'time': clock['seconds'],
            'confidence': 1,
            'reference': clock['reference'],
          };
  }

  static List<String> getTimestampSkipCues(String text) {
    final cue =
        (BiliAdSignals.readComment({
              'time': 0,
              'textContent': text,
            })?['pointer']
            as Map?)?['cue'];
    return cue == null ? [] : [cue as String];
  }
}
