import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/pages/common/reply/reply_composer_visibility.dart';

class _Thread extends StatefulWidget {
  const _Thread();
  @override
  State<_Thread> createState() => _ThreadState();
}

class _ThreadState extends State<_Thread>
    with ReplyComposerVisibility<_Thread> {
  final focus = FocusNode();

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
}
