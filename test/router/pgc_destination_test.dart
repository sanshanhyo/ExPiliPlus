import 'package:ex_piliplus/router/pgc_destination.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('poster links can identify a work without requesting playback', () {
    expect(
      PgcDestination.poster('https://www.bilibili.com/bangumi/play/ep884?x=9')
          ?.epId,
      884,
    );
    expect(PgcDestination.poster('bilibili://pgc/season/ep/812')?.epId, 812);
    expect(
      PgcDestination.poster('//www.bilibili.com/bangumi/play/ss475')?.seasonId,
      475,
    );
    expect(PgcDestination.poster('https://example.org/video/av123'), isNull);
  });
  test(
    'mobile discovery accepts a season or a poster identified by episode',
    () {
      expect(
        PgcDestination.browse(mobile: true, seasonId: '456'),
        '/pgcDetail?seasonId=456',
      );
      expect(
        PgcDestination.browse(mobile: true, epId: 123),
        '/pgcDetail?epId=123',
      );
      expect(
        PgcDestination.browse(mobile: true, seasonId: 'bad', epId: 123),
        '/pgcDetail?epId=123',
      );
      expect(
        PgcDestination.browse(mobile: true, seasonId: 0, epId: -1),
        isNull,
      );
    },
  );

  test('desktop poster clicks keep their existing playback path', () {
    expect(PgcDestination.browse(mobile: false, seasonId: 456), isNull);
    expect(PgcDestination.browse(mobile: false, epId: 123), isNull);
  });

  test('only a plain season link previews the work before playback', () {
    expect(PgcDestination.isSeasonPreview(isSeason: true), isTrue);
    expect(PgcDestination.isSeasonPreview(isSeason: false), isFalse);
    expect(
      PgcDestination.isSeasonPreview(isSeason: true, progress: 0),
      isFalse,
    );
    expect(
      PgcDestination.isSeasonPreview(isSeason: true, progress: 1200),
      isFalse,
    );
    expect(
      PgcDestination.isSeasonPreview(isSeason: true, viewLater: true),
      isFalse,
    );
    expect(PgcDestination.isSeasonPreview(isSeason: true, off: true), isFalse);
  });
}
