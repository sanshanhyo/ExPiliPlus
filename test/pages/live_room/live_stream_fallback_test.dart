import 'package:ex_piliplus/models_new/live/live_room_play_info/playurl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, dynamic> codec(String base, List<String> hosts) => {
    'current_qn': 80,
    'accept_qn': [80],
    'base_url': base,
    'url_info': [
      for (final host in hosts) {'host': host, 'extra': ''},
    ],
  };
  Playurl payload({required bool valid}) => Playurl.fromJson({
    'stream': [
      {'format': []},
      {
        'format': [
          {'codec': []},
          {
            'codec': [
              codec('/a', []),
              codec('', ['https://one.example']),
              if (valid) codec('/b', ['', 'https://two.example']),
            ],
          },
        ],
      },
    ],
  });
  test('partial live response skips empty protocols, codecs and CDN hosts', () {
    final stream = payload(valid: true).stream.single;
    final selected = stream.format.single.codec.single;
    expect(selected.urlInfo.single.host, 'https://two.example');
  });
  test('unplayable live response has no selectable stream', () {
    expect(payload(valid: false).stream, isEmpty);
  });
}
