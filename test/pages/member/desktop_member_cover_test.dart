import 'package:ex_piliplus/models/member/info.dart';
import 'package:ex_piliplus/models_new/space/space/images.dart';
import 'package:ex_piliplus/pages/member/widget/desktop_member_hero.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('legacy web cover URLs can be relative CDN paths', () {
    expect(
      MemberInfoModel.fromJson({'top_photo': 'bfs/space/cover.png'}).topPhoto,
      'https://i0.hdslb.com/bfs/space/cover.png',
    );
  });
  test('web space prioritizes the wide artwork over theme and app covers', () {
    final json = <String, dynamic>{
      'mid': 125,
      'top_photo': 'old',
      'theme': {'toutu': 'theme'},
      'top_photo_v2': {
        'sid': 1,
        'l_200h_img': '//i0.hdslb.com/bfs/space/new.png',
        'l_img': 'mobile',
      },
    };
    final url = MemberInfoModel.fromJson(json).topPhoto;
    expect(desktopMemberCoverSources(null, Brightness.dark, topPhoto: url), [
      'https://i0.hdslb.com/bfs/space/new.png@3840w_400h_1c_100q.webp',
      'https://i0.hdslb.com/bfs/space/new.png',
    ]);
    json['top_photo_v2'].remove('l_200h_img');
    expect(webSpaceCover(json), endsWith('fresh_space_toutu_spring.png'));
    json['top_photo_v2']['sid'] = 999;
    expect(webSpaceCover(json), 'mobile');
    json.remove('top_photo_v2');
    expect(webSpaceCover(json), 'theme');
  });

  test('malformed artwork does not erase later decorations', () {
    final images = SpaceImages.fromJson({
      'collection_top_simple': {
        'top': {
          'result': [
            <String, dynamic>{},
            {
              'item': {
                'image': {'default_image': 'https://example.org/first.jpg'},
              },
            },
            {'cover': 'https://example.org/second.jpg'},
          ],
        },
      },
    });
    expect(desktopMemberCoverSources(images, Brightness.light), [
      'https://example.org/first.jpg',
      'https://example.org/second.jpg',
    ]);
  });
  test('desktop web headers differ even when app wallpaper is shared', () {
    final images = SpaceImages(imgUrl: 'https://example.org/shared.jpg');
    for (final id in [125, 456]) {
      final url = 'https://example.org/bfs/space/$id.jpg';
      expect(
        desktopMemberCoverSources(images, Brightness.dark, topPhoto: url),
        [url, images.imgUrl],
      );
    }
    expect(
      desktopMemberCoverSources(
        images,
        Brightness.light,
        topPhoto: 'https://example.org/space/12.png',
      ).first,
      'https://example.org/space/12.png',
    );
  });

  test('desktop space uses original without thumbnail compression', () {
    final images = SpaceImages.fromJson({
      'collection_top_simple': {
        'top': {
          'result': [
            {
              'cover': 'http://example.org/full.png?version=2',
              'item': {
                'image': {'default_image': 'https://example.org/preview.jpg'},
              },
            },
          ],
        },
      },
      'night_imgurl': 'https://example.org/night.jpg',
      'imgUrl': 'https://example.org/day.jpg',
    });
    expect(
      desktopMemberCoverSources(
        images,
        Brightness.dark,
        topPhoto: 'https://example.org/space/1.png',
      ),
      [
        'https://example.org/space/1.png',
        'https://example.org/full.png?version=2',
        'https://example.org/preview.jpg',
        'https://example.org/night.jpg',
        'https://example.org/day.jpg',
      ],
    );
  });
  test('desktop space handles missing and duplicate covers', () {
    expect(desktopMemberCoverSources(null, Brightness.light), isEmpty);
    final images = SpaceImages(
      imgUrl: 'https://example.org/a',
      nightImgurl: 'http://example.org/a',
    );
    expect(desktopMemberCoverSources(images, Brightness.dark), [
      'https://example.org/a',
    ]);
  });
}
