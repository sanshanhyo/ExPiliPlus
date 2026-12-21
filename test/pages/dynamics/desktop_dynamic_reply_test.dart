import 'dart:ui' show PointerDeviceKind;

import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/user/info.dart';
import 'package:ex_piliplus/pages/article/controller.dart';
import 'package:ex_piliplus/pages/common/dyn/common_dyn_controller.dart';
import 'package:ex_piliplus/pages/common/dyn/common_dyn_page.dart';
import 'package:ex_piliplus/pages/dynamics_detail/controller.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/desktop_reply_composer.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/desktop_reply_layout.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/desktop_reply_thread.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/desktop_reply_toolbar.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Box<T> implements Box<T> {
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

class _Subject extends CommonDynController {
  @override
  bool get desktopReplies => true;
  @override
  int get oid => 131;
  @override
  int get replyType => 17;
  @override
  int get sourceId => 131;

  @override
  Future<LoadingState<MainListReply>> customGetData() async => Success(
    MainListReply(
      cursor: CursorReply(isEnd: true),
      subjectControl: SubjectControl(count: Int64(2), upMid: Int64(7)),
      replies: [
        for (final mid in [7, 8])
          ReplyInfo(
            id: Int64(mid + 100),
            type: Int64(replyType),
            oid: Int64(oid),
            mid: Int64(mid),
            member: Member(mid: Int64(mid), name: 'user$mid'),
            content: Content(message: 'body $mid'),
          ),
      ],
    ),
  );
}

class _Page extends StatefulWidget {
  const _Page(this.owner);
  final _Subject owner;
  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends CommonDynPageState<_Page> {
  @override
  _Subject get controller => widget.owner;
  @override
  Object get arguments => const {};
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SizedBox(
      width: 320,
      child: withDesktopComposer(
        CustomScrollView(
          controller: controller.scrollController,
          slivers: [
            buildReplyHeader(),
            Obx(() => replyList(controller.loadingState.value)),
          ],
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(() {
    GStorage.setting = _Box();
    GStorage.localCache = _Box();
    GStorage.userInfo = _Box<UserInfoData>();
    Accounts.account = _Box<LoginAccount>();
  });

  test('both desktop post and opus use the player comment presentation', () {
    expect(DynamicDetailController().desktopReplies, isTrue);
    expect(ArticleController().desktopReplies, isTrue);
  });

  testWidgets(
    'post waits for the subject, targets the correct author and filters in place',
    (tester) async {
      final owner = _Subject()..onInit();
      addTearDown(owner.onClose);
      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: _Page(owner),
        ),
      );
      expect(find.byType(DesktopReplyComposer), findsNothing);
      expect(find.byType(DesktopReplyToolbar), findsNothing);
      owner.markReplySubjectReady();
      await owner.queryData();
      await tester.pumpAndSettle();
      expect(find.byType(DesktopReplyToolbar), findsOneWidget);
      expect(find.byType(DesktopReplyThread), findsNWidgets(2));
      expect(find.byType(DesktopReplyLayout), findsNWidgets(2));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer();
      await mouse.moveTo(tester.getCenter(find.text('user8')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('回复').last);
      await tester.pumpAndSettle();
      final editor = find.descendant(
        of: find.byType(DesktopReplyComposer),
        matching: find.byType(EditableText),
      );
      expect(
        tester.widget<EditableText>(editor).focusNode.hasPrimaryFocus,
        isTrue,
      );
      tester.testTextInput.enterText('first draft');
      await tester.pump();
      final destination = tester
          .widget<DesktopReplyComposer>(
            find.byType(DesktopReplyComposer),
          )
          .destination!;
      expect(destination.oid, 131);
      expect(destination.type, 17);
      expect(destination.parent, 108);
      expect(destination.root, 108);
      await mouse.moveTo(tester.getCenter(find.text('user7')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('回复').first);
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(editor).focusNode.hasPrimaryFocus,
        isTrue,
      );
      expect(tester.widget<EditableText>(editor).controller.text, isEmpty);
      tester.testTextInput.enterText('second draft');
      await tester.pump();
      expect(
        tester.widget<EditableText>(editor).controller.text,
        'second draft',
      );
      await tester.tap(find.byIcon(Icons.close).last);
      await tester.pumpAndSettle();
      owner.desktopFilters.onlyUploader.value = true;
      await tester.pumpAndSettle();
      expect(find.text('user7'), findsOneWidget);
      expect(find.text('user8'), findsNothing);
      expect(owner.loadingState.value.data, hasLength(2));
      expect(tester.takeException(), isNull);
    },
  );
}
