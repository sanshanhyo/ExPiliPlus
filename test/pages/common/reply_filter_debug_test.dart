import 'dart:async';

import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/common/reply/fold/reply_fold_mixin.dart';
import 'package:ex_piliplus/pages/common/reply/reply_controller.dart';
import 'package:ex_piliplus/pages/common/reply/reply_footer_mixin.dart';
import 'package:ex_piliplus/services/followed_uploader_filter_debug.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Box implements Box<dynamic> {
  final entriesByKey = <dynamic, dynamic>{};

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      entriesByKey[key] ?? defaultValue;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Body extends StatefulWidget {
  const _Body(this.controller);

  final _Controller controller;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body>
    with ReplyFooterMixin<_Body, MainListReply> {
  @override
  _Controller get controller => widget.controller;

  @override
  ColorScheme get colorScheme => ColorScheme.of(context);

  @override
  Widget build(BuildContext context) => Obx(
    () => Text(controller.loadingState.value.isSuccess ? 'ready' : 'loading'),
  );
}

Widget _app(_Controller controller, {bool showBody = true}) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  navigatorObservers: [FlutterSmartDialog.observer],
  builder: FlutterSmartDialog.init(),
  home: Scaffold(body: showBody ? _Body(controller) : const Text('other page')),
);

class _Controller extends ReplyController<MainListReply>
    with BaseReplyFoldMixin<MainListReply>, ReplyFoldMixin {
  final requests = <Completer<LoadingState<MainListReply>>>[];
  final reports = <int>[];

  late final _debugSession = FollowedUploaderFilterDebug(
    enabled: () => true,
  )..attach(reports.add);

  @override
  FollowedUploaderFilterDebug get followedUploaderDebug => _debugSession;

  @override
  int get oid => 1;

  @override
  int get replyType => 1;

  @override
  int get sourceId => 1;

  @override
  Future<LoadingState<MainListReply>> customGetData() {
    final request = Completer<LoadingState<MainListReply>>();
    requests.add(request);
    return request.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final box = _Box();
  setUpAll(() {
    GStorage.setting = box;
    GStorage.localCache = _Box();
  });
  setUp(box.entriesByKey.clear);

  test(
    'only the latest first successful response reports, including zero',
    () async {
      final controller = _Controller();
      addTearDown(controller.onClose);
      final first = controller.queryData();
      final second = controller.queryData();
      controller.requests[0].complete(Success(MainListReply()));
      await first;
      expect(controller.reports, isEmpty);
      controller.requests[1].complete(Success(MainListReply()));
      await second;
      expect(controller.reports, [0]);
      final refresh = controller.onRefresh();
      controller.requests[2].complete(Success(MainListReply()));
      await refresh;
      expect(controller.reports, [0]);
    },
  );

  test('an error does not consume the first successful summary', () async {
    final controller = _Controller();
    addTearDown(controller.onClose);
    final failed = controller.queryData();
    controller.requests[0].complete(const Error('fixture failure'));
    await failed;
    expect(controller.reports, isEmpty);
    final retried = controller.onReload();
    controller.requests[1].complete(Success(MainListReply()));
    await retried;
    expect(controller.reports, [0]);
  });

  test(
    'closing while the page is loading suppresses its eventual toast',
    () async {
      final controller = _Controller();
      final loading = controller.queryData();
      controller.onClose();
      controller.requests.single.complete(Success(MainListReply()));
      await loading;
      expect(controller.reports, isEmpty);
    },
  );

  testWidgets(
    'a comments page presents one localized summary and no refresh toast',
    (
      tester,
    ) async {
      box.entriesByKey[SettingBoxKey.replyFollowedUploaderDebug] = true;
      final controller = _Controller();
      addTearDown(controller.onClose);
      final initial = controller.queryData();
      await tester.pumpWidget(_app(controller));
      controller.requests[0].complete(Success(MainListReply()));
      await initial;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('Hidden 0 comments'), findsOneWidget);

      final dismiss = SmartDialog.dismiss(status: SmartStatus.allToast);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await dismiss;
      final refresh = controller.onRefresh();
      controller.requests[1].complete(Success(MainListReply()));
      await refresh;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('Hidden 0 comments'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('a page detached before loading finishes cannot show a toast', (
    tester,
  ) async {
    box.entriesByKey[SettingBoxKey.replyFollowedUploaderDebug] = true;
    final controller = _Controller();
    addTearDown(controller.onClose);
    final initial = controller.queryData();
    await tester.pumpWidget(_app(controller));
    await tester.pumpWidget(_app(controller, showBody: false));
    controller.requests.single.complete(Success(MainListReply()));
    await initial;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('Hidden 0 comments'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
