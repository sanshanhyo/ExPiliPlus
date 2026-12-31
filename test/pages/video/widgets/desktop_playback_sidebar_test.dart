import 'package:yuri/pages/login/account_switch_dialog.dart';
import 'package:yuri/common/widgets/glass_motion.dart';

import 'dart:async';

import 'package:yuri/grpc/bilibili/main/community/reply/v1.pb.dart'
    show CursorReply, MainListReply, ReplyInfo, SubjectControl;
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/models/model_hot_video_item.dart';
import 'package:yuri/models/user/info.dart';
import 'package:yuri/pages/video/related/desktop_list.dart';
import 'package:yuri/pages/video/reply/controller.dart';
import 'package:yuri/pages/video/reply/widgets/desktop_reply_composer.dart';
import 'package:yuri/pages/video/widgets/desktop_playback_sidebar.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/accounts/account.dart';
import 'package:yuri/utils/storage.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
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
  Iterable<T> get values => toMap().values;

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
  int get replyType => 1;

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
  test('only enabled UGC with a BV id offers related videos', () {
    for (final isUgc in [false, true]) {
      for (final enabled in [false, true]) {
        for (final bvid in ['', 'BV123']) {
          expect(
            showDesktopRelatedVideos(
              isUgc: isUgc,
              enabled: enabled,
              bvid: bvid,
            ),
            isUgc && enabled && bvid.isNotEmpty,
          );
        }
      }
    }
  });

  setUpAll(() {
    GStorage.setting = _MemoryBox();
    GStorage.localCache = _MemoryBox();
    GStorage.userInfo = _MemoryBox<UserInfoData>();
    Accounts.account = _MemoryBox<LoginAccount>();
  });

  testWidgets('dynamic actions share one row and make room for editing', (
    tester,
  ) async {
    const actions = ValueKey('dynamic-actions');
    await tester.pumpWidget(
      _app(
        DesktopReplyComposer(
          mobile: true,
          mobileActions: const SizedBox(key: actions, width: 144, height: 44),
          onSend: (_) async => false,
          onOpenEditor: () {},
        ),
      ),
    );
    final input = find.byType(TextField);
    expect(
      tester.getCenter(input).dy,
      closeTo(tester.getCenter(find.byKey(actions)).dy, 1),
    );
    expect(
      tester.getSize(find.byType(DesktopReplyComposer)).height,
      lessThan(70),
    );
    await tester.tap(input);
    await tester.pumpAndSettle();
    expect(find.byKey(actions), findsNothing);
    expect(find.byIcon(Icons.image_outlined), findsOneWidget);
    expect(find.byIcon(Icons.emoji_emotions_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile composer expands, keeps newlines and rejected drafts', (
    tester,
  ) async {
    final attempts = <String>[];
    await tester.pumpWidget(
      _app(
        DesktopReplyComposer(
          mobile: true,
          onSend: (text) async {
            attempts.add(text);
            return false;
          },
          onOpenEditor: () {},
        ),
      ),
    );
    final input = find.byType(TextField);
    expect(find.byIcon(Icons.emoji_emotions_outlined), findsOneWidget);
    expect(find.byIcon(Icons.image_outlined), findsOneWidget);
    expect(find.byIcon(Icons.send_outlined), findsNothing);
    await tester.enterText(input, 'line one\nline two');
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(input);
    expect(field.textInputAction, TextInputAction.newline);
    await tester.testTextInput.receiveAction(TextInputAction.newline);
    await tester.pumpAndSettle();
    expect(attempts, isEmpty);
    expect(find.byIcon(Icons.alternate_email), findsOneWidget);
    await tester.tap(find.byIcon(Icons.send_outlined));
    await tester.pumpAndSettle();
    expect(attempts, ['line one\nline two']);
    expect(field.controller!.text, 'line one\nline two');
    expect(tester.takeException(), isNull);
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
      expect(find.byType(GlassMotion), findsOneWidget);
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
    // The bottom-aligned composer grows upwards as its tools appear.
    await tester.pumpAndSettle();
    final avatar = find.byTooltip('Switch account').hitTestable();
    expect(avatar, findsOneWidget);
    await tester.tap(avatar);
    await tester.pumpAndSettle();
    expect(find.byType(AccountSwitchDialog), findsOneWidget);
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

  testWidgets(
    'desktop composer has a fixed hint, character count and multiline controls',
    (tester) async {
      final sent = <String>[];
      await tester.pumpWidget(
        _app(
          DesktopReplyComposer(
            onOpenEditor: () {},
            onSend: (message) async {
              sent.add(message);
              return true;
            },
          ),
        ),
      );
      final field = find.byType(TextField);
      expect(
        tester.widget<TextField>(field).decoration?.hintText,
        'Enter a comment',
      );
      expect(find.byIcon(Icons.image_outlined), findsNothing);
      await tester.enterText(field, 'Hello');
      await tester.pumpAndSettle();
      expect(find.text('5/1000'), findsOneWidget);
      expect(find.byIcon(Icons.emoji_emotions_outlined), findsOneWidget);
      expect(find.byIcon(Icons.image_outlined), findsOneWidget);
      expect(find.byIcon(Icons.alternate_email), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(sent, isEmpty);
      expect(tester.widget<TextField>(field).controller!.text, 'Hello\n');
      await tester.enterText(field, 'Hello\nWorld');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(sent, ['Hello\nWorld']);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'composing text cannot be posted and Escape cancels only the reply',
    (tester) async {
      var cancelled = 0;
      var sent = 0;
      await tester.pumpWidget(
        _app(
          DesktopReplyComposer(
            replyTo: 'Reply @someone',
            onCancelReply: () => cancelled++,
            onOpenEditor: () {},
            onSend: (message) async {
              sent++;
              return true;
            },
          ),
        ),
      );
      final field = find.byType(TextField);
      expect(find.text('Reply @someone'), findsOneWidget);
      expect(
        tester.widget<TextField>(field).decoration?.hintText,
        'Enter a comment',
      );
      await tester.showKeyboard(field);
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'ni',
          selection: TextSelection.collapsed(offset: 2),
          composing: TextRange(start: 0, end: 2),
        ),
      );
      await tester.pumpAndSettle();
      expect(DesktopReplyComposer.handleEscape(), KeyEventResult.ignored);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(sent, 0);
      expect(cancelled, 0);
      await tester.enterText(field, 'draft');
      await tester.pump();
      expect(DesktopReplyComposer.handleEscape(), KeyEventResult.handled);
      expect(cancelled, 1);
      expect(sent, 0);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, 'draft');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'reply targets use isolated drafts without offering unsupported attachments',
    (tester) async {
      final controller = _DelayedVideoReplies();
      addTearDown(controller.onClose);
      final root = ValueNotifier<int>(0);
      addTearDown(root.dispose);
      await tester.pumpWidget(
        _app(
          ValueListenableBuilder<int>(
            valueListenable: root,
            builder: (_, id, _) => DesktopReplyComposer(
              destination: DesktopReplyDestination(
                controller: controller,
                root: id,
                parent: id,
                onPublished: (_) {},
              ),
              replyTo: id == 0 ? null : 'Reply @author',
              onCancelReply: id == 0 ? null : () => root.value = 0,
            ),
          ),
        ),
      );
      final field = find.byType(TextField);
      await tester.enterText(field, 'top-level draft');
      await tester.pumpAndSettle();
      root.value = 64;
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      expect(find.byIcon(Icons.image_outlined), findsNothing);
      await tester.enterText(field, 'reply draft');
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(field).controller!.text,
        'top-level draft',
      );
      root.value = 64;
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, 'reply draft');
      expect(tester.takeException(), isNull);
    },
  );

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
    'switching videos starts the new request before the old one completes',
    () async {
      final controller = _DelayedVideoReplies()..onInit();
      addTearDown(controller.onClose);
      controller.reloadForSubjectChange();
      expect(controller.requests, isEmpty);
      final first = controller.queryData();
      final old = controller.captureReplyRequest();
      controller
        ..videoOid = 20
        ..reloadForSubjectChange();
      expect(controller.requests.map((entry) => entry.oid), [10, 20]);
      expect(old(), isFalse);
      controller.requests.last.request.complete(
        _DelayedVideoReplies.response(20),
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.loadingState.value.data!.single.oid.toInt(), 20);
      controller.requests.first.request.complete(
        _DelayedVideoReplies.response(10),
      );
      await first;
      expect(controller.requests, hasLength(2));
      expect(controller.loadingState.value.data!.single.oid.toInt(), 20);
    },
  );

  test(
    'account change rejects the previous comment page and its scan',
    () async {
      final controller = _DelayedVideoReplies()..onInit();
      addTearDown(controller.onClose);
      final oldPage = controller.queryData();
      final oldScan = controller.captureReplyRequest();
      Accounts.mainRevision.value++;
      expect(oldScan(), isFalse);
      expect(controller.requests, hasLength(2));
      controller.requests.first.request.complete(
        _DelayedVideoReplies.response(1),
      );
      await oldPage;
      expect(controller.isLoading, isTrue);
      expect(controller.loadingState.value, isA<Loading>());
      controller.requests.last.request.complete(
        _DelayedVideoReplies.response(2),
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.loadingState.value.data!.single.id.toInt(), 2);
    },
  );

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
