import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/user/info.dart';
import 'package:ex_piliplus/pages/main_reply/mobile_main_reply.dart';
import 'package:ex_piliplus/pages/video/reply/controller.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/desktop_reply_composer.dart';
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

class _AudioComments extends StandaloneReplyController {
  _AudioComments() : super(heroTag: 'standalone-test', oid: 882, replyType: 14);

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

void main() {
  setUpAll(() {
    GStorage.setting = _Box();
    GStorage.localCache = _Box();
    GStorage.userInfo = _Box<UserInfoData>();
    Accounts.account = _Box<LoginAccount>();
  });

  testWidgets(
    'audio comments keep their subject and inline composer without a player',
    (tester) async {
      tester.view.physicalSize = const Size(375, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final owner = _AudioComments();
      Get.put<VideoReplyController>(owner, tag: owner.heroTag);
      addTearDown(() => Get.delete<VideoReplyController>(tag: owner.heroTag));
      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MobileMainReplyView(heroTag: owner.heroTag),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byType(MobileReplySort), findsOneWidget);
      expect(find.byKey(const ValueKey('mobile-reply-filter')), findsOneWidget);
      final threads = find.byType(DesktopReplyThread);
      expect(threads, findsNWidgets(2));
      expect(tester.widget<DesktopReplyThread>(threads.first).mobile, isTrue);
      owner.desktopFilters.onlyUploader.value = true;
      await tester.pumpAndSettle();
      expect(threads, findsOneWidget);
      final thread = tester.widget<DesktopReplyThread>(threads);
      expect(thread.root.mid, Int64(7));
      thread.onRespond(thread.root, thread.root, (_) {});
      await tester.pumpAndSettle();
      final editor = find.byType(DesktopReplyComposer);
      final composer = tester.widget<DesktopReplyComposer>(editor);
      expect(composer.mobile, isTrue);
      expect(composer.destination!.oid, 882);
      expect(composer.destination!.type, 14);
      expect(composer.destination!.parent, 107);
      tester.view.viewInsets = const FakeViewPadding(bottom: 275);
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(editor).dy, closeTo(445, 1));
      expect(tester.takeException(), isNull);
    },
  );
}
