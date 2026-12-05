import 'package:ex_piliplus/services/smart_skip/detector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const durationMs = 10 * 60 * 1000;

  List<SmartSkipRange> detect({
    String description = '',
    List<SmartSkipCue> chapters = const [],
    List<SmartSkipCue> subtitles = const [],
    List<SmartSkipCue> danmaku = const [],
    int duration = durationMs,
  }) => SmartSkipDetector.detect(
    durationMs: duration,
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

  group('timeline labels', () {
    test('uses next chapter and caps an explicit end at its boundary', () {
      final ranges = detect(
        chapters: const [
          SmartSkipCue(startMs: 0, text: '开场'),
          SmartSkipCue(startMs: 60000, endMs: 180000, text: '恰饭时间'),
          SmartSkipCue(startMs: 120000, text: '继续测评'),
        ],
      );

      expect(ranges, hasLength(1));
      expectRange(ranges.single, 60000, 120000, automatic: true);
    });

    test('advertising topics and ad blockers remain video content', () {
      expect(
        detect(
          chapters: const [
            SmartSkipCue(startMs: 0, text: '广告拦截原理'),
            SmartSkipCue(startMs: 60000, text: '如何识别广告'),
            SmartSkipCue(startMs: 120000, text: '广告行业分析'),
            SmartSkipCue(startMs: 180000, text: '无广告体验'),
            SmartSkipCue(startMs: 240000, text: '总结'),
          ],
        ),
        isEmpty,
      );
    });

    test(
      'end labels terminate the ad in chapters and description timelines',
      () {
        for (final label in [
          '广告结束，继续测试',
          '恰饭结束',
          '工商环节结束',
          '贊助環節結束',
          '商务合作结束',
          '推廣結束',
          '回归正片（广告结束）',
          '广告完毕',
          'end of advertisement',
          'sponsor segment ends',
        ]) {
          final chapterRanges = detect(
            chapters: [
              const SmartSkipCue(startMs: 0, text: '开场'),
              const SmartSkipCue(startMs: 60000, text: '广告开始'),
              SmartSkipCue(startMs: 90000, text: label),
              const SmartSkipCue(startMs: 120000, text: '结论'),
            ],
          );
          final descriptionRanges = detect(
            description: '00:00 开场\n01:00 广告开始\n01:30 $label\n02:00 结论',
          );

          expect(chapterRanges, hasLength(1), reason: label);
          expect(descriptionRanges, hasLength(1), reason: label);
          expectRange(chapterRanges.single, 60000, 90000, automatic: true);
          expectRange(descriptionRanges.single, 60000, 90000, automatic: true);
        }
      },
    );

    test('negative and discussion labels have identical timeline handling', () {
      for (final label in [
        '不是广告，开始测试',
        '不含廣告',
        '拒绝恰饭',
        '没有商务合作',
        '非商业合作',
        '广告为什么让人反感',
        '讨论广告投放',
        '如何获取赞助',
        '赞助的商业模式',
        '商务合作流程',
        '工商管理课程',
        '工商银行介绍',
        'sponsor analysis',
        'not an advertisement',
      ]) {
        expect(
          detect(
            chapters: [
              SmartSkipCue(startMs: 60000, text: label),
              const SmartSkipCue(startMs: 120000, text: '下一章'),
            ],
          ),
          isEmpty,
          reason: label,
        );
        expect(
          detect(description: '01:00 $label\n02:00 下一章'),
          isEmpty,
          reason: label,
        );
      }
    });

    test('terminal chapter requires manual confirmation', () {
      final ranges = detect(
        chapters: const [
          SmartSkipCue(startMs: 0, text: '正文'),
          SmartSkipCue(startMs: 540000, text: '赞助环节'),
        ],
      );

      expectRange(ranges.single, 540000, durationMs, automatic: false);
    });

    test('reads description chapters and explicit time ranges', () {
      final ranges = detect(
        description:
            '00:00 开场\n01:00 商务合作\n02:00 正片\n'
            '广告 04：00—04：45\n06:00 结语',
      );

      expect(ranges, hasLength(2));
      expectRange(ranges[0], 60000, 120000, automatic: true);
      expectRange(ranges[1], 240000, 285000, automatic: true);
    });

    test('reads multiple chapter timestamps on one line', () {
      final ranges = detect(description: '00:00 开场 01:00 广告 02:00 正片');

      expectRange(ranges.single, 60000, 120000, automatic: true);
    });

    test('ignores invalid bounds and broad whole-video candidates', () {
      expect(
        detect(
          duration: 60000,
          chapters: const [
            SmartSkipCue(startMs: -10000, text: '广告'),
            SmartSkipCue(startMs: 0, text: '赞助'),
            SmartSkipCue(startMs: 60000, text: '广告'),
          ],
        ),
        isEmpty,
      );
      expect(detect(duration: 0), isEmpty);
    });
  });

  group('spoken advertising transitions', () {
    test('pairs sponsor introduction and explicit return to content', () {
      final ranges = detect(
        subtitles: const [
          SmartSkipCue(startMs: 60000, text: '本期视频由某品牌赞助播出'),
          SmartSkipCue(startMs: 90000, text: '它还有很多功能'),
          SmartSkipCue(startMs: 120000, text: '广告结束，我们回到正片'),
        ],
      );

      expectRange(ranges.single, 60000, 120000, automatic: true);
    });

    test('combines split captions and supports multiple advertisements', () {
      final ranges = detect(
        subtitles: const [
          SmartSkipCue(startMs: 60000, text: '本期视频'),
          SmartSkipCue(startMs: 62000, text: '由某品牌'),
          SmartSkipCue(startMs: 64000, text: '赞助播出'),
          SmartSkipCue(startMs: 90000, text: '回到正片'),
          SmartSkipCue(startMs: 240000, text: '下面插播一条广告'),
          SmartSkipCue(startMs: 280000, text: '广告环节结束'),
        ],
      );

      expect(ranges, hasLength(2));
      expectRange(ranges[0], 60000, 90000, automatic: true);
      expectRange(ranges[1], 240000, 280000, automatic: true);
    });

    test('ordinary transitions and missing endings produce no intervals', () {
      expect(
        detect(
          subtitles: const [
            SmartSkipCue(startMs: 0, text: '说到这里就不得不提这款产品'),
            SmartSkipCue(startMs: 30000, text: '好了我们继续'),
            SmartSkipCue(startMs: 60000, text: '下面插播一条广告'),
          ],
        ),
        isEmpty,
      );
    });

    test('a generic spoken return leaves the interval manual', () {
      final ranges = detect(
        subtitles: const [
          SmartSkipCue(startMs: 60000, text: '下面进入恰饭环节'),
          SmartSkipCue(startMs: 120000, text: '好了，我们继续'),
        ],
      );

      expectRange(ranges.single, 60000, 120000, automatic: false);
    });

    test('caption lookahead preserves the actual spoken boundaries', () {
      final ranges = detect(
        subtitles: const [
          SmartSkipCue(startMs: 56000, text: '接着看看刚才的测试结果'),
          SmartSkipCue(startMs: 60000, text: '下面插播一条广告'),
          SmartSkipCue(startMs: 116000, text: '这个优惠持续到月底'),
          SmartSkipCue(startMs: 120000, text: '广告结束，回到正片'),
        ],
      );

      expectRange(ranges.single, 60000, 120000, automatic: true);
    });

    test('does not pair a stale introduction with later video content', () {
      expect(
        detect(
          subtitles: const [
            SmartSkipCue(startMs: 60000, text: '下面插播一条广告'),
            SmartSkipCue(startMs: 400000, text: '回到正片'),
          ],
        ),
        isEmpty,
      );
    });
  });

  group('danmaku guidance', () {
    test('only evidence-bearing danmaku needs to be retained', () {
      expect(SmartSkipDetector.isDanmakuEvidence('空降 02:00'), isTrue);
      expect(SmartSkipDetector.isDanmakuEvidence('感谢指挥部'), isTrue);
      expect(SmartSkipDetector.isDanmakuEvidence('哈哈哈'), isFalse);
    });

    test('a single pointer remains manual even with an arrival', () {
      final ranges = detect(
        danmaku: const [
          SmartSkipCue(startMs: 60000, text: '空降 02:00'),
          SmartSkipCue(startMs: 120000, text: '感谢指挥部'),
        ],
      );

      expectRange(ranges.single, 60000, 120000, automatic: false);
    });

    test(
      'requires repeated guidance and nearby arrival for automatic skip',
      () {
        final ranges = detect(
          danmaku: const [
            SmartSkipCue(startMs: 60000, text: '空降 02:00'),
            SmartSkipCue(startMs: 62000, text: '指挥部 02:01'),
            SmartSkipCue(startMs: 120000, text: '感谢指挥部'),
          ],
        );

        expectRange(ranges.single, 60000, 121000, automatic: true);
      },
    );

    test('ignores backwards, excessively long, and unrelated timestamps', () {
      expect(
        detect(
          danmaku: const [
            SmartSkipCue(startMs: 60000, text: '空降 00:30'),
            SmartSkipCue(startMs: 60000, text: '空降 09:00'),
            SmartSkipCue(startMs: 60000, text: '02:00 太好笑了'),
            SmartSkipCue(startMs: 60000, text: '空降'),
          ],
        ),
        isEmpty,
      );
    });

    test('guidance without arrival evidence remains manual', () {
      final ranges = detect(
        danmaku: const [
          SmartSkipCue(startMs: 60000, text: '空降 02:00'),
          SmartSkipCue(startMs: 62000, text: '指挥部 02:00'),
          SmartSkipCue(startMs: 150000, text: '感谢指挥部'),
        ],
      );

      expectRange(ranges.single, 60000, 120000, automatic: false);
    });

    test('duplicated danmaku cannot supply repeated independent guidance', () {
      final ranges = detect(
        danmaku: const [
          SmartSkipCue(startMs: 60000, text: '空降 02:00'),
          SmartSkipCue(startMs: 60000, text: '空降 02:00'),
          SmartSkipCue(startMs: 120000, text: '感谢指挥部'),
        ],
      );

      expectRange(ranges.single, 60000, 120000, automatic: false);
    });
  });

  group('evidence fusion', () {
    test('conflicting boundaries retain chapter bounds and require a tap', () {
      final ranges = detect(
        chapters: const [
          SmartSkipCue(startMs: 60000, text: '广告'),
          SmartSkipCue(startMs: 120000, text: '正文'),
        ],
        subtitles: const [
          SmartSkipCue(startMs: 80000, text: '本期视频由某品牌赞助'),
          SmartSkipCue(startMs: 120000, text: '回到正片'),
        ],
      );

      expect(ranges, hasLength(1));
      expectRange(ranges.single, 60000, 120000, automatic: false);
    });

    test('consistent independent sources corroborate a manual interval', () {
      final ranges = detect(
        subtitles: const [
          SmartSkipCue(startMs: 60000, text: '下面插播一条广告'),
          SmartSkipCue(startMs: 120000, text: '好了，我们继续'),
        ],
        danmaku: const [
          SmartSkipCue(startMs: 62000, text: '空降 02:00'),
        ],
      );

      expectRange(ranges.single, 60000, 120000, automatic: true);
    });

    test('long intervals receive manual confirmation', () {
      final ranges = detect(description: '广告 01:00-04:30');

      expectRange(ranges.single, 60000, 270000, automatic: false);
    });

    test('does not reorder or modify caller-owned input', () {
      final chapters = [
        const SmartSkipCue(startMs: 120000, text: '正文'),
        const SmartSkipCue(startMs: 60000, text: '广告'),
      ];
      final ranges = detect(chapters: chapters);

      expectRange(ranges.single, 60000, 120000, automatic: true);
      expect(chapters.first.startMs, 120000);
    });
  });
}
