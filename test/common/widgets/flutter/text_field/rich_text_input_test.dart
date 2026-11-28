import 'package:ex_piliplus/common/widgets/flutter/text_field/controller.dart';
import 'package:ex_piliplus/common/widgets/flutter/text_field/editable_text.dart'
    as rich;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('retains caret when a full input update is followed by deltas', (
    tester,
  ) async {
    final controller = RichTextEditingController();
    final focusNode = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: rich.EditableText(
            controller: controller,
            focusNode: focusNode,
            autofocus: true,
            style: const TextStyle(),
            cursorColor: const Color(0xff000000),
            backgroundCursorColor: const Color(0xff000000),
          ),
        ),
      ),
    );
    await tester.pump();
    final state = tester.state<rich.EditableTextState>(
      find.byType(rich.EditableText),
    );
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '你',
        selection: TextSelection.collapsed(offset: 1),
      ),
    );
    await tester.pump();
    expect(controller.text, '你');
    state.updateEditingValueWithDeltas([
      const TextEditingDeltaNonTextUpdate(
        oldText: '你',
        selection: TextSelection.collapsed(offset: 1),
        composing: TextRange.empty,
      ),
    ]);
    await tester.pump();
    expect(controller.text, '你');
    expect(controller.selection, const TextSelection.collapsed(offset: 1));
    expect(controller.plainText, '你');

    state.updateEditingValueWithDeltas([
      const TextEditingDeltaInsertion(
        oldText: '你',
        textInserted: 'hao',
        insertionOffset: 1,
        selection: TextSelection.collapsed(offset: 4),
        composing: TextRange(start: 1, end: 4),
      ),
      const TextEditingDeltaReplacement(
        oldText: '你hao',
        replacementText: '好',
        replacedRange: TextRange(start: 1, end: 4),
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange.empty,
      ),
    ]);
    await tester.pump();
    expect(controller.text, '你好');
    expect(controller.selection, const TextSelection.collapsed(offset: 2));
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
