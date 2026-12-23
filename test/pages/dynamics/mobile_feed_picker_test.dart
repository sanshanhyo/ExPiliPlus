import 'package:ex_piliplus/models/dynamics/up.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/mobile_feed_header.dart';
import 'package:ex_piliplus/models/dynamics/result.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/feed_picker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'compact header keeps its height and named avatars match original grid',
    () {
      expect(MobileFeedHeader.heightFor(false), 54);
      expect(MobileFeedHeader.extentFor(false), 47);
      expect(MobileFeedHeader.heightFor(true), 76);
      expect(MobileFeedHeader.extentFor(true), 70);
    },
  );

  test('header deduplicates live authors without losing the feed order', () {
    final data = FollowUpModel.fromUpList(null)
      ..upList = [UpItem(mid: 1), UpItem(mid: 2)]
      ..liveUsers = LiveUsers(
        items: [
          LiveUserItem.fromJson({'mid': 2}),
          LiveUserItem.fromJson({'mid': 3}),
        ],
      );
    expect(feedHeaderAuthors(data, includeLive: true).map((item) => item.mid), [
      2,
      3,
      1,
    ]);
    expect(
      feedHeaderAuthors(data, includeLive: false).map((item) => item.mid),
      [1, 2],
    );
  });

  test('feed search includes text and an attached video title', () {
    final item = DynamicItemModel.fromJson({});
    item.modules.moduleDynamic = ModuleDynamicModel.fromJson({
      'desc': {'text': '旅行日记'},
      'major': {
        'type': 'MAJOR_TYPE_ARCHIVE',
        'archive': {'title': '漫步东京'},
      },
    });
    expect(feedExcerpt(item), '旅行日记 漫步东京');
  });
  test('feed search tolerates a deleted post without modules', () {
    expect(feedExcerpt(DynamicItemModel.fromJson({})), isEmpty);
  });
}
