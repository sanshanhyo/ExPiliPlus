import 'dart:async';

import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show CursorReply, MainListReply, ReplyInfo, SubjectControl;
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/model_hot_video_item.dart';
import 'package:ex_piliplus/models/user/info.dart';
import 'package:ex_piliplus/pages/video/related/desktop_list.dart';
import 'package:ex_piliplus/pages/video/reply/controller.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/desktop_reply_composer.dart';
import 'package:ex_piliplus/pages/video/widgets/desktop_playback_sidebar.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _MemoryBox<T> implements Box<T> {
  @override
  T? get(dynamic key, {T? defaultValue}) => defaultValue;

  @override
  Future<void> put(dynamic key, T value) async {}

  @override
  Map<dynamic, T> toMap() => {};

  @override
  Stream<BoxEvent> watch({dynamic key}) => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DelayedVideoReplies extends VideoReplyController {
  _DelayedVideoReplies() : super(heroTag: 'desktop-test') {
    openDesktopThread = (_, _) {};
  }

  int videoOid = 10;
  final requests =
      <({int oid, Completer<LoadingState<MainListReply>> request})>[];

  @override
  int get oid => videoOid;

  @override
  Future<LoadingState<MainListReply>> customGetData() {
    final request = Completer<LoadingState<MainListReply>>();
    requests.add((oid: oid, request: request));
    return request.future;
  }

  static Success<MainListReply> response(int oid) => Success(
    MainListReply(
      replies: [ReplyInfo(id: Int64(oid), oid: Int64(oid))],
      cursor: CursorReply(isEnd: true),
      subjectControl: SubjectControl(count: Int64(1)),
    ),
  );
}

Widget _app(Widget child) => GetMaterialApp(
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(
    body: MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: 280, child: child),
      ),
    ),
  ),
);

void main() {
  setUpAll(() {
    GStorage.setting = _MemoryBox();
    GStorage.localCache = _MemoryBox();
    GStorage.userInfo = _MemoryBox<UserInfoData>();
    Accounts.account = _MemoryBox<LoginAccount>();
  });

  testWidgets('tabs and close stay independently reachable at 280dp', (
    tester,
  ) async {
    final selected = <int>[];
    var closes = 0;
    await tester.pumpWidget(
      _app(
        DesktopPlaybackSidebarHeader(
          labels: const ['Related videos', 'Comments 2457', 'Playlist'],
          selectedIndex: 1,
          onSelected: selected.add,
          onClose: () => closes++,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Playlist'));
    await tester.tap(find.byIcon(Icons.close));
    expect(selected, [2]);
    expect(closes, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'quick comment preserves a rejected draft and suppresses a second send',
    (tester) async {
      final attempts = <String>[];
      final outcome = Completer<bool>();
      var openEditor = 0;
      await tester.pumpWidget(
        _app(
          DesktopReplyComposer(
            onSend: (text) {
              attempts.add(text);
              return outcome.future;
            },
            onOpenEditor: () => openEditor++,
          ),
        ),
      );
      final input = find.byType(TextField);
      await tester.enterText(input, '  chronological comment ');
      await tester.pump();
      final send = find.byIcon(Icons.send_outlined);
      await tester.tap(send);
      await tester.pump();
      expect(attempts, ['chronological comment']);
      final field = tester.widget<TextField>(input);
      expect(field.readOnly, isTrue);
      expect(field.decoration?.filled, isFalse);
      expect(field.decoration?.focusedBorder, InputBorder.none);
      expect(field.textAlignVertical, TextAlignVertical.center);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      expect(attempts, hasLength(1));

      outcome.complete(false);
      await tester.pump();
      expect(
        tester.widget<TextField>(input).controller!.text,
        '  chronological comment ',
      );
      await tester.tap(find.byIcon(Icons.open_in_full));
      expect(openEditor, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('quick comment clears the draft after a successful post', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        DesktopReplyComposer(onSend: (_) async => true, onOpenEditor: () {}),
      ),
    );
    final input = find.byType(TextField);
    await tester.enterText(input, 'temporary draft');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_outlined));
    await tester.pump();
    expect(tester.widget<TextField>(input).controller!.text, isEmpty);
  });

  testWidgets('comment avatar opens the account picker without sending', (
    tester,
  ) async {
    final attempts = <String>[];
    await tester.pumpWidget(
      _app(
        DesktopReplyComposer(
          onOpenEditor: () {},
          onSend: (text) async {
            attempts.add(text);
            return true;
          },
        ),
      ),
    );
    final input = find.byType(TextField);
    await tester.enterText(input, 'draft to keep');
    await tester.pump();
    await tester.tap(find.byTooltip('Switch account'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Confirm'), findsOneWidget);
    expect(attempts, isEmpty);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(input).controller!.text, 'draft to keep');
    expect(tester.widget<TextField>(input).readOnly, isFalse);
    expect(attempts, isEmpty);

    await tester.tap(find.byIcon(Icons.send_outlined));
    await tester.pump();
    expect(attempts, ['draft to keep']);
  });

  testWidgets('related tile opens with a dense horizontal layout', (
    tester,
  ) async {
    final item = HotVideoItemModel.fromJson({
      'aid': 170001,
      'bvid': 'BV17x411w7KC',
      'cid': 123,
      'pic': '',
      'title': 'A long title for a related video which must wrap',
      'owner': {'mid': 99, 'name': 'An example creator'},
      'stat': {'view': 10001, 'danmaku': 2002},
      'duration': 132,
    });
    var opens = 0;
    await tester.pumpWidget(
      _app(
        DesktopRelatedVideoTile(item: item, onOpen: () => opens++),
      ),
    );
    await tester.pump();
    await tester.tap(find.text(item.title));
    expect(opens, 1);
    expect(find.text('02:12'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test(
    'a late comment response cannot replace the newly selected video',
    () async {
      final controller = _DelayedVideoReplies()..onInit();
      addTearDown(controller.onClose);
      final fetch = controller.queryData();
      expect(controller.requests.single.oid, 10);

      controller.videoOid = 20;
      controller.requests.first.request.complete(
        _DelayedVideoReplies.response(10),
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.loadingState.value, isA<Loading>());
      expect(controller.requests.last.oid, 20);

      controller.requests.last.request.complete(
        _DelayedVideoReplies.response(20),
      );
      await fetch;
      expect(controller.loadingState.value.data!.single.oid.toInt(), 20);
    },
  );
}
