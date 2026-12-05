// BiliSmartSkip v2.2.0 community and transcript evidence, ported with permission.
// Upstream author: wzy403 and BiliSmartSkip contributors.
// https://github.com/wzy403/BiliSmartSkip/blob/fc3411c7d990dc9da26ccd552b60a6b1023f1ae5/scr/ad-signals.js
// Upstream license: GPL-2.0. See the upstream repository LICENSE.
// All input and output times in this module use seconds, as in the upstream API.

import 'dart:math' as math;

typedef BiliSignalRecord = Map<String, dynamic>;

/// The full upstream community and transcript evidence pipeline.
///
/// Rules identify commercial passages. The generated pitch model only helps
/// place the first and last subtitle line within an identified passage.
abstract final class BiliAdSignals {
  static const Map<String, num> limits = {
    'minSeconds': 10,
    'maxSeconds': 300,
    'destinationTolerance': 3,
    'pressTolerance': 20,
    'pairGapSeconds': 12,
    'reactionLeadSeconds': 6,
    'reactionSeconds': 60,
    'introSeconds': 60,
    'openingSeconds': 30,
    'openingMaxSeconds': 120,
    'breaksPerVideo': 3,
    'anchorGapSeconds': 30,
    'growBackSeconds': 240,
    'growForwardSeconds': 45,
    'wrapSeconds': 1.5,
    'minBlockSeconds': 8,
    'signOffSeconds': 45,
    'creditBodyScore': 2,
  };

  static final _decoration = RegExp(
    r'[░▒▓█▌▐▏▎▍▊▋▉★☆✦✧■□◆◇▲△▼▽●○♦♢【】\[\]「」『』《》]+',
  );
  static final _whitespace = RegExp(r'\s+');
  static const _zhDigits = {
    '零': 0,
    '一': 1,
    '二': 2,
    '两': 2,
    '三': 3,
    '四': 4,
    '五': 5,
    '六': 6,
    '七': 7,
    '八': 8,
    '九': 9,
  };
  static const _numberPattern = r'[零一二两三四五六七八九十]{1,3}|\d{1,2}';
  static const _clockStart = r'(?<![\d.]|\d\s*[:：])';
  static final _clocks = <(RegExp, num Function(RegExpMatch), String)>[
    (
      RegExp(
        '$_clockStart'
        r'(\d{1,2})\s*[:：]\s*([0-5]\d)\s*[:：]\s*([0-5]\d)(?![\d:：])',
      ),
      (m) => int.parse(m[1]!) * 3600 + int.parse(m[2]!) * 60 + int.parse(m[3]!),
      'clock',
    ),
    (
      RegExp(
        '$_clockStart'
        r'(\d{1,2})\s*[:：∶;；]\s*([0-5]\d)(?![\d:：])',
      ),
      (m) => int.parse(m[1]!) * 60 + int.parse(m[2]!),
      'clock',
    ),
    (
      RegExp(
        r'(?<![\d零一二两三四五六七八九十])('
        '$_numberPattern'
        r')\s*分\s*钟?\s*('
        '$_numberPattern'
        r')\s*(秒?)',
      ),
      (m) => _toNumber(m[2]!) < 60 && !(m[1] == '十' && m[3]!.isEmpty)
          ? _toNumber(m[1]!) * 60 + _toNumber(m[2]!)
          : double.nan,
      'clock',
    ),
    (
      RegExp(r'(?<![\d.])(\d{1,2})[.．]([0-5]\d)\s*(?:工程|认证)'),
      (m) => int.parse(m[1]!) * 60 + int.parse(m[2]!),
      'code',
    ),
    (
      RegExp(r'(?<!\d)(\d{1,2})([0-5]\d)\s*(?:工程|认证)'),
      (m) => int.parse(m[1]!) * 60 + int.parse(m[2]!),
      'code',
    ),
    (
      RegExp(
        r'(?:空降|跳伞|跳转|跳到|跳至|传送|指路|直达|快进到?)[\s:：,，到至→~-]{0,3}(\d{1,2})([0-5]\d)(?!\d)',
      ),
      (m) => int.parse(m[1]!) * 60 + int.parse(m[2]!),
      'code',
    ),
    (
      RegExp(r'(?<![\d.])(\d{1,2})\s*[.．,，·]\s*([0-5]\d)(?![\d.])'),
      (m) => int.parse(m[1]!) * 60 + int.parse(m[2]!),
      'decimal',
    ),
  ];
  static final _arrowPresses = RegExp(
    r'(?<!左)(?:向右|右方向键?|右键|右边|右|→|方向键右|按右)[^\d左]{0,3}?(\d{1,2})\s*(?:下|次)',
  );
  static final _jump = RegExp(
    r'空降|跳伞|跳过|跳转|跳到|跳至|快进到?|指路|传送|直达|折跃|跃迁|降落|工程|认证|省流|正片|进度条|拖到|拉到|广告结束|广告完|恰饭结束|我是.{0,8}(?:君|郎|侠|喵)|不用谢|不谢|无需谢',
  );
  static const _dont =
      r'不要|不用|不必|不能|不可|不该|不许|不准|不建议|千万别|(?<![特识区分个辨鉴级类差告离])别|勿|禁止|无需|无须|没必要';
  static final _courtesy = RegExp(r'不用谢|不谢|无需谢|别谢我?|不客气');
  static final _stay = RegExp(
    '(?:$_dont)'
    r'.{0,3}(?:跳|空降|传送|指路|快进|拖|拉)|(?:不是|并非|没有?).{0,4}(?:广告|恰饭|推广|赞助|商单)',
  );
  static final _thanks = RegExp(r'感谢|谢谢|多谢|谢了|蟹蟹|thank', caseSensitive: false);
  static final _guide = RegExp(r'空降|跳伞|指路|带路|课代表|省流|工程|[君郎侠]$');
  static final _returned = RegExp(
    r'欢迎回来|安全着陆|成功着陆|空降成功|跳伞成功|降落成功|已跳过|广告结束|广告完了|恰饭结束|正片开始',
  );
  static final _notPlayback = RegExp(
    r'\d\s*(?:年|月|日|号|点|时|元|块|亿|万|千|度|岁|米|公里|斤|克|寸|倍|折|%|％|w|k|g|cm|mm)|(?:年|月|日|号)\s*\d|[¥￥$]|比分|赔率|[-+]\s*\d',
    caseSensitive: false,
  );
  static final _adWord = RegExp(
    r'广告|广子|恰饭|接广|商单|金主|甲方|赞助|硬广|软广|带货|植入|(?:接|恰|是|这|的)推广|推广(?:位|来了|时间)',
  );
  static final _adDenied = RegExp(
    r'(?:没|无|不是|不算|没有|居然没|竟然没|哪有|没接|非|拒绝|不含)(?:任何)?(?:广告|广子|恰饭|推广|赞助|商单)|以为.{0,8}(?:广告|广子|恰饭)|(?:广告|广子)(?:呢|吗|在哪|里|中|上)|是不是|可能',
  );

  static String _tidy(Object? value) => (value?.toString() ?? '')
      .replaceAll(_decoration, ' ')
      .replaceAll(_whitespace, ' ')
      .trim();

  static num _toNumber(String value) {
    if (RegExp(r'^\d+$').hasMatch(value)) return int.parse(value);
    if (value == '十') return 10;
    if (value.contains('十')) {
      final parts = value.split('十');
      final high = parts[0].isNotEmpty ? _zhDigits[parts[0]] : 1;
      final low = parts[1].isNotEmpty ? _zhDigits[parts[1]] : 0;
      return high == null || low == null ? double.nan : high * 10 + low;
    }
    if (RegExp(r'^零.$').hasMatch(value)) {
      return _zhDigits[value[1]] ?? double.nan;
    }
    return _zhDigits[value] ?? double.nan;
  }

  static bool _finite(Object? value) => value is num && value.isFinite;
  static bool _overlaps(BiliSignalRecord a, BiliSignalRecord b) =>
      math.max(a['start'] as num, b['start'] as num) <
      math.min(a['end'] as num, b['end'] as num);

  // ECMAScript Array.sort is stable, including when evidence ties.
  static List<BiliSignalRecord> _sorted(
    Iterable<BiliSignalRecord> values,
    int Function(BiliSignalRecord, BiliSignalRecord) compare,
  ) {
    final indexed = values.indexed.toList()
      ..sort((a, b) {
        final order = compare(a.$2, b.$2);
        return order != 0 ? order : a.$1.compareTo(b.$1);
      });
    return indexed.map((item) => item.$2).toList();
  }

  static int _byTime(BiliSignalRecord a, BiliSignalRecord b) =>
      (a['time'] as num).compareTo(b['time'] as num);
  static List<BiliSignalRecord> _records(Object? values) => values is List
      ? values.whereType<Map>().map(Map<String, dynamic>.from).toList()
      : <BiliSignalRecord>[];

  /// Reads a playback time regardless of what the surrounding comment means.
  static BiliSignalRecord? parseClock(Object? value) {
    final text = _tidy(value);
    for (final (pattern, seconds, kind) in _clocks) {
      final match = pattern.firstMatch(text);
      if (match == null) continue;
      final time = seconds(match);
      if (time.isFinite) {
        return {'seconds': time, 'kind': kind, 'reference': match[0]};
      }
    }
    return null;
  }

  static BiliSignalRecord? readComment(BiliSignalRecord? comment) {
    final time = comment?['time'];
    final text = _tidy(comment?['textContent']);
    if (!_finite(time) ||
        (time as num) < 0 ||
        text.isEmpty ||
        text.length > 40) {
      return null;
    }
    final read = <String, dynamic>{
      'time': time,
      'text': text,
      'adReaction': _adWord.hasMatch(text) && !_adDenied.hasMatch(text),
    };
    final thanks = _thanks.hasMatch(text);
    final presses = _arrowPresses.firstMatch(text);
    if (presses != null) {
      final wait = RegExp(r'等\s*(\d{1,2})\s*秒').firstMatch(text);
      if (thanks) {
        read['arrival'] = {'time': time};
      } else {
        read['pointer'] = {
          'time': time,
          'destination':
              time +
              int.parse(presses[1]!) * 5 +
              (wait != null ? int.parse(wait[1]!) : 0),
          'kind': 'presses',
          'cue': '方向键',
        };
      }
      return read;
    }
    final clock = parseClock(text);
    if (clock == null) {
      if ((thanks && _guide.hasMatch(text)) || _returned.hasMatch(text)) {
        read['arrival'] = {'time': time};
      }
      return read;
    }
    if (thanks && time >= (clock['seconds'] as num) - 5) {
      read['arrival'] = {'time': time, 'destination': clock['seconds']};
      return read;
    }
    if (_stay.hasMatch(text.replaceAll(_courtesy, ' '))) return read;
    final cue = _jump.firstMatch(text);
    if (thanks && cue == null) return read;
    final decimal = clock['kind'] == 'decimal';
    if ((decimal || cue == null) && _notPlayback.hasMatch(text)) return read;
    if (decimal &&
        cue == null &&
        !RegExp(r'^\D{0,2}\d{1,2}\s*[.．,，·]\s*\d{2}\D{0,2}$').hasMatch(text)) {
      return read;
    }
    read['pointer'] = {
      'time': time,
      'destination': clock['seconds'],
      'kind': clock['kind'],
      'cue': cue?[0],
    };
    return read;
  }

  static BiliSignalRecord collectSignals(Object? danmaku) {
    final pointers = <BiliSignalRecord>[];
    final arrivals = <BiliSignalRecord>[];
    final adReactions = <BiliSignalRecord>[];
    for (final comment in _records(danmaku)) {
      final read = readComment(comment);
      if (read == null) continue;
      if (read['pointer'] != null) {
        pointers.add({
          ...read['pointer'] as Map<String, dynamic>,
          'text': read['text'],
        });
      }
      if (read['arrival'] != null) {
        arrivals.add(read['arrival'] as BiliSignalRecord);
      }
      if (read['adReaction'] == true) {
        adReactions.add({'time': read['time'], 'text': read['text']});
      }
    }
    return {
      'pointers': _sorted(pointers, _byTime),
      'arrivals': _sorted(arrivals, _byTime),
      'adReactions': _sorted(adReactions, _byTime),
    };
  }

  static bool _exact(BiliSignalRecord pointer) => pointer['kind'] != 'presses';
  static num _vote(BiliSignalRecord pointer) =>
      (pointer['cue'] != null && pointer['cue'] != '' ? 2 : 1) *
      (pointer['kind'] == 'clock' || pointer['kind'] == 'code' ? 1 : 0.5);

  static BiliSignalRecord _startFromComments(List<BiliSignalRecord> comments) {
    if (comments.length < 3) {
      final late =
          comments.length == 2 &&
          comments[1]['time'] - comments[0]['time'] > limits['pairGapSeconds'];
      return {'start': comments[late ? 1 : 0]['time'], 'burst': false};
    }
    final windowSeconds = comments.length >= 6 ? 6 : 4;
    var most = 0;
    num start = comments[0]['time'] as num;
    for (var first = 0, beyond = 0; first < comments.length; first++) {
      while (beyond < comments.length &&
          comments[beyond]['time'] <= comments[first]['time'] + windowSeconds) {
        beyond++;
      }
      if (beyond - first > most) {
        most = beyond - first;
        start = comments[first]['time'] as num;
      }
    }
    if (most == 1) {
      final explicit = comments
          .where((comment) => comment['cue'] != null && comment['cue'] != '')
          .firstOrNull;
      return {'start': (explicit ?? comments[0])['time'], 'burst': false};
    }
    return {'start': start, 'burst': true};
  }

  static List<List<BiliSignalRecord>> _groupPointers(
    List<BiliSignalRecord> pointers,
    num tolerance,
  ) {
    final groups = <List<BiliSignalRecord>>[];
    for (final pointer in pointers) {
      final last = groups.lastOrNull;
      if (last != null &&
          pointer['destination'] - last.last['destination'] <= tolerance) {
        last.add(pointer);
      } else {
        groups.add([pointer]);
      }
    }
    return groups;
  }

  static List<BiliSignalRecord> pointerClusters(
    BiliSignalRecord signals,
    num duration,
  ) {
    final valid = _sorted(
      _records(signals['pointers']).where(
        (p) =>
            p['destination'] - p['time'] >= limits['minSeconds'] &&
            p['destination'] - p['time'] <= limits['maxSeconds'] &&
            p['destination'] <= duration + 2,
      ),
      (a, b) => (a['destination'] as num).compareTo(b['destination'] as num),
    );
    final groups = _groupPointers(
      valid.where(_exact).toList(),
      limits['destinationTolerance']!,
    );
    final loose = <BiliSignalRecord>[];
    for (final pointer in valid.where((p) => !_exact(p))) {
      final near = groups
          .where(
            (members) =>
                ((members[0]['destination'] as num) -
                            (pointer['destination'] as num))
                        .abs() <=
                    limits['pressTolerance']! &&
                members.any(
                  (member) =>
                      ((member['time'] as num) - (pointer['time'] as num))
                          .abs() <=
                      limits['reactionSeconds']!,
                ),
          )
          .toList();
      // Keep equal-distance destination groups in their original order.
      final indexed = near.indexed.toList()
        ..sort((a, b) {
          final left =
              ((a.$2[0]['destination'] as num) -
                      (pointer['destination'] as num))
                  .abs();
          final right =
              ((b.$2[0]['destination'] as num) -
                      (pointer['destination'] as num))
                  .abs();
          final order = left.compareTo(right);
          return order != 0 ? order : a.$1.compareTo(b.$1);
        });
      if (indexed.isNotEmpty) {
        indexed.first.$2.add(pointer);
      } else {
        loose.add(pointer);
      }
    }
    groups.addAll(_groupPointers(loose, limits['pressTolerance']! / 2));
    final result = <BiliSignalRecord>[];
    for (final members in groups) {
      final named = members.where(_exact).toList();
      final votes = <int, num>{};
      for (final pointer in named.isNotEmpty ? named : members) {
        final second = (pointer['destination'] as num).round();
        votes[second] = (votes[second] ?? 0) + _vote(pointer);
      }
      final ranked = votes.entries.toList()
        ..sort((a, b) {
          final order = b.value.compareTo(a.value);
          return order != 0 ? order : a.key.compareTo(b.key);
        });
      final end = math.min(duration, ranked[0].key);
      final usable = _sorted(
        members.where((p) => end - p['time'] >= limits['minSeconds']!),
        _byTime,
      );
      if (usable.isEmpty) continue;
      final from = _startFromComments(usable);
      final arrivals = _records(signals['arrivals'])
          .where(
            (arrival) => arrival.containsKey('destination')
                ? ((arrival['destination'] as num) - end).abs() <= 4 &&
                      arrival['time'] >= end - 5 &&
                      arrival['time'] <= end + 40
                : arrival['time'] >= end - 2 && arrival['time'] <= end + 10,
          )
          .length;
      final cued = members
          .where((p) => p['cue'] != null && p['cue'] != '')
          .toList();
      result.add({
        'start': from['start'],
        'end': end,
        'burst': from['burst'],
        'count': members.length,
        'arrivals': arrivals,
        'cues': cued.map((p) => p['cue']).toSet().toList(),
        'cueCount': cued.length,
        'references': members
            .take(6)
            .map(
              (p) => {
                'time': p['time'],
                'text': (p['text'] as String).substring(
                  0,
                  math.min(60, (p['text'] as String).length),
                ),
              },
            )
            .toList(),
      });
    }
    return result;
  }

  static const _route = '评论区|置顶|蓝链|链接|简介|下方';
  static const _goods =
      '领取|领券|领个|领张|领一|领红包|领福利|领优惠|可领|能领|去领|来领|优惠券|下单|购买|抢购|开抢|优惠|福利|红包|同款|补贴';
  static final _decisive = <RegExp>[
    RegExp('(?:$_route).{0,12}(?:$_goods)|(?:$_goods).{0,12}(?:$_route)|蓝链'),
    RegExp(
      r'领券|优惠券|优惠码|折扣码|(?:大额|专属|隐藏|无门槛)(?:的)?(?:优惠|福利|券|红包|价)|(?:直达|活动|主|分|大促).{0,6}会场|百亿补贴',
    ),
    RegExp(
      r'运费险|(?<!确)保价(?![格值])|(?:七|7)天无理由|无理由退|(?<!物)质保(?!障)|上门回收|验机报告|旗舰店|正品保障|假一赔',
    ),
    RegExp(r'抄底价|(?<!到)底价(?![值格])|原价\d|立减|满减|\d+(?:元|块)(?:就能|即可|拿下|到手|包邮)'),
    RegExp(
      r'(?:本期|本视频|这期|本节目|本集|今天的?).{0,10}(?:由|是).{0,24}(?:赞助|冠名|特约)|感谢.{0,24}(?:赞助|冠名|金主|甲方)|推广位|sponsoredby',
    ),
  ];
  static final _strong = <RegExp>[
    RegExp(
      r'置顶(?:的)?(?:链接|评论)|评论区(?:置顶|的?链接)|链接.{0,6}(?:简介|描述|评论区|下方)|(?:视频|简介|屏幕|描述|下方).{0,6}(?:链接|二维码)|(?:描述|说明)(?:中|下方|里).{0,6}链接',
    ),
    RegExp(
      r'到手|划算|实惠|包邮|秒杀|大促|抄底|以旧换新|换新补贴|薅羊毛|闭眼(?:入|冲|买)|(?:别|不要|千万别|千万不要)错过',
    ),
    RegExp(
      r'(?:有需要|需要|感兴趣|想要|心动|喜欢)的(?:朋友|小伙伴|兄弟|家人|同学|宝子|观众|粉丝|话)?们?.{0,8}(?:可以|不妨|赶紧|快|千万|直接|就|去|别)|(?:给|向|跟)(?:大家|兄弟们|各位|你们|家人们).{0,4}(?:推荐|安利|介绍|种草)|强烈推荐',
    ),
    RegExp(
      r'(?:现在|立即|赶紧|赶快|抓紧|直接|一键|快去|快来|马上).{0,6}(?:下单|入手|购买|抢购|领取|领券|下载|预约|冲|拿下|试试|体验|去看看)|(?:搜索?|搜).{0,12}(?:领|直达|会场|活动|就能|即可|口令)',
    ),
    RegExp(
      r'(?:只要|仅需|只需|不到|才)\d+(?:\.\d+)?(?:多)?(?:元|块|毛)|赞助商|由.{1,20}赞助|感谢.{1,24}(?:对|对于).{0,10}(?:本期|节目|视频|频道).{0,8}支持|sponsor|coupon|discount|promocode',
    ),
  ];
  static final _disclaimed = RegExp(
    r'(?:无|没有|不含|不是|并非|拒绝|没接|零)(?:任何)?(?:广告|赞助|推广|商单|恰饭)|(?:不是|并非|没有).{0,24}(?:赞助|冠名)|(?:不要|(?<![特识区分个辨鉴级类差告离])别|切勿|请勿|禁止|无需|不必|不能|不建议)(?!忘|错过|犹豫|再等).{0,12}(?:点击|下载|购买|下单|领取|领券|扫码)',
  );
  static String _compact(Object? text) =>
      (text?.toString() ?? '').toLowerCase().replaceAll(_whitespace, '');

  static BiliSignalRecord commercialEvidence(Object? text) {
    final value = _compact(text)
        .split(RegExp(r'[。！？!?；;，,]'))
        .where((clause) => !_disclaimed.hasMatch(clause))
        .join();
    final matched = <String>[];
    if (value.isEmpty) return {'decisive': 0, 'strong': 0, 'matched': matched};
    int count(List<RegExp> patterns) {
      var total = 0;
      for (final pattern in patterns) {
        final match = pattern.firstMatch(value);
        if (match != null) {
          matched.add(match[0]!);
          total++;
        }
      }
      return total;
    }

    return {
      'decisive': count(_decisive),
      'strong': count(_strong),
      'matched': matched,
    };
  }

  static Set<String> lineFeatures(Object? text) {
    final features = <String>{};
    final parts = (text?.toString() ?? '')
        .toLowerCase()
        .replaceAll(RegExp(r'[^一-鿿a-z0-9]+'), ' ')
        .split(' ');
    for (final part in parts) {
      if (part.isEmpty) continue;
      for (final word in RegExp(r'[a-z]{3,}').allMatches(part)) {
        features.add(word[0]!);
      }
      for (final run in part.replaceAll(RegExp(r'[a-z0-9]+'), ' ').split(' ')) {
        for (var i = 0; i + 2 <= run.length; i++) {
          features.add(run.substring(i, i + 2));
        }
      }
    }
    return features;
  }

  static final Expando<BiliSignalRecord> _decoded = Expando<BiliSignalRecord>();
  static num _number(Object? value) =>
      value is num ? value : num.tryParse(value?.toString() ?? '') ?? 0;
  static BiliSignalRecord? _decodeModel(BiliSignalRecord? model) {
    if (model == null) return null;
    final cached = _decoded[model];
    if (cached != null) return cached;
    final weights = <String, num>{};
    final rawUnit = _number(model['unit']);
    final unit = rawUnit == 0 ? 1 : rawUnit;
    final pairs = model['pairs'];
    if (pairs is Map) {
      for (final entry in pairs.entries) {
        final text = entry.value as String;
        for (var i = 0; i + 2 <= text.length; i += 2) {
          weights[text.substring(i, i + 2)] = _number(entry.key) * unit;
        }
      }
    }
    final words = model['words'];
    if (words is Map) {
      for (final entry in words.entries) {
        weights[entry.key as String] = _number(entry.value) * unit;
      }
    }
    final table = <String, dynamic>{
      'bias': _number(model['bias']),
      'weights': weights,
    };
    _decoded[model] = table;
    return table;
  }

  static num _pitchScore(
    String text,
    BiliSignalRecord evidence,
    BiliSignalRecord? table,
  ) {
    num logit = -2;
    if (table != null) {
      logit = table['bias'] as num;
      final weights = table['weights'] as Map<String, num>;
      for (final feature in lineFeatures(text)) {
        logit += weights[feature] ?? 0;
      }
    }
    return math.max(-4, math.min(4, logit)) +
        0.3 +
        ((evidence['decisive'] as int) != 0 ? 3 : 0) +
        ((evidence['strong'] as int) != 0 ? 1.5 : 0);
  }

  static List<BiliSignalRecord> scoreLines(
    Object? subtitles,
    num duration, {
    BiliSignalRecord? model,
  }) {
    final table = _decodeModel(model);
    final all = _sorted(
      _records(subtitles)
          .where(
            (line) =>
                _finite(line['from']) &&
                _finite(line['to']) &&
                line['from'] >= 0 &&
                line['to'] > line['from'] &&
                line['from'] < duration &&
                line['content'] is String,
          )
          .map(
            (line) => <String, dynamic>{
              'from': line['from'],
              'to': math.min(line['to'] as num, duration),
              'content': line['content'],
            },
          ),
      (a, b) {
        final order = (a['from'] as num).compareTo(b['from'] as num);
        return order != 0 ? order : (a['to'] as num).compareTo(b['to'] as num);
      },
    );
    return [
      for (var index = 0; index < all.length; index++)
        _scoreLine(all, index, table),
    ];
  }

  static BiliSignalRecord _scoreLine(
    List<BiliSignalRecord> all,
    int index,
    BiliSignalRecord? table,
  ) {
    final line = all[index];
    final evidence = commercialEvidence(line['content']);
    final next = index + 1 < all.length ? all[index + 1] : null;
    if (next != null && next['from'] - line['to'] <= limits['wrapSeconds']) {
      final joined = commercialEvidence(
        (line['content'] as String) + (next['content'] as String),
      );
      final alone = commercialEvidence(next['content']);
      if (joined['decisive'] > evidence['decisive'] + alone['decisive']) {
        evidence['decisive'] +=
            joined['decisive'] - evidence['decisive'] - alone['decisive'];
        final matched = evidence['matched'] as List<String>;
        // Evaluate against the pre-push list, as Array.filter does upstream.
        final additional = (joined['matched'] as List<String>)
            .where(
              (text) =>
                  !matched.contains(text) &&
                  !(alone['matched'] as List<String>).contains(text),
            )
            .toList();
        matched.addAll(additional);
      }
    }
    return {
      ...line,
      'index': index,
      ...evidence,
      'score': _pitchScore(line['content'] as String, evidence, table),
    };
  }

  static int _grow(
    List<BiliSignalRecord> lines,
    int from,
    int step,
    bool Function(BiliSignalRecord) withinLimit,
    num patience,
  ) {
    num best = 0, sum = 0;
    var edge = from;
    for (
      var i = from + step;
      i >= 0 && i < lines.length && withinLimit(lines[i]);
      i += step
    ) {
      sum += lines[i]['score'] as num;
      if (sum > best) {
        best = sum;
        edge = i;
      }
      if (sum < -patience) break;
    }
    return edge;
  }

  static List<BiliSignalRecord> commercialBlocks(List<BiliSignalRecord> lines) {
    final groups = <List<BiliSignalRecord>>[];
    for (final anchor in lines.where(
      (line) => line['decisive'] + line['strong'] > 0,
    )) {
      final group = groups.lastOrNull;
      if (group != null &&
          anchor['from'] - group.last['to'] <= limits['anchorGapSeconds']) {
        group.add(anchor);
      } else {
        groups.add([anchor]);
      }
    }
    final blocks = <BiliSignalRecord>[];
    for (final group in groups) {
      final decisive = group.fold<int>(
        0,
        (total, line) => total + (line['decisive'] as int),
      );
      if (decisive == 0) continue;
      final first = group.first, last = group.last;
      blocks.add({
        'first': _grow(
          lines,
          first['index'] as int,
          -1,
          (line) => first['from'] - line['from'] <= limits['growBackSeconds'],
          8,
        ),
        'last': _grow(
          lines,
          last['index'] as int,
          1,
          (line) => line['to'] - last['to'] <= limits['growForwardSeconds'],
          4,
        ),
        'decisive': decisive,
        'strong': group.fold<int>(
          0,
          (total, line) => total + (line['strong'] as int),
        ),
        'lastAnchorEnd': last['to'],
        'anchors': group.length,
        'matched': group
            .expand((line) => line['matched'] as List<String>)
            .toSet()
            .toList(),
      });
    }
    final sorted = _sorted(
      blocks,
      (a, b) => (a['first'] as int).compareTo(b['first'] as int),
    );
    final merged = <BiliSignalRecord>[];
    for (final block in sorted) {
      final previous = merged.lastOrNull;
      if (previous != null && block['first'] <= previous['last'] + 1) {
        previous['last'] = math.max(
          previous['last'] as int,
          block['last'] as int,
        );
        previous['decisive'] += block['decisive'];
        previous['strong'] += block['strong'];
        previous['anchors'] += block['anchors'];
        previous['lastAnchorEnd'] = math.max(
          previous['lastAnchorEnd'] as num,
          block['lastAnchorEnd'] as num,
        );
        previous['matched'] = {
          ...previous['matched'] as List<String>,
          ...block['matched'] as List<String>,
        }.toList();
      } else {
        merged.add({...block});
      }
    }
    return merged;
  }

  static int _lineIndexAt(num time, List<BiliSignalRecord> lines) =>
      lines.indexWhere(
        (line) => line['from'] <= time + 0.3 && line['to'] > time,
      );

  static BiliSignalRecord _proposedStart(
    BiliSignalRecord cluster,
    List<BiliSignalRecord> lines,
    BiliSignalRecord signals,
  ) {
    final lead = _records(signals['adReactions'])
        .where(
          (reaction) =>
              reaction['time'] < cluster['start'] &&
              reaction['time'] >=
                  cluster['start'] - limits['reactionLeadSeconds'],
        )
        .firstOrNull;
    final time = (lead ?? cluster)['time'] ?? cluster['start'];
    final at = _lineIndexAt(time as num, lines);
    if (at < 0 || (lead == null && cluster['burst'] == true)) {
      return {'time': time, 'kind': 'time-instruction'};
    }
    return {'time': lines[at]['from'], 'kind': 'subtitle-at-time-instruction'};
  }

  static List<BiliSignalRecord> _pointerProposals(
    BiliSignalRecord signals,
    List<BiliSignalRecord> lines,
    num duration,
  ) {
    final proposals = <BiliSignalRecord>[];
    for (final cluster in pointerClusters(signals, duration)) {
      final from = _proposedStart(cluster, lines, signals);
      final start = from['time'] as num, end = cluster['end'] as num;
      if (end - start < limits['minSeconds']!) continue;
      final body = lines
          .where((line) => line['from'] < end && line['to'] > start)
          .toList();
      final decisive = body.fold<int>(
        0,
        (total, line) => total + (line['decisive'] as int),
      );
      final strong = body.fold<int>(
        0,
        (total, line) => total + (line['strong'] as int),
      );
      final adReactions = _records(signals['adReactions'])
          .where(
            (reaction) =>
                reaction['time'] >= cluster['start'] - 3 &&
                reaction['time'] <=
                    math.min(
                      end + 5,
                      (cluster['start'] as num) + limits['reactionSeconds']!,
                    ),
          )
          .map((reaction) => reaction['text'])
          .toSet()
          .length;
      final support =
          ((cluster['cueCount'] as int) > 0 ? 2 : 0) +
          math.min(3, (cluster['count'] as int) - 1) +
          math.min(2, cluster['arrivals'] as int) +
          math.min(2, adReactions) +
          math.min(3, decisive) +
          (strong >= 2 ? 1 : 0);
      if (cluster['start'] < limits['introSeconds'] &&
          adReactions + decisive == 0) {
        continue;
      }
      final opening = cluster['start'] < limits['openingSeconds'];
      if (opening && end - start > limits['openingMaxSeconds']!) continue;
      final transcriptSilent =
          body.length >= 2 && decisive + strong == 0 && adReactions == 0;
      final supported =
          support >= (transcriptSilent ? 4 : 3) ||
          (cluster['count'] >= 3 && !opening);
      final unverifiable = cluster['cueCount'] > 0 && body.isEmpty && !opening;
      if (!supported && !unverifiable) continue;
      final corroborated =
          cluster['arrivals'] > 0 ||
          adReactions > 0 ||
          decisive > 0 ||
          cluster['count'] >= 2;
      final auto =
          cluster['cueCount'] > 0 &&
          corroborated &&
          support >= 3 &&
          !transcriptSilent &&
          !opening;
      proposals.add({
        'start': start,
        'end': end,
        'source': 'danmaku-time',
        'requiresConfirmation': !auto,
        'confidence': auto ? 'high' : 'low',
        'reason': cluster['cueCount'] > 0
            ? 'explicit-danmaku-skip'
            : 'corroborated-time-reference',
        'matchedKeywords': [
          ...cluster['cues'] as List,
          if (adReactions > 0) '广告',
        ],
        'support': support,
        'referenceCount': cluster['count'],
        'explicitCount': cluster['cueCount'],
        'arrivalCount': cluster['arrivals'],
        'adReactionCount': adReactions,
        'earlyAdEvidence': cluster['start'] < limits['introSeconds'],
        'boundaryEvidence': {
          'start': {
            'kind': from['kind'],
            'time': start,
            'commentTime': cluster['start'],
          },
          'end': {'kind': 'danmaku-destination', 'time': end},
          'timeReferences': cluster['references'],
        },
      });
    }
    if (proposals.length > limits['breaksPerVideo']!) {
      for (final proposal in proposals) {
        if (proposal['referenceCount'] < 2 && proposal['arrivalCount'] == 0) {
          proposal['requiresConfirmation'] = true;
          proposal['confidence'] = 'low';
        }
      }
    }
    return proposals;
  }

  static List<BiliSignalRecord> _blockProposals(
    BiliSignalRecord signals,
    List<BiliSignalRecord> lines,
    num duration,
  ) {
    final proposals = <BiliSignalRecord>[];
    for (final block in commercialBlocks(lines)) {
      final start = lines[block['first'] as int]['from'] as num;
      num end = lines[block['last'] as int]['to'] as num;
      var endKind = 'last-pitch-line';
      final arrivals = _records(signals['arrivals'])
          .where(
            (arrival) =>
                arrival['time'] >= block['lastAnchorEnd'] - 2 &&
                arrival['time'] <= end + 12,
          )
          .toList();
      final burst = arrivals
          .where(
            (arrival) =>
                arrivals
                    .where(
                      (other) =>
                          other['time'] >= arrival['time'] &&
                          other['time'] <= arrival['time'] + 5,
                    )
                    .length >=
                2,
          )
          .firstOrNull;
      if (burst != null) {
        final target = (burst['time'] as num) - 0.5;
        final line = _sorted(
          lines.where(
            (candidate) =>
                candidate['to'] >= block['lastAnchorEnd'] - 0.5 &&
                ((candidate['to'] as num) - target).abs() <= 3,
          ),
          (a, b) => ((a['to'] as num) - target).abs().compareTo(
            ((b['to'] as num) - target).abs(),
          ),
        ).firstOrNull;
        if (line != null) {
          end = line['to'] as num;
          endKind = 'danmaku-arrival';
        }
      }
      end = math.min(end, duration);
      final around = lines
          .sublist(block['first'] as int, (block['last'] as int) + 1)
          .where((line) => line['decisive'] + line['strong'] == 0)
          .fold<num>(0, (total, line) => total + (line['score'] as num));
      if (block['anchors'] < 2 && around < limits['creditBodyScore']!) continue;
      final dense =
          block['decisive'] >= 2 || block['decisive'] + block['strong'] >= 3;
      final signOff = duration - end <= limits['signOffSeconds']!;
      if (end - start < limits['minBlockSeconds']! &&
          !((dense || signOff) && end - start >= 3)) {
        continue;
      }
      proposals.add({
        'start': start,
        'end': end,
        'source': 'subtitles',
        'requiresConfirmation': true,
        'confidence': 'low',
        'reason': 'commercial-subtitle-block',
        'matchedKeywords': (block['matched'] as List).take(24).toList(),
        'support': block['decisive'] * 2 + block['strong'],
        'decisiveCount': block['decisive'],
        'strongCount': block['strong'],
        'boundaryEvidence': {
          'start': {'kind': 'first-pitch-line', 'time': start},
          'end': {'kind': endKind, 'time': end},
        },
      });
    }
    return proposals;
  }

  static List<BiliSignalRecord> detect(
    BiliSignalRecord? input, {
    BiliSignalRecord? model,
  }) {
    if (input == null ||
        !_finite(input['duration']) ||
        input['duration'] <= 0) {
      return [];
    }
    final duration = input['duration'] as num;
    final signals = collectSignals(input['danmaku']);
    final lines = scoreLines(input['subtitles'], duration, model: model);
    int witnesses(BiliSignalRecord proposal) =>
        (proposal['referenceCount'] as int) + (proposal['arrivalCount'] as int);
    final pointers = _sorted(_pointerProposals(signals, lines, duration), (
      a,
      b,
    ) {
      final confirmation = (a['requiresConfirmation'] == true ? 1 : 0)
          .compareTo(b['requiresConfirmation'] == true ? 1 : 0);
      if (confirmation != 0) return confirmation;
      final support = (b['support'] as num).compareTo(a['support'] as num);
      return support != 0 ? support : witnesses(b).compareTo(witnesses(a));
    });
    final blocks = _sorted(
      _blockProposals(signals, lines, duration),
      (a, b) => (b['support'] as num).compareTo(a['support'] as num),
    );
    final accepted = <BiliSignalRecord>[];
    for (final proposal in pointers) {
      if (!accepted.any((other) => _overlaps(other, proposal))) {
        accepted.add(proposal);
      }
    }
    for (final block in blocks) {
      final pointer = accepted
          .where((other) => _overlaps(other, block))
          .firstOrNull;
      if (pointer == null) {
        accepted.add(block);
        continue;
      }
      if (pointer['source'] != 'danmaku-time') continue;
      pointer['matchedKeywords'] = {
        ...pointer['matchedKeywords'] as List,
        ...block['matchedKeywords'] as List,
      }.take(24).toList();
    }
    return _sorted(accepted, (a, b) {
      final start = (a['start'] as num).compareTo(b['start'] as num);
      return start != 0 ? start : (a['end'] as num).compareTo(b['end'] as num);
    });
  }
}
