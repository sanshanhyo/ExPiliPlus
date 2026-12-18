import 'dart:collection';

import 'package:ex_piliplus/common/widgets/pendant_avatar.dart';
import 'package:ex_piliplus/common/widgets/text_more/text_more.dart';
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:ex_piliplus/grpc/reply.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:ex_piliplus/pages/video/reply_reply/tree.dart';
import 'package:ex_piliplus/utils/global_data.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

class _MemoryBox implements Box<dynamic> {
  final Map<dynamic, dynamic> _values = {};

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      _values.containsKey(key) ? _values[key] : defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async {
    _values[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ReplyInfo _reply({String name = '', int mid = 0, String message = ''}) =>
    ReplyInfo(
      mid: Int64(mid),
      member: Member(name: name),
      content: Content(message: message),
    );

void main() {
  setUpAll(() {
    GStorage.setting = _MemoryBox();
    GStorage.localCache = _MemoryBox();
  });

  setUp(() {
    ReplyGrpc.replyUsernameFilterList = '';
    ReplyGrpc.replyUidLengthLimit = 0;
    ReplyGrpc.replyMinLevel = 0;
    ReplyGrpc.enableFilter = false;
    ReplyGrpc.antiGoodsReply = false;
    ReplyGrpc.blockAtOnlyReply = false;
    ReplyGrpc.blockReplyAtCount = null;
    GlobalData().blackMids.clear();
  });

  test('author filtering is disabled by default', () {
    expect(ReplyGrpc.needRemoveGrpc(_reply(name: '12345', mid: 12345)), false);
    expect(
      ReplyGrpc.needRemoveGrpc(ReplyInfo(member: Member(level: Int64.ZERO))),
      false,
    );
  });

  test('minimum level filters strictly below the selected level', () {
    for (var minimum = 1; minimum <= 6; minimum++) {
      ReplyGrpc.replyMinLevel = minimum;
      for (var level = 0; level <= 6; level++) {
        final reply = ReplyInfo(member: Member(level: Int64(level)));
        expect(
          ReplyGrpc.needRemoveGrpc(reply),
          level < minimum,
          reason: 'level $level with minimum $minimum',
        );
        expect(
          ReplyGrpc.needRemoveGrpc(ReplyInfo.fromBuffer(reply.writeToBuffer())),
          level < minimum,
        );
      }
    }
  });

  test('unknown levels stay visible and memberV2 is a fallback', () {
    ReplyGrpc.replyMinLevel = 3;
    expect(ReplyGrpc.needRemoveGrpc(ReplyInfo()), false);
    expect(ReplyGrpc.needRemoveGrpc(ReplyInfo(member: Member())), false);
    expect(
      ReplyGrpc.needRemoveGrpc(ReplyInfo(member: Member(level: Int64(-1)))),
      false,
    );
    expect(
      ReplyGrpc.needRemoveGrpc(
        ReplyInfo(
          memberV2: MemberV2(basic: MemberV2_Basic(level: Int64(2))),
        ),
      ),
      true,
    );
    expect(
      ReplyGrpc.needRemoveGrpc(
        ReplyInfo(
          memberV2: MemberV2(basic: MemberV2_Basic(level: Int64.ZERO)),
        ),
      ),
      true,
    );
    expect(
      ReplyGrpc.needRemoveGrpc(
        ReplyInfo(
          member: Member(level: Int64(3)),
          memberV2: MemberV2(basic: MemberV2_Basic(level: Int64(2))),
        ),
      ),
      false,
    );
  });

  test('minimum level changes immediately and preserves other filters', () {
    final reply = ReplyInfo(member: Member(level: Int64.ONE));
    ReplyGrpc.replyMinLevel = 3;
    expect(ReplyGrpc.needRemoveGrpc(reply), true);
    ReplyGrpc.replyMinLevel = 1;
    expect(ReplyGrpc.needRemoveGrpc(reply), false);
    ReplyGrpc.replyMinLevel = 0;
    expect(ReplyGrpc.needRemoveGrpc(reply), false);
    ReplyGrpc.replyUsernameFilterList = 'blocked';
    expect(ReplyGrpc.needRemoveGrpc(_reply(name: 'blocked user')), true);
  });

  test('username terms match literal substrings of the author name', () {
    ReplyGrpc.replyUsernameFilterList = ' | 4 |other|';

    expect(ReplyGrpc.needRemoveGrpc(_reply(name: '12345')), true);
    expect(ReplyGrpc.needRemoveGrpc(_reply(name: 'another-user')), true);
    expect(ReplyGrpc.needRemoveGrpc(_reply(name: 'anOTHER-user')), true);
    expect(ReplyGrpc.needRemoveGrpc(_reply(name: '1235', message: '4')), false);
    expect(ReplyGrpc.needRemoveGrpc(_reply()), false);
  });

  test('username punctuation has no regular expression behavior', () {
    ReplyGrpc.replyUsernameFilterList = 'a.b|[';

    expect(ReplyGrpc.needRemoveGrpc(_reply(name: 'user-a.b')), true);
    expect(ReplyGrpc.needRemoveGrpc(_reply(name: 'user-axb')), false);
    expect(ReplyGrpc.needRemoveGrpc(_reply(name: 'user[123]')), true);
  });

  test(
    'editing and clearing username terms takes effect immediately',
    () {
      ReplyGrpc.replyUsernameFilterList = '4';
      final reply = _reply(name: '12345');
      expect(ReplyGrpc.needRemoveGrpc(reply), true);

      ReplyGrpc.replyUsernameFilterList = '6';
      expect(ReplyGrpc.needRemoveGrpc(reply), false);
      ReplyGrpc.replyUsernameFilterList = '';
      expect(ReplyGrpc.needRemoveGrpc(reply), false);
      ReplyGrpc.replyUsernameFilterList = ' | \n | ';
      expect(ReplyGrpc.needRemoveGrpc(reply), false);
    },
  );

  test(
    'legacy disabled flag does not suppress configured username terms',
    () async {
      await GStorage.setting.put(SettingBoxKey.replyUsernameFilter, false);
      ReplyGrpc.replyUsernameFilterList = 'blocked';

      expect(ReplyGrpc.needRemoveGrpc(_reply(name: 'Blocked user')), true);
      expect(GStorage.setting.get(SettingBoxKey.replyUsernameFilter), false);

      ReplyGrpc.replyUsernameFilterList = '';
      expect(ReplyGrpc.needRemoveGrpc(_reply(name: 'Blocked user')), false);
    },
  );

  test('clearing username terms keeps UID filtering active', () {
    ReplyGrpc.replyUsernameFilterList = '4';
    ReplyGrpc.replyUidLengthLimit = 5;
    expect(ReplyGrpc.needRemoveGrpc(_reply(name: '12345', mid: 12345)), true);

    ReplyGrpc.replyUsernameFilterList = ' | \n | ';
    expect(ReplyGrpc.needRemoveGrpc(_reply(name: '12345', mid: 12345)), false);
    expect(ReplyGrpc.needRemoveGrpc(_reply(name: '12345', mid: 123456)), true);
  });

  test('UID filtering removes only IDs strictly longer than the limit', () {
    ReplyGrpc.replyUidLengthLimit = 5;

    expect(ReplyGrpc.needRemoveGrpc(_reply(mid: 1234)), false);
    expect(ReplyGrpc.needRemoveGrpc(_reply(mid: 12345)), false);
    expect(ReplyGrpc.needRemoveGrpc(_reply(mid: 123456)), true);
    expect(
      ReplyGrpc.needRemoveGrpc(ReplyInfo(mid: Int64.MAX_VALUE)),
      true,
    );
    ReplyGrpc.replyUidLengthLimit = 0;
    expect(ReplyGrpc.needRemoveGrpc(_reply(mid: 123456)), false);
  });

  test('missing and nonpositive UIDs stay visible', () {
    ReplyGrpc.replyUidLengthLimit = 1;

    expect(ReplyGrpc.needRemoveGrpc(_reply()), false);
    expect(ReplyGrpc.needRemoveGrpc(_reply(mid: -12345)), false);
  });

  test('author fields fall back to member and memberV2 when needed', () {
    ReplyGrpc.replyUsernameFilterList = '4';
    expect(
      ReplyGrpc.needRemoveGrpc(
        ReplyInfo(
          memberV2: MemberV2(basic: MemberV2_Basic(name: '12345')),
        ),
      ),
      true,
    );

    ReplyGrpc.replyUsernameFilterList = '';
    ReplyGrpc.replyUidLengthLimit = 4;
    expect(
      ReplyGrpc.needRemoveGrpc(ReplyInfo(member: Member(mid: Int64(12345)))),
      true,
    );
    expect(
      ReplyGrpc.needRemoveGrpc(
        ReplyInfo(
          memberV2: MemberV2(basic: MemberV2_Basic(mid: Int64(12345))),
        ),
      ),
      true,
    );
    expect(
      ReplyGrpc.needRemoveGrpc(
        ReplyInfo(
          mid: Int64(1234),
          member: Member(mid: Int64(12345)),
        ),
      ),
      false,
    );
  });

  test('existing keyword and blocked UID filters still apply', () {
    ReplyGrpc.replyRegExp = RegExp('keyword', caseSensitive: false);
    ReplyGrpc.enableFilter = true;
    GlobalData().blackMids.add(1234);

    expect(ReplyGrpc.needRemoveGrpc(_reply(message: 'KEYWORD')), true);
    expect(ReplyGrpc.needRemoveGrpc(_reply(mid: 1234)), true);
    expect(ReplyGrpc.needRemoveGrpc(_reply(name: 'visible', mid: 1235)), false);
  });

  testWidgets('directly rendered blocked root hides its entire comment', (
    tester,
  ) async {
    ReplyGrpc.replyUsernameFilterList = '4';
    await tester.pumpWidget(
      ReplyItemGrpc(
        replyItem: _reply(name: '12345', message: 'blocked root body'),
        replyLevel: 2,
      ),
    );

    expect(find.text('12345'), findsNothing);
    expect(find.text('blocked root body'), findsNothing);
    expect(find.byType(SizedBox), findsOneWidget);
  });

  testWidgets('tree keeps descendants with an anonymous blocked placeholder', (
    tester,
  ) async {
    ReplyGrpc.replyUsernameFilterList = '4';
    final blocked = _reply(name: '12345', message: 'blocked parent body')
      ..id = Int64(2)
      ..parent = Int64.ONE
      ..dialog = Int64(2);
    final descendant = _reply(name: 'visible descendant')
      ..id = Int64(3)
      ..parent = Int64(2)
      ..dialog = Int64(2);
    final tree = ReplyTree.build(
      data: [descendant],
      seen: HashSet.of([descendant.id]),
      rootId: Int64.ONE,
      removed: {blocked.id: blocked},
    );
    expect(tree.map((node) => node.reply.id), [blocked.id, descendant.id]);
    expect(tree.first.reason, ReasonType.blocked);
    expect(tree.last.parent, same(tree.first));

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ReplyItemGrpc(
            replyItem: tree.first.reply,
            replyLevel: 2,
            reason: tree.first.reason,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('12345'), findsNothing);
    expect(find.text('blocked parent body'), findsNothing);
    expect(find.byType(PendantAvatar), findsNothing);
    expect(tester.widget<TextMore>(find.byType(TextMore)).data, '已屏蔽');
    expect(tester.takeException(), isNull);
  });
}
