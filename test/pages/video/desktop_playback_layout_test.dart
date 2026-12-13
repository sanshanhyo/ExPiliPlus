import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/video/widgets/desktop_playback_layout.dart';
import 'package:ex_piliplus/pages/video/widgets/desktop_video_description.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _playerKey = ValueKey('test player');
const _sidebarKey = ValueKey('test sidebar');
const _danmakuBarKey = ValueKey('test danmaku bar');

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

Widget _layout({
  bool showSidebar = true,
  bool fullscreen = false,
  bool narrowSidebarOpen = false,
  ValueChanged<double>? onSaveSidebarWidth,
  VoidCallback? onCloseNarrowSidebar,
}) => _app(
  DesktopPlaybackLayout(
    player: (_, _) => const _Counter(key: _playerKey, name: 'Player'),
    chrome: const Text('Window controls'),
    details: const Text('Video description'),
    sidebar: const _Counter(key: _sidebarKey, name: 'Sidebar'),
    danmakuBar: const SizedBox(height: 40, key: _danmakuBarKey),
    showSidebar: showSidebar,
    fullscreen: fullscreen,
    narrowSidebarOpen: narrowSidebarOpen,
    onCloseNarrowSidebar: onCloseNarrowSidebar,
    initialSidebarWidth: DesktopPlaybackLayout.defaultSidebarWidth,
    onSaveSidebarWidth: onSaveSidebarWidth ?? (_) {},
  ),
);

class _Counter extends StatefulWidget {
  const _Counter({super.key, required this.name});

  final String name;

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int _count = 0;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => setState(() => _count++),
    child: Center(child: Text('${widget.name} $_count')),
  );
}

void main() {
  testWidgets('persists dragged sidebar width across a narrower window', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1000, 700));
    double? saved;
    await tester.pumpWidget(
      _layout(onSaveSidebarWidth: (width) => saved = width),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(_sidebarKey)).width, 410);
    final dividerSemantics = tester.getSemantics(
      find.bySemanticsLabel('Comments'),
    );
    expect(dividerSemantics.getSemanticsData().increasedValue, '442');
    expect(dividerSemantics.getSemanticsData().decreasedValue, '378');
    final divider = tester.getRect(find.byKey(_playerKey)).right + 4;
    await tester.timedDragFrom(
      Offset(divider, 250),
      const Offset(-82, 0),
      const Duration(milliseconds: 300),
    );
    await tester.pumpAndSettle();
    expect(saved, greaterThan(410));
    expect(tester.getSize(find.byKey(_sidebarKey)).width, saved);

    await tester.binding.setSurfaceSize(const Size(600, 400));
    await tester.pumpAndSettle();
    final clampedSemantics = tester.getSemantics(
      find.bySemanticsLabel('Comments'),
    );
    expect(clampedSemantics.getSemanticsData().increasedValue, isEmpty);
    expect(
      tester.getSize(find.byKey(_playerKey)).width,
      greaterThanOrEqualTo(294),
    );
    expect(tester.getSize(find.byKey(_sidebarKey)).width, lessThan(saved!));
    expect(tester.takeException(), isNull);

    await tester.binding.setSurfaceSize(const Size(1000, 700));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(_sidebarKey)).width, saved);
  });

  testWidgets(
    'wide and full screen preserve the same player and sidebar states',
    (
      tester,
    ) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1000, 700));
      await tester.pumpWidget(_layout());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_playerKey));
      await tester.tap(find.byKey(_sidebarKey));
      await tester.pumpAndSettle();

      await tester.pumpWidget(_layout(showSidebar: false));
      expect(tester.getSize(find.byKey(_playerKey)).width, 1000);
      expect(find.text('Player 1'), findsOneWidget);
      expect(find.text('Sidebar 1'), findsNothing);
      expect(find.byKey(_danmakuBarKey), findsOneWidget);

      await tester.pumpWidget(_layout(fullscreen: true));
      expect(tester.getSize(find.byKey(_playerKey)), const Size(1000, 700));
      expect(find.text('Player 1'), findsOneWidget);
      expect(find.text('Window controls'), findsNothing);
      expect(find.byKey(_danmakuBarKey), findsNothing);

      await tester.pumpWidget(_layout());
      expect(find.text('Player 1'), findsOneWidget);
      expect(find.text('Sidebar 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('narrow windows can reveal the sidebar over the player', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(400, 400));
    int closed = 0;
    await tester.pumpWidget(_layout());
    await tester.pumpAndSettle();
    expect(find.byKey(_sidebarKey), findsNothing);
    final initialSize = tester.getSize(find.byKey(_playerKey));

    await tester.pumpWidget(
      _layout(
        narrowSidebarOpen: true,
        onCloseNarrowSidebar: () => closed++,
      ),
    );
    expect(tester.getSize(find.byKey(_sidebarKey)).width, 372);
    expect(tester.getSize(find.byKey(_playerKey)), initialSize);
    await tester.tapAt(const Offset(10, 100));
    expect(closed, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('description only offers expansion beyond three lines', (
    tester,
  ) async {
    const short = 'Title for the description';
    const long = 'Line 1\nLine 2\nLine 3\nLine 4';
    await tester.pumpWidget(_app(const DesktopVideoDescription(text: short)));
    await tester.pumpAndSettle();
    expect(find.text('Expand'), findsNothing);

    await tester.pumpWidget(_app(const DesktopVideoDescription(text: long)));
    await tester.pumpAndSettle();
    final collapsed = tester.widget<Text>(find.text(long));
    expect(collapsed.maxLines, 3);
    await tester.tap(find.text('Expand'));
    await tester.pumpAndSettle();
    final expanded = tester.widget<Text>(find.text(long));
    expect(expanded.maxLines, isNull);
    expect(find.text('Collapse'), findsOneWidget);
  });
}
