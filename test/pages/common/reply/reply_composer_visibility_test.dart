import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/pages/common/reply/reply_composer_visibility.dart';

class _Thread extends StatefulWidget {
  const _Thread({this.mobile = false});
  final bool mobile;
  @override
  State<_Thread> createState() => _ThreadState();
}

class _ThreadState extends State<_Thread>
    with ReplyComposerVisibility<_Thread> {
  final focus = FocusNode();

  @override
  bool get mobileComposerScroll => widget.mobile;

  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: observeReplyScroll(
          ListView.builder(itemBuilder: (_, index) => Text('Reply $index')),
        ),
      ),
      scrollingReplyComposer(focus, TextField(focusNode: focus)),
    ],
  );
}

void main() {
  testWidgets('scrolling hides the idle composer and retains the draft', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: _Thread())));
    final editor = find.byType(TextField);
    final list = find.byType(ListView);
    final height = tester.getSize(list).height;
    await tester.enterText(editor, 'Draft');
    await tester.pumpAndSettle();
    Future<TestGesture> scroll() async {
      final gesture = await tester.startGesture(tester.getCenter(list));
      await gesture.moveBy(const Offset(0, -120));
      await gesture.moveBy(const Offset(0, -60));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      return gesture;
    }

    final editing = await scroll();
    expect(tester.getSize(list).height, height);
    await editing.up();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final reading = await scroll();
    expect(tester.getSize(list).height, greaterThan(height));
    await reading.up();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(tester.getSize(list).height, height);
    expect(find.text('Draft'), findsOneWidget);
  });

  testWidgets('touch scrolling uses 20/48dp hysteresis without idle reveal', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: _Thread(mobile: true))),
    );
    final list = find.byType(ListView);
    final context = tester.element(list);
    final shownHeight = tester.getSize(list).height;
    var pixels = 50.0;
    FixedScrollMetrics metrics() => FixedScrollMetrics(
      minScrollExtent: 0,
      maxScrollExtent: 300,
      pixels: pixels,
      viewportDimension: shownHeight,
      axisDirection: AxisDirection.down,
      devicePixelRatio: 1,
    );
    Future<void> move(double delta, {bool drag = true}) async {
      pixels += delta;
      ScrollUpdateNotification(
        context: context,
        metrics: metrics(),
        scrollDelta: delta,
        dragDetails: drag
            ? DragUpdateDetails(
                globalPosition: Offset.zero,
                delta: Offset(0, -delta),
              )
            : null,
      ).dispatch(context);
      await tester.pumpAndSettle();
    }

    await move(19);
    expect(tester.getSize(list).height, shownHeight);
    await move(1);
    expect(tester.getSize(list).height, greaterThan(shownHeight));
    ScrollEndNotification(
      context: context,
      metrics: metrics(),
    ).dispatch(context);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(tester.getSize(list).height, greaterThan(shownHeight));

    await move(250, drag: false);
    await move(-75, drag: false);
    await move(-5);
    await move(5);
    await move(-47);
    expect(tester.getSize(list).height, greaterThan(shownHeight));
    await move(-1);
    expect(tester.getSize(list).height, shownHeight);

    await move(20);
    await move(-pixels, drag: false);
    expect(tester.getSize(list).height, shownHeight);
  });

  testWidgets('mobile reply focus immediately restores the editor and draft', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: _Thread(mobile: true))),
    );
    final list = find.byType(ListView);
    final height = tester.getSize(list).height;
    final focus = tester.state<_ThreadState>(find.byType(_Thread)).focus;
    await tester.enterText(find.byType(TextField), 'Draft');
    await tester.drag(list, const Offset(0, -110));
    await tester.pumpAndSettle();
    expect(tester.getSize(list).height, height);
    focus.unfocus();
    await tester.pumpAndSettle();
    await tester.drag(list, const Offset(0, -110));
    await tester.pumpAndSettle();
    expect(tester.getSize(list).height, greaterThan(height));
    focus.requestFocus();
    await tester.pumpAndSettle();
    expect(tester.getSize(list).height, height);
    expect(find.text('Draft'), findsOneWidget);
    focus.unfocus();
    await tester.pumpAndSettle();
    expect(tester.getSize(list).height, height);
  });
}
