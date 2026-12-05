/// A timestamped chapter, subtitle, or danmaku item.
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

/// A locally detected advertising interval.
class SmartSkipRange {
  const SmartSkipRange({
    required this.startMs,
    required this.endMs,
    required this.autoEligible,
  });

  final int startMs;
  final int endMs;

  /// Weak or conflicting evidence must remain a manual skip suggestion.
  final bool autoEligible;
}

/// Combines explicit timeline labels, spoken transitions, and danmaku guidance.
///
/// This is an independent Dart implementation of the evidence-fusion approach
/// described by BiliSmartSkip. It has no network or model-service dependencies.
class SmartSkipDetector {
  SmartSkipDetector._();

  static const _boundaryToleranceMs = 8000;
  static const _maximumRangeMs = 5 * 60 * 1000;

  static final _timestamp = RegExp(
    r'(?<![\d:])(?:(\d{1,2}):)?(\d{1,3}):([0-5]\d)(?![\d:])',
  );
  static final _adLabel = RegExp(
    r'恰[饭飯]|(?:^|[\s，,。:：\-—（(【\[])工商'
    r'(?:$|[\s，,。:：\-—）)】\]]|[时時][间間]|[环環][节節]|[开開]始|口播)|'
    r'[广廣]告|[赞贊]助|商务合作|商務合作|商业合作|商業合作|'
    r'付费推广|付費推廣|推广[环環][节節]|推廣[环環][节節]|'
    r'\bsponsor(?:ed|ship)?\b|\bpaid promotion\b|\badvertisement\b',
    caseSensitive: false,
  );
  static final _adDiscussion = RegExp(
    r'(?:无|無|没|沒|非|不是|不含|不接|不做|不[带帶]|拒[绝絕]|跳[过過]|'
    r'屏蔽|拦截|攔截|去除|过滤|過濾).{0,4}'
    r'(?:[广廣]告|[赞贊]助|工商|恰[饭飯]|商[务務业業]合作|[推][广廣])|'
    r'(?:如何|怎么|怎麼|为什么|為什麼|什么是|什麼是|[讨討][论論]|'
    r'聊聊|[谈談][谈談]|分析|[评評][价價]|吐槽|揭秘|回[顾顧]|[复復][盘盤])'
    r'.{0,10}(?:[广廣]告|[赞贊]助|工商|恰[饭飯]|商[务務业業]合作)|'
    r'[广廣]告.{0,8}(?:原理|分析|行业|行業|历史|歷史|屏蔽|拦截|攔截|过滤|過濾|'
    r'设计|設計|教程|教学|教學|案例|识别|識別|收益|变现|變現|投放|算法|'
    r'文化|美学|美學|创意|創意|[营營][销銷]|机制|機制|心理|[骗騙]局|'
    r'揭秘|真相|吐槽|[争爭][议議]|回[顾顧]|[评評][测測]|[测測][试試]|'
    r'为什么|為什麼|是什么|是什麼)|'
    r'[赞贊]助.{0,8}(?:机制|機制|流程|模式|收益|争议|爭議)|'
    r'商[务務业業]合作.{0,8}(?:流程|模式|教程)|'
    r'\b(?:no ads|not (?:an? )?(?:advertisement|sponsored)|ad blocker|'
    r'advertising industry|(?:advertisement|sponsor(?:ship)?) analysis)\b',
    caseSensitive: false,
  );
  static final _speechStart = RegExp(
    r'(?:插播|插入|进入|進入|来到|來到|开始|開始).{0,8}(?:[广廣]告|恰[饭飯]|工商)|'
    r'(?:接下来|接下來|下面|现在|現在|先|这里|這裡).{0,8}(?:恰[饭飯]|工商|[广廣]告[时時][间間])|'
    r'(?:本期|本次|这期|這期)(?:视频|視頻|节目|節目|内容|內容)?'
    r'.{0,12}(?:由|获得|獲得|得到).{1,40}(?:[赞贊]助|冠名|商业支持|商業支持)|'
    r'感谢.{1,30}对(?:本期|本次|这期)(?:视频|节目)?.{0,8}(?:支持|赞助)|'
    r'感謝.{1,30}對(?:本期|本次|這期)(?:視頻|節目)?.{0,8}(?:支持|贊助)|'
    r'\b(?:this (?:video|episode) is sponsored by|a word from our sponsor)\b',
    caseSensitive: false,
  );
  static final _speechEnd = RegExp(
    r'(?:[广廣]告|恰[饭飯]|工商)(?:[时時][间間]|[环環][节節]|部分)?'
    r'.{0,8}(?:[结結]束|到此|完[毕畢])|'
    r'(?:回到|回[归歸]|[继繼][续續]|[开開]始).{0,8}'
    r'(?:正片|正文|主[题題]|刚才的话题|剛才的話題)|'
    r'\b(?:back to the (?:video|topic)|end of (?:the )?ad)\b',
    caseSensitive: false,
  );
  static final _softSpeechEnd = RegExp(
    r'(?:好了|好的|那么|那麼)[，,。\s]*(?:我们|我們)?[继繼][续續]|'
    r'(?:我们|我們)[继繼][续續](?:刚才|剛才|往下|接着|接著)',
  );
  static final _labelEnd = RegExp(
    r'(?:[广廣]告|恰[饭飯]|工商|[赞贊]助|商[务務业業]合作|推[广廣])'
    r'(?:[时時][间間]|[环環][节節]|部分|[内內]容)?'
    r'.{0,8}(?:[结結]束|完[毕畢]|完了|到此|收尾)|'
    r'\b(?:end of (?:the )?(?:advertisement|sponsor(?:ship)?)|'
    r'(?:advertisement|sponsor(?:ship)?)(?: segment)? (?:ends?|over|finished))\b',
    caseSensitive: false,
  );
  static final _guide = RegExp(
    r'空降|指[挥揮]部|跳[过過](?:[广廣]告)?|[广廣]告.{0,8}(?:到|至|[结結]束)',
  );
  static final _arrival = RegExp(
    r'感[谢謝](?:指[挥揮]部|空降)|(?:成功降落|降落成功|空降成功)|'
    r'[广廣]告[结結]束|正片[开開]始',
  );

  /// Allows callers to retain only danmaku that can contribute evidence.
  static bool isDanmakuEvidence(String text) =>
      _guide.hasMatch(text) || _arrival.hasMatch(text);

  static List<SmartSkipRange> detect({
    required int durationMs,
    String description = '',
    List<SmartSkipCue> chapters = const [],
    List<SmartSkipCue> subtitles = const [],
    List<SmartSkipCue> danmaku = const [],
  }) {
    if (durationMs <= 0) return const [];

    final candidates = <_Candidate>[
      ..._timelineCandidates(chapters, durationMs, _Source.chapter),
      ..._descriptionCandidates(description, durationMs),
      ..._subtitleCandidates(subtitles, durationMs),
      ..._danmakuCandidates(danmaku, durationMs),
    ]..sort((a, b) => a.startMs.compareTo(b.startMs));

    final merged = <_Candidate>[];
    for (final candidate in candidates) {
      if (merged.isEmpty || merged.last.endMs <= candidate.startMs) {
        merged.add(candidate);
        continue;
      }

      final previous = merged.removeLast();
      final compatible =
          (previous.startMs - candidate.startMs).abs() <=
              _boundaryToleranceMs &&
          (previous.endMs - candidate.endMs).abs() <= _boundaryToleranceMs;
      final preferred = _preferred(previous, candidate);
      merged.add(
        _Candidate(
          startMs: preferred.startMs,
          endMs: preferred.endMs,
          source: preferred.source,
          autoEligible:
              compatible &&
              !previous.conflicted &&
              !candidate.conflicted &&
              (previous.autoEligible ||
                  candidate.autoEligible ||
                  previous.source != candidate.source),
          conflicted:
              previous.conflicted || candidate.conflicted || !compatible,
        ),
      );
    }

    return [
      for (final candidate in merged)
        SmartSkipRange(
          startMs: candidate.startMs,
          endMs: candidate.endMs,
          autoEligible:
              candidate.autoEligible &&
              candidate.endMs - candidate.startMs <= 3 * 60 * 1000 &&
              (candidate.endMs - candidate.startMs) * 2 <= durationMs &&
              candidate.endMs < durationMs,
        ),
    ];
  }

  static Iterable<_Candidate> _timelineCandidates(
    List<SmartSkipCue> input,
    int durationMs,
    _Source source,
  ) sync* {
    final cues = _orderedCues(input, durationMs);
    for (var index = 0; index < cues.length; index++) {
      final cue = cues[index];
      if (!_isAdLabel(cue.text)) continue;

      final nextStart = index + 1 < cues.length
          ? cues[index + 1].startMs
          : durationMs;
      final endMs = (cue.endMs ?? nextStart).clamp(cue.startMs, nextStart);
      if (_validRange(cue.startMs, endMs, durationMs)) {
        yield _Candidate(
          startMs: cue.startMs,
          endMs: endMs,
          source: source,
          autoEligible: endMs < durationMs,
        );
      }
    }
  }

  static Iterable<_Candidate> _descriptionCandidates(
    String description,
    int durationMs,
  ) sync* {
    final timeline = <SmartSkipCue>[];
    for (final line in description.replaceAll('：', ':').split('\n')) {
      final times = _timestamp.allMatches(line).toList();
      if (times.isEmpty) continue;

      if (times.length == 2 &&
          RegExp(r'^\s*[-~～—–至到]+\s*$').hasMatch(
            line.substring(times.first.end, times.last.start),
          )) {
        final label =
            line.substring(0, times.first.start) +
            line.substring(times.last.end);
        final startMs = _timeMs(times.first);
        final endMs = _timeMs(times.last);
        if (_isAdLabel(label) && _validRange(startMs, endMs, durationMs)) {
          yield _Candidate(
            startMs: startMs,
            endMs: endMs,
            source: _Source.description,
            autoEligible: true,
          );
        }
        continue;
      }

      for (var index = 0; index < times.length; index++) {
        final timestamp = times[index];
        final labelEnd = index + 1 < times.length
            ? times[index + 1].start
            : line.length;
        final label = line.substring(timestamp.end, labelEnd).trim();
        timeline.add(
          SmartSkipCue(startMs: _timeMs(timestamp), text: label),
        );
      }
    }
    yield* _timelineCandidates(timeline, durationMs, _Source.description);
  }

  static Iterable<_Candidate> _subtitleCandidates(
    List<SmartSkipCue> input,
    int durationMs,
  ) sync* {
    final cues = _orderedCues(input, durationMs);
    int? startMs;
    for (var index = 0; index < cues.length; index++) {
      final cue = cues[index];
      if (startMs != null && cue.startMs - startMs > _maximumRangeMs) {
        startMs = null;
      }

      final speech = _speechWindow(cues, index);
      if (startMs == null) {
        final start = _speechStart.firstMatch(speech.text);
        if (start != null && !_adDiscussion.hasMatch(speech.text)) {
          startMs = _matchedCueStart(
            cues,
            index,
            speech.lastIndex,
            start.start,
          );
          index = speech.lastIndex;
        }
        continue;
      }

      final strongEnd = _speechEnd.firstMatch(speech.text);
      final end = strongEnd ?? _softSpeechEnd.firstMatch(speech.text);
      if (end == null) continue;
      final endMs = _matchedCueStart(cues, index, speech.lastIndex, end.start);
      if (_validRange(startMs, endMs, durationMs)) {
        yield _Candidate(
          startMs: startMs,
          endMs: endMs,
          source: _Source.subtitle,
          autoEligible: strongEnd != null,
        );
      }
      startMs = null;
      index = speech.lastIndex;
    }
  }

  static Iterable<_Candidate> _danmakuCandidates(
    List<SmartSkipCue> input,
    int durationMs,
  ) sync* {
    final cues = _orderedCues(input, durationMs);
    final guides = <_Guide>[];
    final arrivals = <int>[];
    final seenGuides = <(int, int)>{};
    for (final cue in cues) {
      final text = cue.text.replaceAll('：', ':');
      if (_arrival.hasMatch(text)) arrivals.add(cue.startMs);
      if (!_guide.hasMatch(text)) continue;
      final time = _timestamp.firstMatch(text);
      if (time == null) continue;
      final targetMs = _timeMs(time);
      if (_validRange(cue.startMs, targetMs, durationMs) &&
          seenGuides.add((cue.startMs, targetMs))) {
        guides.add(_Guide(cue.startMs, targetMs));
      }
    }

    final groups = <List<_Guide>>[];
    final recentGroups = <int, List<_Guide>>{};
    for (final guide in guides) {
      final bucket = guide.targetMs ~/ 5000;
      List<_Guide>? group;
      for (var offset = -1; offset <= 1; offset++) {
        final recent = recentGroups[bucket + offset];
        if (recent != null &&
            (guide.targetMs - recent.first.targetMs).abs() <= 5000 &&
            guide.startMs - recent.first.startMs <= 20000) {
          group = recent;
          break;
        }
      }
      if (group == null) {
        group = [];
        groups.add(group);
      }
      group.add(guide);
      recentGroups[bucket] = group;
    }

    for (final group in groups) {
      final startMs = group.first.startMs;
      group.sort((a, b) => a.targetMs.compareTo(b.targetMs));
      final targetMs = group[group.length ~/ 2].targetMs;
      yield _Candidate(
        startMs: startMs,
        endMs: targetMs,
        source: _Source.danmaku,
        autoEligible: group.length >= 2 && _hasArrival(arrivals, targetMs),
      );
    }
  }

  static ({String text, int lastIndex}) _speechWindow(
    List<SmartSkipCue> cues,
    int firstIndex,
  ) {
    final text = StringBuffer(cues[firstIndex].text);
    var lastIndex = firstIndex;
    // Captions often split one sentence into several short entries.
    while (lastIndex + 1 < cues.length &&
        lastIndex < firstIndex + 2 &&
        cues[lastIndex + 1].startMs - cues[firstIndex].startMs <= 6000 &&
        !_speechStart.hasMatch(text.toString()) &&
        !_speechEnd.hasMatch(text.toString()) &&
        !_softSpeechEnd.hasMatch(text.toString())) {
      lastIndex++;
      text.write(cues[lastIndex].text);
    }
    return (text: text.toString(), lastIndex: lastIndex);
  }

  static int _matchedCueStart(
    List<SmartSkipCue> cues,
    int firstIndex,
    int lastIndex,
    int textOffset,
  ) {
    for (var index = firstIndex; index <= lastIndex; index++) {
      if (textOffset < cues[index].text.length) return cues[index].startMs;
      textOffset -= cues[index].text.length;
    }
    return cues[lastIndex].startMs;
  }

  static bool _hasArrival(List<int> arrivals, int targetMs) {
    var lower = 0;
    var upper = arrivals.length;
    while (lower < upper) {
      final middle = (lower + upper) ~/ 2;
      if (arrivals[middle] < targetMs - _boundaryToleranceMs) {
        lower = middle + 1;
      } else {
        upper = middle;
      }
    }
    return lower < arrivals.length &&
        arrivals[lower] <= targetMs + _boundaryToleranceMs;
  }

  static List<SmartSkipCue> _orderedCues(
    List<SmartSkipCue> input,
    int durationMs,
  ) => [
    for (final cue in input)
      if (cue.startMs >= 0 &&
          cue.startMs < durationMs &&
          cue.text.trim().isNotEmpty)
        cue,
  ]..sort((a, b) => a.startMs.compareTo(b.startMs));

  static bool _isAdLabel(String text) =>
      text.length <= 80 &&
      _adLabel.hasMatch(text) &&
      !_adDiscussion.hasMatch(text) &&
      !_labelEnd.hasMatch(text) &&
      !_speechEnd.hasMatch(text);

  static bool _validRange(int startMs, int endMs, int durationMs) {
    final lengthMs = endMs - startMs;
    return startMs >= 0 &&
        endMs <= durationMs &&
        lengthMs >= 3000 &&
        lengthMs <= _maximumRangeMs &&
        lengthMs * 5 <= durationMs * 3;
  }

  static int _timeMs(RegExpMatch match) =>
      ((int.tryParse(match[1] ?? '') ?? 0) * 3600 +
          int.parse(match[2]!) * 60 +
          int.parse(match[3]!)) *
      1000;

  static _Candidate _preferred(_Candidate first, _Candidate second) {
    if (first.source.index != second.source.index) {
      return first.source.index > second.source.index ? first : second;
    }
    return first.endMs - first.startMs <= second.endMs - second.startMs
        ? first
        : second;
  }
}

enum _Source { danmaku, subtitle, description, chapter }

class _Candidate {
  const _Candidate({
    required this.startMs,
    required this.endMs,
    required this.source,
    required this.autoEligible,
    this.conflicted = false,
  });

  final int startMs;
  final int endMs;
  final _Source source;
  final bool autoEligible;
  final bool conflicted;
}

class _Guide {
  const _Guide(this.startMs, this.targetMs);

  final int startMs;
  final int targetMs;
}
