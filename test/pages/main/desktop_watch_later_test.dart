import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models_new/later/data.dart';
import 'package:ex_piliplus/models_new/later/list.dart';
import 'package:ex_piliplus/pages/later/widgets/desktop_watch_later_panel.dart';
import 'package:ex_piliplus/pages/main/widgets/desktop_shortcut_help.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

LaterItemModel _video(int id, {int? cid}) => LaterItemModel(
  aid: id,
  cid: cid,
  title: 'Video $id',
);

Widget _app(Widget body) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: body),
);

Future<void> _pumpPanel(
  WidgetTester tester, {
  required Future<LoadingState<LaterData>> Function(int page) loadPage,
  Future<LoadingState<void>> Function(LaterItemModel item)? removeItem,
  ValueChanged<LaterItemModel>? play,
  void Function(LaterItemModel item, int? count)? playAll,
  VoidCallback? login,
  VoidCallback? openList,
  bool isLoggedIn = true,
}) async {
  await tester.pumpWidget(
    _app(
      Align(
        alignment: Alignment.centerRight,
        child: SizedBox(
          width: 390,
          child: DesktopWatchLaterPanel(
            isLoggedIn: isLoggedIn,
            loadPage: loadPage,
            removeItem: removeItem ?? (_) async => const Success(null),
            onClose: () {},
            onLogin: login ?? () {},
            onOpenList: openList ?? () {},
            onPlay: play ?? (_) {},
            onPlayAll: playAll ?? (_, _) {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('continues from the first playable queue item', (tester) async {
    var expanded = false;
    int? selected;
    (int?, int?)? queue;
    await _pumpPanel(
      tester,
      loadPage: (_) async => Success(
        LaterData(
          count: 2,
          list: [
            _video(1),
            _video(2, cid: 22),
          ],
        ),
      ),
      openList: () => expanded = true,
      play: (item) => selected = item.aid,
      playAll: (item, count) => queue = (item.aid, count),
    );
    await tester.tap(find.text('Video 1'));
    expect(selected, 1);
    await tester.tap(find.text('Play all'));
    expect(queue, (2, 2));
    await tester.tap(find.byIcon(Icons.open_in_full_rounded));
    expect(expanded, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('removal reloads the preceding page and deduplicates it', (
    tester,
  ) async {
    final pages = <int>[];
    final removed = <int?>[];
    await _pumpPanel(
      tester,
      loadPage: (page) async {
        pages.add(page);
        final items = removed.isEmpty
            ? [_video(1), _video(2)]
            : [_video(2), _video(3)];
        return Success(LaterData(count: removed.isEmpty ? 3 : 2, list: items));
      },
      removeItem: (item) async {
        removed.add(item.aid);
        return const Success(null);
      },
    );
    await tester.tap(find.byTooltip('Remove').first);
    await tester.pumpAndSettle();
    expect(removed, [1]);
    expect(find.text('Video 1'), findsNothing);
    await tester.tap(find.text('See more'));
    await tester.pumpAndSettle();
    expect(pages, [1, 1]);
    expect(find.text('Video 2'), findsOneWidget);
    expect(find.text('Video 3'), findsOneWidget);
    expect(find.text('See more'), findsNothing);
  });

  testWidgets('failed load keeps current entries and retries the same page', (
    tester,
  ) async {
    final pages = <int>[];
    await _pumpPanel(
      tester,
      loadPage: (page) async {
        pages.add(page);
        if (pages.length == 2) return const Error('Timed out');
        return Success(LaterData(count: 2, list: [_video(page)]));
      },
    );
    await tester.tap(find.text('See more'));
    await tester.pumpAndSettle();
    expect(find.text('Video 1'), findsOneWidget);
    await tester.tap(find.text('Tap to retry'));
    await tester.pumpAndSettle();
    expect(pages, [1, 2, 2]);
    expect(find.text('Video 2'), findsOneWidget);
  });

  testWidgets('offers sign-in without querying Watch Later when signed out', (
    tester,
  ) async {
    var logins = 0;
    await _pumpPanel(
      tester,
      isLoggedIn: false,
      loadPage: (_) => throw StateError('Unexpected list request'),
      login: () => logins++,
    );
    expect(find.text('Please sign in first'), findsOneWidget);
    expect(find.text('Play all'), findsNothing);
    await tester.tap(find.text('Sign in'));
    expect(logins, 1);
  });

  testWidgets('shortcut help ignores a question mark typed into a text field', (
    tester,
  ) async {
    var triggerCount = 0;
    bool handleKey(KeyEvent event) {
      if (!isDesktopShortcutHelpEvent(event)) return false;
      triggerCount++;
      return true;
    }

    HardwareKeyboard.instance.addHandler(handleKey);
    addTearDown(() => HardwareKeyboard.instance.removeHandler(handleKey));

    await tester.pumpWidget(_app(const TextField()));
    await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
    expect(triggerCount, 1);
    await tester.showKeyboard(find.byType(TextField));
    await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
    expect(triggerCount, 1);
  });

  testWidgets('shortcut help shows context-specific controls', (tester) async {
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showDesktopShortcutHelp(
              context,
              page: .dynamics,
              canFocusSearch: true,
              canRefresh: true,
              canBackToTop: true,
              isMacOS: true,
            ),
            child: const Text('Open help'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open help'));
    await tester.pumpAndSettle();
    expect(find.text('Shortcuts'), findsOneWidget);
    expect(find.text('⌘ + F'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Mouse side buttons'), findsNothing);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Shortcuts'), findsNothing);
  });
}
