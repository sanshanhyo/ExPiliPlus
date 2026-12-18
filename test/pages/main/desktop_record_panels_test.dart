import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/grpc/bilibili/app/im/v1.pb.dart'
    show SessionMainReply;
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models_new/history/history.dart';
import 'package:ex_piliplus/models_new/history/list.dart';
import 'package:ex_piliplus/pages/history/controller.dart';
import 'package:ex_piliplus/pages/history/view.dart';
import 'package:ex_piliplus/pages/history_search/view.dart';
import 'package:ex_piliplus/pages/msg_feed_top/reply_me/controller.dart';
import 'package:ex_piliplus/pages/msg_feed_top/reply_me/view.dart';
import 'package:ex_piliplus/pages/my_reply/view.dart';
import 'package:ex_piliplus/pages/whisper/controller.dart';
import 'package:ex_piliplus/pages/whisper/view.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _SettingsBox implements Box<dynamic> {
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => defaultValue;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MessageFixture extends WhisperController {
  @override
  Future<void> queryMsgFeedUnread() async {
    unreadCounts[0] = 3;
  }

  @override
  Future<LoadingState<SessionMainReply>> customGetData() async =>
      Success(SessionMainReply());
}

class _ReplyFixture extends ReplyMeController {
  @override
  Future<void> queryData([bool isRefresh = true]) async {
    loadingState.value = const Success([]);
  }
}

class _HistoryFixture extends HistoryController {
  _HistoryFixture() : super(null);

  @override
  Future<void> historyStatus() async {}

  @override
  Future<void> queryData([bool isRefresh = true]) async {
    if (!isRefresh) return;
    isEnd = true;
    loadingState.value = Success([
      HistoryItemModel(
        title: 'Sample video',
        history: History(oid: 123, cid: 456, business: 'archive'),
        viewAt: 1728000000,
        videos: 1,
        kid: 123,
        authorName: 'Sample uploader',
        progress: 30,
        duration: 140,
      ),
    ]);
  }
}

Future<void> _openPanel(
  WidgetTester tester, {
  required String route,
  required WidgetBuilder builder,
  VoidCallback? beforeOpen,
}) async {
  await tester.binding.setSurfaceSize(const Size(600, 640));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    GetMaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: const TextScaler.linear(1.5),
        ),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => showDesktopSidePanel(
                context,
                routeName: route,
                builder: builder,
              ),
              child: const Text('Open panel'),
            ),
          ),
        ),
      ),
    ),
  );
  beforeOpen?.call();
  await tester.tap(find.text('Open panel'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    GStorage.setting = _SettingsBox();
    GStorage.reply = null;
  });

  setUp(() {
    Get.testMode = true;
  });

  tearDown(Get.reset);

  testWidgets('message categories open in the same right panel', (
    tester,
  ) async {
    final messages = _MessageFixture();
    await _openPanel(
      tester,
      route: '/whisperPanel',
      builder: (_) => const WhisperPage(),
      beforeOpen: () {
        Get
          ..put<WhisperController>(messages)
          ..put<ReplyMeController>(_ReplyFixture());
      },
    );
    final panelRect = tester.getRect(find.byType(WhisperPage));
    expect(panelRect.right, 600);
    expect(panelRect.width, 390);

    await tester.tap(find.text('Replies'));
    await tester.pumpAndSettle();
    expect(messages.unreadCounts.first, 0);
    expect(tester.getRect(find.byType(ReplyMePage)), panelRect);
    expect(find.text('Open panel'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(WhisperPage), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(WhisperPage), findsNothing);
  });

  testWidgets('history search returns to the visible history rows', (
    tester,
  ) async {
    await _openPanel(
      tester,
      route: '/historyPanel',
      builder: (_) => const HistoryPage(),
      beforeOpen: () =>
          Get.put<HistoryController>(_HistoryFixture(), tag: 'all'),
    );
    expect(find.text('Sample video'), findsOneWidget);
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    expect(find.byType(HistorySearchPage), findsOneWidget);
    expect(tester.getRect(find.byType(HistorySearchPage)).width, 390);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Sample video'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('comments still direct users to settings when recording is off', (
    tester,
  ) async {
    await _openPanel(
      tester,
      route: '/myReplyPanel',
      builder: (_) => const MyReply(),
    );
    expect(find.text('Comment history'), findsOneWidget);
    expect(find.textContaining('Save comments'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Settings'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(MyReply), findsNothing);
  });
}
