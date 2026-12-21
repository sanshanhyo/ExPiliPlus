import 'package:ex_piliplus/pages/pgc/widgets/desktop_pgc_hero.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'spotlight prefers original landscape cover and keeps account state',
    () {
      final info = PgcSpotlight.fromJson({
        'bkg_cover': '//i0.hdslb.com/banner.jpg',
        'episodes': [
          {'cover': 'http://i0.hdslb.com/still.jpg'},
        ],
        'user_status': {'login': 1, 'follow': 1},
        'rating': {'score': 9.4},
        'styles': ['动作', '冒险', '科幻'],
      });
      expect(info.image, 'https://i0.hdslb.com/banner.jpg');
      expect(info.followed, isTrue);
      expect(info.loggedIn, isTrue);
      expect(info.tags, ['★ 9.4', '动作', '冒险']);
    },
  );
  test('spotlight falls back to episode art then poster layout', () {
    expect(
      PgcSpotlight.fromJson({
        'bkg_cover': '',
        'episodes': [
          {},
          {'cover': 'http://i0.hdslb.com/still.jpg'},
        ],
      }).image,
      'https://i0.hdslb.com/still.jpg',
    );
    expect(
      PgcSpotlight.fromJson({'cover': 'https://i0.hdslb.com/portrait.jpg'})
          .image,
      isNull,
    );
  });
}
