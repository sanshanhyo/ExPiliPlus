import 'package:ex_piliplus/common/widgets/floating_notice.dart';
import 'package:ex_piliplus/pages/common/reply/desktop_reply_check_notice.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final noticeFinder = find.byType(FloatingNotice);

  Future<OverlayState> pumpApp(
    WidgetTester tester, {
    VoidCallback? onPageAction,
  }) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomLeft,
            child: TextButton(
              onPressed: onPageAction,
              child: const Text('Page action'),
            ),
          ),
        ),
      ),
    );
    return navigator.currentState!.overlay!;
  }

  testWidgets('notice is bottom right and leaves the page interactive', (
    tester,
  ) async {
    var clicks = 0;
    final overlay = await pumpApp(tester, onPageAction: () => clicks++);
    DesktopReplyCheckNotice().show(
      overlay,
      title: 'Comment check result',
      message: 'The comment is visible.',
      closeLabel: 'Close',
    );
    await tester.pump();

    final bounds = tester.getRect(noticeFinder);
    expect(bounds.bottom, 584);
    expect(bounds.right, 784);
    expect(bounds.width, 380);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.tap(find.text('Page action'));
    expect(clicks, 1);

    await tester.pump(const Duration(seconds: 8));
    await tester.pump(const Duration(milliseconds: 16));
    expect(noticeFinder, findsNothing);
  });

  testWidgets('repeated results replace the previous notice and timer', (
    tester,
  ) async {
    final overlay = await pumpApp(tester);
    final notice = DesktopReplyCheckNotice();
    void show(String title) => notice.show(
      overlay,
      title: title,
      message: 'Comment status',
      closeLabel: 'Close',
    );

    show('First result');
    await tester.pump(const Duration(seconds: 6));
    show('Second result');
    await tester.pump(const Duration(seconds: 3));
    expect(noticeFinder, findsOneWidget);
    expect(find.text('First result'), findsNothing);
    expect(find.text('Second result'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pump(const Duration(milliseconds: 16));
    expect(noticeFinder, findsNothing);
  });

  testWidgets('long results fit a narrow window and keep appeal available', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 320));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final overlay = await pumpApp(tester);
    final longMessage = List.filled(20, 'Long comment that needs scrolling.');
    var appeals = 0;
    DesktopReplyCheckNotice().show(
      overlay,
      title: 'Comment check result',
      message: longMessage.join('\n'),
      closeLabel: 'Close',
      appeal: (label: 'Appeal', open: () => appeals++),
    );
    await tester.pump(const Duration(seconds: 10));

    final bounds = tester.getRect(noticeFinder);
    expect(bounds.left, 16);
    expect(bounds.right, 304);
    expect(bounds.bottom, lessThan(320));
    expect(find.byType(SelectionArea), findsOneWidget);
    await tester.tap(find.text('Appeal'));
    await tester.pump();
    expect(appeals, 1);
    expect(noticeFinder, findsNothing);
    expect(find.text('Page action'), findsOneWidget);
  });
}
