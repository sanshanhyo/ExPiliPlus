import 'package:ex_piliplus/services/smart_skip/detector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const durationMs = 600000;

  List<SmartSkipRange> detect({
    String title = '',
    String description = '',
    List<SmartSkipCue> chapters = const [],
    List<SmartSkipCue> subtitles = const [],
    List<SmartSkipCue> danmaku = const [],
    int duration = durationMs,
  }) => SmartSkipDetector.detect(
    durationMs: duration,
    title: title,
    description: description,
    chapters: chapters,
    subtitles: subtitles,
    danmaku: danmaku,
  );

  void expectRange(
    SmartSkipRange range,
    int startMs,
    int endMs, {
    required bool automatic,
  }) {
    expect(range.startMs, startMs);
    expect(range.endMs, endMs);
    expect(range.autoEligible, automatic);
  }

  List<SmartSkipCue> sponsorBreak(int startMs) => [
    SmartSkipCue(
      startMs: startMs,
      endMs: startMs + 3000,
      text: '本视频由测试赞助商赞助播出',
    ),
    SmartSkipCue(
      startMs: startMs + 3000,
      endMs: startMs + 8000,
      text: '这款产品采用一种不同的设计',
    ),
    SmartSkipCue(
      startMs: startMs + 8000,
      endMs: startMs + 23000,
      text: '下面解释内部工作原理和各个部件的连接方式',
    ),
    SmartSkipCue(
      startMs: startMs + 23000,
      endMs: startMs + 28000,
      text: '整个过程包括三个步骤',
    ),
    SmartSkipCue(
      startMs: startMs + 28000,
      endMs: startMs + 33000,
      text: '现在可以免费试用全部功能',
    ),
    SmartSkipCue(
      startMs: startMs + 33000,
      endMs: startMs + 38000,
      text: '点击评论区链接领取优惠券',
    ),
    SmartSkipCue(
      startMs: startMs + 40000,
      endMs: startMs + 44000,
      text: '现在回到视频',
    ),
  ];

  group('upstream timeline semantics', () {
    test('uses the chapter end supplied by Bilibili', () {
      final ranges = detect(
        chapters: const [
          SmartSkipCue(startMs: 0, endMs: 60000, text: '开场'),
          SmartSkipCue(startMs: 60000, endMs: 180000, text: '恰饭时间'),
          SmartSkipCue(startMs: 180000, endMs: 240000, text: '继续测评'),
        ],
      );
      expectRange(ranges.single, 60000, 180000, automatic: true);
    });

    test('chapter topics remain manual candidates', () {
      for (final label in ['广告拦截原理', '如何识别广告', '广告行业分析']) {
        final ranges = detect(
          chapters: [SmartSkipCue(startMs: 60000, endMs: 120000, text: label)],
        );
        expectRange(ranges.single, 60000, 120000, automatic: false);
      }
    });

    test('end labels never become automatic ad starts', () {
      // Upstream retains ambiguous labels for manual review. The earlier local
      // approximation suppressed them entirely; both prohibit an automatic seek.
      for (final label in ['广告结束，继续测试', '恰饭结束', '回归正片（广告结束）']) {
        final ranges = detect(
          chapters: [
            const SmartSkipCue(startMs: 60000, endMs: 90000, text: '广告'),
            SmartSkipCue(startMs: 90000, endMs: 120000, text: label),
          ],
        );
        expectRange(ranges.first, 60000, 90000, automatic: true);
        expect(ranges.skip(1).every((range) => !range.autoEligible), isTrue);
      }
    });

    test('negative and non-advertising labels produce no interval', () {
      for (final label in [
        '不是广告',
        '不含广告',
        '没有任何赞助',
        '无广告体验',
        'Download',
        'shadow',
        'adapter',
      ]) {
        expect(
          detect(
            chapters: [
              SmartSkipCue(startMs: 60000, endMs: 120000, text: label),
            ],
          ),
          isEmpty,
          reason: label,
        );
        expect(detect(description: '01:00 $label\n02:00 下一章'), isEmpty);
      }
    });

    test('a terminal description entry requires manual confirmation', () {
      final ranges = detect(description: '00:00 正文\n09:00 赞助环节');
      expectRange(ranges.single, 540000, durationMs, automatic: false);
    });

    test('reads multiple description timeline entries', () {
      final ranges = detect(
        description: '00:00 开场\n01:00 广告\n02:00 正片\n04:00 恰饭\n04:45 结语',
      );
      expect(ranges, hasLength(2));
      expectRange(ranges[0], 60000, 120000, automatic: true);
      expectRange(ranges[1], 240000, 285000, automatic: true);
    });

    test('a lone remark or inline timestamp is not a description timeline', () {
      expect(detect(description: '广告 01:00-04:30'), isEmpty);
      expect(detect(description: '00:00 开场 01:00 广告 02:00 正片'), isEmpty);
    });

    test('rejects invalid and missing chapter endpoints', () {
      expect(
        detect(
          chapters: const [
            SmartSkipCue(startMs: -10000, endMs: 10000, text: '广告'),
            SmartSkipCue(startMs: 60000, text: '广告'),
            SmartSkipCue(startMs: 120000, endMs: 120000, text: '广告'),
            SmartSkipCue(startMs: 590000, endMs: 610000, text: '广告'),
          ],
        ),
        isEmpty,
      );
      expect(detect(duration: 0), isEmpty);
    });

    test('implausible chapter lengths remain manual', () {
      for (final bounds in [(60000, 65000), (60000, 390000), (0, durationMs)]) {
        final ranges = detect(
          chapters: [
            SmartSkipCue(startMs: bounds.$1, endMs: bounds.$2, text: '广告'),
          ],
        );
        expectRange(ranges.single, bounds.$1, bounds.$2, automatic: false);
      }
    });
  });

  group('upstream subtitle semantics', () {
    test('a complete sponsor break uses the last ad caption as its end', () {
      final ranges = detect(subtitles: sponsorBreak(60000));
      expectRange(ranges.single, 60000, 98000, automatic: true);
    });

    test('supports separate sponsor breaks', () {
      final ranges = detect(
        subtitles: [...sponsorBreak(60000), ...sponsorBreak(240000)],
      );
      expect(ranges, hasLength(2));
      expectRange(ranges[0], 60000, 98000, automatic: true);
      expectRange(ranges[1], 240000, 278000, automatic: true);
    });

    test('lookahead preserves the actual spoken start', () {
      final input = sponsorBreak(60000);
      final ranges = detect(
        subtitles: [
          const SmartSkipCue(startMs: 56000, endMs: 59000, text: '接着看看刚才的测试结果'),
          const SmartSkipCue(startMs: 60000, endMs: 61000, text: '本视频由某商家'),
          const SmartSkipCue(startMs: 61000, endMs: 63000, text: '赞助播出'),
          ...input.skip(1),
        ],
      );
      expectRange(ranges.single, 60000, 98000, automatic: true);
    });

    test('weak continuity cannot trigger an automatic skip', () {
      final ranges = detect(
        subtitles: const [
          SmartSkipCue(startMs: 60000, endMs: 63000, text: '本期视频由某品牌赞助播出'),
          SmartSkipCue(startMs: 90000, endMs: 93000, text: '它还有很多功能'),
          SmartSkipCue(startMs: 120000, endMs: 123000, text: '广告结束，我们回到正片'),
        ],
      );
      expectRange(ranges.single, 60000, 93000, automatic: false);
    });

    test(
      'ordinary transitions and missing caption ends produce no intervals',
      () {
        expect(
          detect(
            subtitles: const [
              SmartSkipCue(startMs: 0, endMs: 3000, text: '说到这里就不得不提这款产品'),
              SmartSkipCue(startMs: 30000, endMs: 33000, text: '好了我们继续'),
              SmartSkipCue(startMs: 60000, text: '下面插播一条广告'),
            ],
          ),
          isEmpty,
        );
      },
    );

    test('a stale introduction cannot pair with later video content', () {
      expect(
        detect(
          subtitles: const [
            SmartSkipCue(startMs: 60000, endMs: 63000, text: '下面插播一条广告'),
            SmartSkipCue(startMs: 400000, endMs: 403000, text: '回到正片'),
          ],
        ),
        isEmpty,
      );
    });

    test('teaching links remain ordinary content', () {
      expect(
        detect(
          title: 'Flutter教程',
          subtitles: const [
            SmartSkipCue(startMs: 40000, endMs: 45000, text: '免费搜索教程，推荐给大家'),
            SmartSkipCue(startMs: 45000, endMs: 50000, text: '点击链接查看免费教程'),
            SmartSkipCue(startMs: 50000, endMs: 55000, text: '现在回到视频'),
          ],
        ),
        isEmpty,
      );
    });
  });

  group('upstream danmaku semantics', () {
    test('retains complete comments for all upstream evidence families', () {
      for (final text in ['空降 02:00', '感谢跳伞指路', '感谢甲方', '恭喜接广', '哈哈哈']) {
        expect(SmartSkipDetector.isDanmakuEvidence(text), isTrue);
      }
    });

    test('a lone weak pointer remains manual', () {
      final ranges = detect(
        danmaku: const [
          SmartSkipCue(startMs: 60000, text: '空降 02:00'),
          SmartSkipCue(startMs: 120000, text: '感谢指挥部'),
        ],
      );
      expectRange(ranges.single, 60000, 120000, automatic: false);
    });

    test('repeated guidance follows upstream destination selection', () {
      final ranges = detect(
        danmaku: const [
          SmartSkipCue(startMs: 60000, text: '空降 02:00'),
          SmartSkipCue(startMs: 62000, text: '指挥部 02:01'),
        ],
      );
      expectRange(ranges.single, 60000, 120000, automatic: true);
    });

    test(
      'backwards, excessively long, and narrative timestamps are ignored',
      () {
        expect(
          detect(
            danmaku: const [
              SmartSkipCue(startMs: 60000, text: '空降 00:30'),
              SmartSkipCue(startMs: 60000, text: '空降 09:00'),
              SmartSkipCue(startMs: 60000, text: '02:00 太好笑了'),
              SmartSkipCue(startMs: 60000, text: '空降'),
              SmartSkipCue(startMs: 60000, text: '不要空降 02:00'),
            ],
          ),
          isEmpty,
        );
      },
    );

    test('arrival evidence preserves millisecond boundaries', () {
      final ranges = detect(
        danmaku: const [
          SmartSkipCue(startMs: 137001, text: '跳伞02：36'),
          SmartSkipCue(startMs: 157000, text: '感谢跳伞指路'),
        ],
      );
      expectRange(ranges.single, 137001, 156000, automatic: true);
    });
  });

  group('upstream evidence fusion', () {
    test('explicit author labels outrank conflicting inferences', () {
      final ranges = detect(
        chapters: const [
          SmartSkipCue(startMs: 60000, endMs: 120000, text: '广告'),
        ],
        subtitles: sponsorBreak(80000),
      );
      expectRange(ranges.single, 60000, 120000, automatic: true);
    });

    test(
      'a trusted destination beyond an explicit return requires confirmation',
      () {
        final ranges = detect(
          subtitles: sponsorBreak(60000),
          danmaku: const [
            SmartSkipCue(startMs: 62000, text: '跳过广告2:30'),
            SmartSkipCue(startMs: 151000, text: '感谢指挥部'),
          ],
        );
        expectRange(ranges.single, 60000, 98000, automatic: false);
      },
    );

    test('does not reorder or modify caller-owned input', () {
      final chapters = [
        const SmartSkipCue(startMs: 120000, endMs: 180000, text: '正文'),
        const SmartSkipCue(startMs: 60000, endMs: 120000, text: '广告'),
      ];
      final ranges = detect(chapters: chapters);
      expectRange(ranges.single, 60000, 120000, automatic: true);
      expect(chapters.first.startMs, 120000);
    });
  });
}
