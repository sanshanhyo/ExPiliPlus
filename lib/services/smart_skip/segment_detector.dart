// Ported from BiliSmartSkip v2.2.0 by wzy403.
// https://github.com/wzy403/BiliSmartSkip/blob/fc3411c7d990dc9da26ccd552b60a6b1023f1ae5/scr/segment-detector.js
// See third_party/bili_smart_skip/NOTICE.md and LICENSE for upstream attribution.

import 'dart:math' as math;

/// Complete sponsor-break proposals using the upstream local rules.
abstract final class BiliSegmentDetector {
  static const limits = <String, num>{
    'searchSeconds': 300,
    'gapSeconds': 8,
    'wrapSeconds': 1.5,
    'endpointTolerance': 3,
    'minimumBreakSeconds': 10,
    'chapterFraction': 0.6,
  };

  static const _searchSeconds = 300.0;
  static const _gapSeconds = 8.0;
  static const _wrapSeconds = 1.5;
  static const _endpointTolerance = 3.0;
  static const _minimumBreakSeconds = 10.0;
  static const _chapterFraction = 0.6;

  static final _patterns = <String, RegExp>{
    'sponsor': RegExp(
      r'(?:本期(?:视频|节目)?|本视频|本节目|这个视频|这期视频).{0,12}(?:赞助商|由.{1,28}(?:赞助|冠名))|感谢.{0,8}(?:甲方|金主)|感谢.{1,24}(?:赞助|冠名)|(?:本期|这次|今天|我们).{0,8}(?:与|和).{1,24}(?:合作|联合推出)|(?:接下来|现在|稍后).{0,8}(?:通过|是|进入).{0,28}(?:广告|赞助环节)|(?:今天|本期|这期|本次|我们的).{0,8}赞助商|(?:我们|本期|本视频|本节目).{0,30}(?:被|受到).{1,24}赞助|sponsoredby',
    ),
    'supportCredit': RegExp(
      r'(?:感谢|感恩).{1,35}(?:对|对于).{0,12}(?:本期|本视频|本节目|频道|视频|节目).{0,10}(?:支持|帮助)',
    ),
    'sponsorIntro': RegExp(
      r'感谢.{1,24}(?:赞助|冠名)|感谢.{1,20}(?:的)?催更|(?:广告|恰饭)(?:时间|环节|开始)',
    ),
    'cta': RegExp(
      r'(?:评论区|蓝链|链接|二维码|官网).{0,18}(?:领|优惠|购买|下单|试用)|(?:点击|扫描|前往|访问|使用).{0,18}(?:评论区|蓝链|链接|二维码|官网)|(?:立即|现在|赶紧|快来).{0,6}(?:下单|抢购|领券)',
    ),
    'offer': RegExp(
      r'优惠券|优惠码|折扣码|领券|新客|新用户|补贴|(?:免费|限时).{0,8}(?:试用|体验)|首年.{0,8}(?:折|优惠)',
    ),
    'pitch': RegExp(
      r'优惠|折扣|福利|旗舰店|包邮|到手价|划算|性价比|正品保障|质保|验机报告|保价',
    ),
    'price': RegExp(
      r'(?:只要|仅需|到手|售价|价格).{0,8}\d|\d+(?:\.\d+)?(?:多|左右)?(?:元|块|折)|\d{3,6}.{0,8}(?:拿下|买)',
    ),
    'product': RegExp(r'这款|他家|它家|产品|上门回收|二手商品|会员|课程|平台|同款|功能|性能|售后|保障'),
    'relationship': RegExp(
      r'(?:我|我们).{0,16}(?:恰.{0,5}饭|接.{0,3}商单|接.{0,3}广|品牌方)|合作\d+年|合作多年',
    ),
    'return': RegExp(
      r'(?:现在|那么|好了|接下来)?(?:回到|回归)(?:视频|正片|正文|正题|主题|主线|故事)|言归正传|(?:广告|恰饭)(?:结束|完了)|继续(?:刚才的话题|刚才的故事|正片)',
    ),
    'softReturn': RegExp(
      r'^(?:好了?[,，]?|那么|接下来)?让我们从.{1,20}开始|^说回(?:刚才|前面)',
    ),
  };
  static final _supportFeature = RegExp(
    r'销量|创新设计|原创设计|智能化|搭载|升级|配色|体积|功率|很好用|非常好用|课程|产品|配置|定制选项|提供.{0,8}选择',
  );
  static final _signoff = RegExp(
    r'(?:感谢|谢谢).{0,8}(?:观看|收看|收听|看到这里)|(?:今天|本期|这期|以上|这就是).{0,15}(?:视频|节目).{0,10}(?:结束|全部内容)|^(?:那|那么|所以)?如果.{0,12}喜欢.{0,12}(?:视频|节目)',
  );
  static final _negative = RegExp(
    r'(?:无|没有|不含|不是|并非|拒绝).{0,8}(?:广告|赞助|冠名|推广|商单)|(?:不要|别|切勿|请勿|禁止|无需|不必|不能|不建议).{0,16}(?:点击|下载|购买|下单|领取|领券|赞助|回到|回归)',
  );
  static final _reported = RegExp(
    r'(?:他说|她说|有人说|所谓|举个例子|这句话|那句|广告词|广告里|假设).{0,24}(?:赞助|广告|冠名)|[“「『"].{0,30}(?:本视频|本期|赞助)',
  );
  static final _crowdReminder = RegExp(
    r'感谢.{0,6}(?:大家|观众|粉丝|你们|朋友|老师|网友).{0,8}催更',
  );
  static final _quotedContext = RegExp(
    r'(?:广告词|广告文案|赞助声明).{0,12}(?:示例|例子|模板)|(?:示例|举例|比如).{0,12}(?:广告词|赞助声明)',
  );
  static final _negatedWrap = RegExp(
    r'(?:不要|别|切勿|请勿|禁止|无需|不必|不能|不建议|没有|不是)$',
  );

  static List<Map<String, dynamic>> detectSegments(
    Map<String, dynamic> input, {
    Map<String, dynamic> Function(String)? getSubtitleEvidence,
    Map<String, dynamic>? Function(String)? extractTimeFromText,
    List<String> Function(String)? getTimestampSkipCues,
    Map<String, dynamic>? Function(dynamic)? getAdLabelEvidence,
  }) {
    final duration = _finiteNumber(input['duration']);
    if (duration == null || duration <= 0) return [];
    final lines = _prepare(input['subtitles'], duration, getSubtitleEvidence);
    final chapters = _chapterRanges(input['chapters'], duration);
    final times = _destinations(
      input['danmaku'],
      duration,
      extractTimeFromText,
      getTimestampSkipCues,
    );
    final title = _compact(input['title']);
    final productTheme = RegExp(r'开箱|试吃|测评|评测|品鉴|好物推荐|购物分享').hasMatch(title);
    final ownCourse =
        RegExp(r'课程|教程|教学|入门').hasMatch(title) &&
        lines.any(
          (line) =>
              line.from < 45 &&
              RegExp(r'本课程|这门课|这个课程|第一课|教学目标|本套教程').hasMatch(line.content),
        );
    final output = <Map<String, dynamic>>[];

    // Retain each separate author-labelled ad chapter without subtitle input.
    for (final value in _list(input['chapters'])) {
      if (value is! Map) continue;
      final from = _finiteNumber(value['from']);
      final to = _finiteNumber(value['to']);
      if (!_valid(from, to, duration)) continue;
      final content = value['content'];
      final evidence = getAdLabelEvidence != null
          ? getAdLabelEvidence(content)
          : RegExp(
              r'^(?:广告|赞助|商单|恰饭|广告时间|赞助环节|ad|sponsored)$',
              caseSensitive: false,
            ).hasMatch(_text(content).trim())
          ? <String, dynamic>{
              'requiresConfirmation': false,
              'matchedKeywords': [_text(content)],
            }
          : null;
      if (evidence == null || evidence['requiresConfirmation'] != false) {
        continue;
      }
      final start = from!;
      final end = to!;
      final auto =
          end - start >= _minimumBreakSeconds &&
          end - start <= _searchSeconds &&
          end - start <= duration * _chapterFraction;
      final segment = _result(
        start,
        end,
        null,
        [],
        {
          'sources': ['chapters'],
          'start': {'kind': 'explicit-ad-chapter', 'time': start},
          'end': {'kind': 'explicit-ad-chapter', 'time': end},
        },
        auto: auto,
        reasons: auto ? [] : ['chapter-duration-needs-review'],
      );
      segment['contentType'] = 'ad';
      segment['reason'] = 'explicit-ad-chapter';
      segment['matchedKeywords'] = evidence['matchedKeywords'] ?? [];
      if (!output.any((other) => _overlapMap(other, segment) > 0)) {
        output.add(segment);
      }
    }

    final seeds = <_Line>[];
    for (final line in lines.where(_sponsor)) {
      final previous = seeds.isEmpty ? null : seeds.last;
      if (previous != null &&
          line.index == previous.lastIndex + 1 &&
          line.from - previous.anchorEnd <= _wrapSeconds) {
        previous.anchorEnd = math.max(previous.anchorEnd, line.anchorEnd);
        previous.lastIndex = line.index;
        previous.roles = {...previous.roles, ...line.roles}.toList();
      } else {
        seeds.add(line.copy());
      }
    }
    for (var seedIndex = 0; seedIndex < seeds.length; seedIndex++) {
      final seed = seeds[seedIndex];
      final nextSeed = seedIndex + 1 < seeds.length
          ? seeds[seedIndex + 1]
          : null;
      if (output.any(
        (segment) =>
            seed.from >= segment['start'] && seed.from < segment['end'],
      )) {
        continue;
      }
      final chapter = _find(
        chapters,
        (chapter) =>
            chapter.start <= seed.from &&
            chapter.end >= seed.anchorEnd &&
            (nextSeed == null || nextSeed.from >= chapter.end),
      );
      final start = chapter?.start ?? seed.from;
      final limit = [
        duration,
        start + _searchSeconds,
        chapter?.end ?? double.infinity,
        nextSeed?.from ?? double.infinity,
      ].reduce(math.min);
      final after = lines
          .where((line) => line.from >= seed.from && line.from < limit)
          .toList();
      final returned = _find(
        after,
        (line) => line.index > seed.index && line.has('return'),
      );
      final softReturn = _find(
        after,
        (line) =>
            line.index > seed.index &&
            line.has('softReturn') &&
            after.any(
              (before) =>
                  before.to <= line.from && before.hasAny(['cta', 'offer']),
            ),
      );
      final supportOnly =
          seed.has('supportCredit') &&
          !seed.hasAny(['sponsor', 'sponsorIntro']);
      final promotionLines = after
          .where(
            (line) =>
                line.index > seed.lastIndex &&
                _supportFeature.hasMatch(_compact(line.content)),
          )
          .toList();
      final immediatePromotion =
          promotionLines.length >= 2 &&
          promotionLines.first.from <= seed.anchorEnd + 3;
      final linkedPromotion =
          after.any(
            (line) =>
                line.index > seed.lastIndex &&
                line.from < seed.anchorEnd + 12 &&
                RegExp(r'(?:描述|简介).{0,10}(?:附有|有|找到)链接')
                    .hasMatch(_compact(line.content)),
          ) &&
          after.any(
            (line) =>
                line.index > seed.lastIndex &&
                line.from < seed.anchorEnd + 15 &&
                RegExp(r'亲自查看|试试|下载|领取|购买|体验').hasMatch(_compact(line.content)),
          );
      final signedOff = _find(after, (line) {
        if (line.index <= seed.lastIndex) return false;
        final productSignoff =
            ((supportOnly && immediatePromotion) || seed.has('sponsor')) &&
            promotionLines.where((before) => before.to <= line.from).length >=
                2 &&
            _signoff.hasMatch(_compact(line.content));
        final linkedSignoff =
            linkedPromotion &&
            RegExp(r'^(?:希望.{0,8}玩得开心|(?:我们|咱们)?下次再见)')
                .hasMatch(_compact(line.content));
        return productSignoff || linkedSignoff;
      });
      final resumed = _find(
        after,
        (line) =>
            line.index > seed.lastIndex &&
            RegExp(r'^(?:那么|现在|好了)?让我们(?:来)?看看')
                .hasMatch(_compact(line.content)) &&
            !RegExp(r'(?:这款|产品|它的|效果)').hasMatch(_compact(line.content)) &&
            after.any(
              (before) =>
                  before.to <= line.from &&
                  line.from - before.to <= 5 &&
                  before.hasAny(['cta', 'offer', 'pitch']),
            ),
      );
      final stops = [
        returned,
        softReturn,
        signedOff,
        resumed,
      ].whereType<_Line>().toList()..sort((a, b) => a.from.compareTo(b.from));
      final stop = stops.isEmpty ? null : stops.first;
      final explicitStop = stop != null && stop.has('return');
      double? end = stop != null ? lines[stop.index - 1].to : chapter?.end;
      String? endKind = stop != null
          ? explicitStop
                ? 'explicit-return'
                : identical(stop, signedOff)
                ? 'outro-transition'
                : 'post-offer-transition'
          : chapter != null
          ? 'chapter-end'
          : null;
      var scope = after
          .where((line) => end == null || end == 0 || line.to <= end)
          .toList();
      final earlyFollow = scope.where(
        (line) => line.from <= seed.anchorEnd + 25 && line.index > seed.index,
      );
      if (chapter == null &&
          seed.from < 10 &&
          seed.to - seed.from <= 8 &&
          !earlyFollow.any(
            (line) => line.hasAny(['cta', 'offer', 'pitch', 'product']),
          )) {
        output.add(
          _result(
            seed.from,
            seed.anchorEnd,
            seed,
            [seed],
            {
              'start': {'kind': 'sponsor-statement'},
              'end': {'kind': 'statement-end'},
            },
            keep: true,
            reasons: ['single-statement-without-promotional-continuation'],
          ),
        );
        continue;
      }
      final nearby =
          times
              .where(
                (time) =>
                    time.time >= start - 15 &&
                    time.time < (end == null || end == 0 ? limit : end) &&
                    time.end > seed.anchorEnd &&
                    time.end <= limit &&
                    time.end - start <= _searchSeconds &&
                    (end == null ||
                        end == 0 ||
                        (time.end - end).abs() <= _endpointTolerance),
              )
              .toList()
            ..sort((a, b) => a.end.compareTo(b.end));
      final groups = <_DestinationGroup>[];
      for (final time in nearby) {
        var group = _find(
          groups,
          (value) => (value.end - time.end).abs() <= _endpointTolerance,
        );
        if (group == null) {
          group = _DestinationGroup(time.end);
          groups.add(group);
        }
        group.references.add(time);
      }
      groups.sort((a, b) {
        final count = b.references.length.compareTo(a.references.length);
        return count != 0 ? count : a.end.compareTo(b.end);
      });
      final selected = groups.isEmpty ? null : groups.first;
      final conflict = (end == null || end == 0) && groups.length > 1;
      if ((end == null || end == 0) && selected != null) {
        end = selected.end;
        endKind = 'explicit-danmaku-end';
      }
      var continuingAfterTime = false;
      if (endKind == 'explicit-danmaku-end') {
        final continuation = after
            .where(
              (line) =>
                  line.from >= end! &&
                  line.from <= end + 12 &&
                  line.hasAny(['cta', 'offer']),
            )
            .toList();
        if (continuation.isNotEmpty) {
          end = continuation.last.to;
          endKind = 'commercial-continuation-after-timestamp';
          continuingAfterTime = true;
        }
        if (!continuingAfterTime) end = _alignTimeEnd(end!, lines);
      }
      if (end == null || end == 0) {
        var gapIndex = -1;
        for (var i = 1; i < after.length; i++) {
          if (after[i].from - after[i - 1].to > _gapSeconds) {
            gapIndex = i;
            break;
          }
        }
        scope = gapIndex < 0 ? after : after.sublist(0, gapIndex);
        final commercialLines = scope.where(_commercial).toList();
        end = commercialLines.isEmpty
            ? seed.anchorEnd
            : commercialLines.last.to;
        endKind = nextSeed != null && limit == nextSeed.from
            ? 'unresolved-before-next-sponsor'
            : 'last-observed-commercial-line';
      }
      scope = lines
          .where((line) => line.from >= start && line.to <= end!)
          .toList();
      if (!_valid(start, end, duration)) continue;
      final sustained =
          _chain(scope) &&
          scope.length >= 4 &&
          end - start >= _minimumBreakSeconds;
      final independentBreak =
          explicitStop ||
          chapter != null ||
          (selected != null &&
              seed.has('sponsor') &&
              scope.any((line) => line.has('cta')));
      final themeRisk =
          ((productTheme || ownCourse) && !independentBreak) ||
          end - start > duration * _chapterFraction;
      final hardEnd = [
        'explicit-return',
        'explicit-danmaku-end',
        'chapter-end',
      ].contains(endKind);
      final strongStart = seed.has('sponsor');
      final corroboratedIntro =
          seed.has('sponsorIntro') &&
          selected != null &&
          scope
                  .where(_commercial)
                  .map((line) => _compact(line.content))
                  .toSet()
                  .length >=
              3;
      var subtitleGap = false;
      for (var i = 1; i < scope.length; i++) {
        if (scope[i].from - scope[i - 1].to > _gapSeconds) {
          subtitleGap = true;
          break;
        }
      }
      final auto =
          (strongStart || corroboratedIntro) &&
          sustained &&
          hardEnd &&
          !conflict &&
          !themeRisk &&
          (!subtitleGap || chapter != null);
      final keep =
          (themeRisk && stop == null && chapter == null) ||
          (supportOnly && !explicitStop && signedOff == null) ||
          (chapter == null && end <= seed.anchorEnd && !linkedPromotion);
      output.add(
        _result(
          start,
          end,
          seed,
          scope,
          {
            'sources': [
              if (chapter != null) 'chapters',
              if (selected != null) 'danmaku-time',
            ],
            'start': {
              'kind': chapter != null ? 'chapter-start' : 'sponsor-statement',
              'time': start,
            },
            'end': {
              'kind': endKind,
              'time': end,
              if (stop != null) 'returnLine': _statement(stop),
            },
            if (chapter != null) 'chapter': chapter.toMap(),
            if (selected != null)
              'timeReferences': selected.references
                  .take(6)
                  .map((time) => time.toMap())
                  .toList(),
            'alternativeEnds': groups
                .skip(1)
                .map(
                  (group) => {
                    'end': group.end,
                    'references': group.references.length,
                  },
                )
                .toList(),
          },
          auto: auto,
          keep: keep,
          reasons: [
            if (!strongStart && !corroboratedIntro) 'weak-sponsor-identity',
            if (!sustained) 'insufficient-promotional-continuation',
            if (!hardEnd) 'end-needs-review',
            if (continuingAfterTime)
              'commercial-content-after-time-destination',
            if (conflict) 'conflicting-time-destinations',
            if (subtitleGap && chapter == null) 'subtitle-continuity-gap',
            if (themeRisk) 'content-theme-may-be-kept',
          ],
        ),
      );
    }
    // Recover a manual chapter even without an independent sponsor statement.
    for (final chapter in chapters) {
      if (output.any(
        (segment) =>
            _overlapNumbers(
              segment['start'],
              segment['end'],
              chapter.start,
              chapter.end,
            ) >
            0,
      )) {
        continue;
      }
      final body = lines
          .where((line) => line.from >= chapter.start && line.to <= chapter.end)
          .toList();
      final completeCta = body.any(
        (line) => line.has('cta') && line.hasAny(['offer', 'pitch']),
      );
      if ((!_chain(body) || !body.any((line) => line.has('cta'))) &&
          !completeCta) {
        continue;
      }
      final community = _reactions(
        input['danmaku'],
        chapter.start,
        chapter.end,
      );
      final corroborated =
          completeCta &&
          body.any((line) => line.has('relationship')) &&
          community.length >= 2 &&
          !productTheme &&
          !ownCourse;
      output.add(
        _result(
          chapter.start,
          chapter.end,
          null,
          body,
          {
            'sources': ['chapters'],
            'start': {'kind': 'chapter-start', 'time': chapter.start},
            'end': {'kind': 'chapter-end', 'time': chapter.end},
            'chapter': chapter.toMap(),
            'commercialReactions': community.take(6).toList(),
          },
          auto: corroborated,
          reasons: corroborated
              ? []
              : ['commercial-chapter-without-explicit-sponsor-start'],
        ),
      );
    }
    output.sort((a, b) {
      final start = (a['start'] as num).compareTo(b['start'] as num);
      return start != 0 ? start : (a['end'] as num).compareTo(b['end'] as num);
    });
    return output;
  }

  static ({List<String> roles, List<String> matched}) _classify(
    String text,
    Map<String, dynamic> Function(String)? getSubtitleEvidence,
  ) {
    final roles = <String>{};
    final matched = <String>{};
    for (final clause in _compact(text).split(RegExp(r'[。！？!?；;]'))) {
      if (_negative.hasMatch(clause) || _reported.hasMatch(clause)) continue;
      for (final entry in _patterns.entries) {
        if (entry.key == 'sponsorIntro' && _crowdReminder.hasMatch(clause)) {
          continue;
        }
        final match = entry.value.firstMatch(clause);
        if (match != null) {
          roles.add(entry.key);
          matched.add(match.group(0)!);
        }
      }
      if (getSubtitleEvidence != null) {
        final evidence = getSubtitleEvidence(clause);
        for (final role in _list(evidence['categories'])) {
          if (role != 'sponsor') roles.add(role as String);
        }
        matched.addAll(_list(evidence['matched']).cast<String>());
      }
    }
    return (roles: roles.toList(), matched: matched.toList());
  }

  static List<_Line> _prepare(
    Object? subtitles,
    double duration,
    Map<String, dynamic> Function(String)? getSubtitleEvidence,
  ) {
    final lines = <_Line>[];
    for (final value in _list(subtitles)) {
      if (value is! Map || value['content'] is! String) continue;
      final from = _finiteNumber(value['from']);
      final to = _finiteNumber(value['to']);
      if (!_valid(from, to, duration)) continue;
      lines.add(_Line(from!, to!, value['content'] as String));
    }
    lines.sort((a, b) {
      final from = a.from.compareTo(b.from);
      return from != 0 ? from : a.to.compareTo(b.to);
    });
    final seen = <(double, double, String)>{};
    lines.removeWhere((line) => !seen.add((line.from, line.to, line.content)));
    for (var i = 0; i < lines.length; i++) {
      lines[i].index = i;
      lines[i].lastIndex = i;
    }
    final prepared = <_Line>[];
    for (var index = 0; index < lines.length; index++) {
      final line = lines[index];
      final previous = index > 0 ? lines[index - 1] : null;
      final next = index + 1 < lines.length ? lines[index + 1] : null;
      final quotedContext = lines
          .sublist(math.max(0, index - 3), index)
          .any(
            (before) =>
                line.from - before.to <= 15 &&
                _quotedContext.hasMatch(before.content),
          );
      final negatedWrap =
          previous != null &&
          line.from - previous.to <= _wrapSeconds &&
          _negatedWrap.hasMatch(previous.content.trim());
      var evidence = _classify(
        negatedWrap ? previous.content + line.content : line.content,
        getSubtitleEvidence,
      );
      var anchorEnd = line.to;
      bool sponsor(({List<String> roles, List<String> matched}) value) => value
          .roles
          .any(['sponsor', 'sponsorIntro', 'supportCredit'].contains);
      if (!negatedWrap &&
          next != null &&
          next.from >= line.to &&
          next.from - line.to <= _wrapSeconds &&
          !sponsor(evidence) &&
          !sponsor(_classify(next.content, getSubtitleEvidence))) {
        final joined = _classify(
          line.content + next.content,
          getSubtitleEvidence,
        );
        if (sponsor(joined)) {
          evidence = joined;
          anchorEnd = next.to;
        }
      }
      final roles = evidence.roles
          .where(
            (role) =>
                !quotedContext ||
                ![
                  'sponsor',
                  'sponsorIntro',
                  'supportCredit',
                  'relationship',
                ].contains(role),
          )
          .toList();
      prepared.add(
        line.copy()
          ..roles = roles
          ..matched = evidence.matched
          ..anchorEnd = anchorEnd,
      );
    }
    return prepared;
  }

  static String _cleanInstruction(Object? text) =>
      _text(text)
          .trim()
          .replaceAll(RegExp(r'^[░▒▓█▌▐▏▎▍▊▋▉★☆✦✧]+|[░▒▓█▌▐▏▎▍▊▋▉★☆✦✧]+$'), '')
          .trim();

  static List<_Destination> _destinations(
    Object? danmaku,
    double duration,
    Map<String, dynamic>? Function(String)? extractTimeFromText,
    List<String> Function(String)? getTimestampSkipCues,
  ) {
    final result = <_Destination>[];
    for (final comment in _list(danmaku)) {
      if (comment is! Map) continue;
      final time = _finiteNumber(comment['time']);
      if (time == null || time < 0 || time >= duration) continue;
      final text = _cleanInstruction(comment['textContent']);
      Map<String, dynamic>? parsed;
      List<String>? cues;
      if (extractTimeFromText != null && getTimestampSkipCues != null) {
        parsed = extractTimeFromText(text);
        if (parsed != null) cues = getTimestampSkipCues(text);
      } else {
        final match =
            RegExp(r'^(?:跳过广告|广告结束|空降|跳伞)\s*(\d{1,2})[:：](\d{2})[!！。]?$')
                .firstMatch(text) ??
            RegExp(r'^(\d{1,2})(\d{2})工程[!！。]?$').firstMatch(text);
        if (match != null && int.parse(match.group(2)!) < 60) {
          parsed = {
            'time':
                int.parse(match.group(1)!) * 60 + int.parse(match.group(2)!),
          };
          cues = ['explicit-time-command'];
        }
      }
      final end = _finiteNumber(parsed?['time']);
      if (parsed == null ||
          cues == null ||
          cues.isEmpty ||
          !_valid(time, end, duration)) {
        continue;
      }
      result.add(_Destination(time, end!, cues, _slice(text, 120)));
    }
    return result;
  }

  static List<_Chapter> _chapterRanges(Object? chapters, double duration) {
    final result = <_Chapter>[];
    for (final value in _list(chapters)) {
      if (value is! Map) continue;
      final from = _finiteNumber(value['from']);
      final to = _finiteNumber(value['to']);
      if (!_valid(from, to, duration)) continue;
      result.add(_Chapter(from!, to!, _slice(_text(value['content']), 120)));
    }
    result.sort((a, b) => a.start.compareTo(b.start));
    for (var i = 1; i < result.length; i++) {
      if (result[i].start < result[i - 1].end) return [];
    }
    return [
      for (var i = 1; i < result.length - 1; i++)
        if (result[i].end - result[i].start <= _searchSeconds &&
            result[i].end - result[i].start <= duration * _chapterFraction)
          result[i],
    ];
  }

  static List<Map<String, dynamic>> _reactions(
    Object? danmaku,
    double start,
    double end,
  ) {
    final found = <String, Map<String, dynamic>>{};
    for (final comment in _list(danmaku)) {
      if (comment is! Map) continue;
      final time = _finiteNumber(comment['time']);
      if (time == null || time < start || time >= end) continue;
      final text = _compact(comment['textContent']);
      if (RegExp(r'(?:不是|没|无|不算|是不是|难道|并非)').hasMatch(text)) continue;
      if (!RegExp(r'感谢甲方|恭喜.{0,4}接广|接到商单|甲方.{0,6}文案').hasMatch(text)) continue;
      found.putIfAbsent(text, () => {'time': time, 'text': _slice(text, 120)});
    }
    return found.values.toList();
  }

  static double _alignTimeEnd(double end, List<_Line> lines) {
    final previous = lines
        .where((line) => line.to <= end && end - line.to <= _endpointTolerance)
        .toList();
    if (previous.isEmpty) return end;
    final last = previous.last;
    final next = last.index + 1 < lines.length ? lines[last.index + 1] : null;
    final closing = lines.any(
      (line) =>
          line.to <= last.to && last.to - line.to <= 5 && _commercial(line),
    );
    return closing && next != null && !_commercial(next) && next.from >= last.to
        ? last.to
        : end;
  }

  static bool _chain(List<_Line> lines) {
    final unique = lines
        .where(_commercial)
        .map((line) => _compact(line.content))
        .toSet();
    final roles = lines.expand((line) => line.roles).toSet();
    return unique.length >= 2 && ['cta', 'offer', 'pitch'].any(roles.contains);
  }

  static Map<String, dynamic> _statement(_Line line) => {
    'from': line.from,
    'to': line.anchorEnd,
    'roles': line.roles,
    'matchedKeywords': line.matched.take(6).toList(),
  };

  static Map<String, dynamic> _result(
    double start,
    double end,
    _Line? seed,
    List<_Line> body,
    Map<String, dynamic> boundary, {
    bool keep = false,
    bool auto = false,
    List<String> reasons = const [],
  }) {
    final autoEligible = !keep && auto;
    return {
      'start': start,
      'end': end,
      'source': 'segment-detector',
      'sources': [
        'subtitles',
        ...{..._list(boundary['sources'])},
      ],
      'contentType': autoEligible || (seed != null && _sponsor(seed))
          ? 'ad'
          : 'uncertain',
      'skipDecision': keep ? 'keep' : 'skip',
      'requiresConfirmation': !autoEligible,
      'autoEligible': autoEligible,
      'confidence': autoEligible ? 'high' : 'low',
      'boundaryConfidence': autoEligible ? 'high' : 'uncertain',
      'reason': keep
          ? 'standalone-or-content-theme-kept'
          : 'complete-sponsor-break',
      'matchedKeywords': body
          .expand((line) => line.matched)
          .toSet()
          .take(24)
          .toList(),
      'boundaryEvidence': boundary,
      'observedEvidence': body
          .where((line) => _commercial(line) || _sponsor(line))
          .take(8)
          .map(_statement)
          .toList(),
      'observedLineCount': body.length,
      'reviewReasons': reasons,
      'earlyAdEvidence': autoEligible && start < 60,
    };
  }

  static bool _valid(double? start, double? end, double duration) =>
      start != null &&
      end != null &&
      start >= 0 &&
      end > start &&
      end <= duration;
  static double _overlapMap(Map<String, dynamic> a, Map<String, dynamic> b) =>
      _overlapNumbers(
        a['start'] as num,
        a['end'] as num,
        b['start'] as num,
        b['end'] as num,
      );
  static double _overlapNumbers(num aStart, num aEnd, num bStart, num bEnd) =>
      math.max(0, math.min(aEnd, bEnd) - math.max(aStart, bStart)).toDouble();
  static bool _sponsor(_Line line) =>
      line.hasAny(['sponsor', 'sponsorIntro', 'supportCredit']);
  static bool _commercial(_Line line) =>
      line.hasAny(['cta', 'offer', 'pitch', 'price']);
  static String _text(Object? value) =>
      value == null || value == false || value == 0 ? '' : value.toString();
  static String _compact(Object? value) =>
      _text(value).toLowerCase().replaceAll(RegExp(r'\s+'), '');
  static List<dynamic> _list(Object? value) => value is List ? value : const [];
  static double? _finiteNumber(Object? value) =>
      value is num && value.isFinite ? value.toDouble() : null;
  static String _slice(String text, int end) =>
      text.substring(0, math.min(text.length, end));
  static T? _find<T>(Iterable<T> values, bool Function(T) predicate) {
    for (final value in values) {
      if (predicate(value)) return value;
    }
    return null;
  }
}

class _Line {
  _Line(this.from, this.to, this.content);

  final double from;
  final double to;
  final String content;
  List<String> roles = [];
  List<String> matched = [];
  late double anchorEnd = to;
  int index = 0;
  int lastIndex = 0;

  bool has(String role) => roles.contains(role);
  bool hasAny(List<String> values) => roles.any(values.contains);
  _Line copy() => _Line(from, to, content)
    ..roles = List.of(roles)
    ..matched = List.of(matched)
    ..anchorEnd = anchorEnd
    ..index = index
    ..lastIndex = lastIndex;
}

class _Chapter {
  const _Chapter(this.start, this.end, this.title);
  final double start;
  final double end;
  final String title;
  Map<String, dynamic> toMap() => {'start': start, 'end': end, 'title': title};
}

class _Destination {
  const _Destination(this.time, this.end, this.cues, this.text);
  final double time;
  final double end;
  final List<String> cues;
  final String text;
  Map<String, dynamic> toMap() => {
    'time': time,
    'end': end,
    'cues': cues,
    'text': text,
  };
}

class _DestinationGroup {
  _DestinationGroup(this.end);
  final double end;
  final List<_Destination> references = [];
}
