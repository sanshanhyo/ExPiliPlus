import 'package:ex_piliplus/common/widgets/flutter/text_field/controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('preserves text during consecutive composing sessions', () {
    final controller = RichTextEditingController();
    addTearDown(controller.dispose);

    final deltas = <TextEditingDelta>[
      const TextEditingDeltaInsertion(
        oldText: '',
        textInserted: 'ni',
        insertionOffset: 0,
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange(start: 0, end: 2),
      ),
      const TextEditingDeltaReplacement(
        oldText: 'ni',
        replacementText: '你',
        replacedRange: TextRange(start: 0, end: 2),
        selection: TextSelection.collapsed(offset: 1),
        composing: TextRange.empty,
      ),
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
    ];
    for (final delta in deltas) {
      controller.syncRichText(delta);
      final expected = delta.apply(controller.value);
      expect(controller.plainText, expected.text);
      expect(controller.newSelection, expected.selection);
      controller.value = expected;
    }
    expect(controller.plainText, '你好');
  });

  test('preserves suffix when composing replaces a plain-text prefix', () {
    final controller = RichTextEditingController(
      items: [RichTextItem.fromStart('你好')],
    );
    addTearDown(controller.dispose);
    controller.syncRichText(
      const TextEditingDeltaReplacement(
        oldText: '你好',
        replacementText: 'n',
        replacedRange: TextRange(start: 0, end: 1),
        selection: TextSelection.collapsed(offset: 1),
        composing: TextRange(start: 0, end: 1),
      ),
    );
    expect(controller.plainText, 'n好');
  });

  test('preserves platform selection when deleting composing text', () {
    final controller = RichTextEditingController(
      items: [RichTextItem.fromStart('你好')],
    );
    addTearDown(controller.dispose);
    controller.syncRichText(
      const TextEditingDeltaDeletion(
        oldText: '你好',
        deletedRange: TextRange(start: 0, end: 1),
        selection: TextSelection.collapsed(offset: 1),
        composing: TextRange.empty,
      ),
    );
    expect(controller.plainText, '好');
    expect(controller.newSelection, const TextSelection.collapsed(offset: 1));
  });

  test('ignores invalid non-text selections without moving the caret', () {
    final controller = RichTextEditingController(
      items: [RichTextItem.fromStart('你好')],
    );
    addTearDown(controller.dispose);
    controller
      ..selection = const TextSelection.collapsed(offset: 2)
      ..syncRichText(
        const TextEditingDeltaNonTextUpdate(
          oldText: '你好',
          selection: TextSelection.collapsed(offset: -1),
          composing: TextRange.empty,
        ),
      );
    expect(controller.newSelection, const TextSelection.collapsed(offset: 2));
  });

  test('keeps intentional selections inside ordinary text', () {
    final controller = RichTextEditingController(
      items: [RichTextItem.fromStart('你好')],
    );
    addTearDown(controller.dispose);
    controller
      ..selection = const TextSelection.collapsed(offset: 2)
      ..syncRichText(
        const TextEditingDeltaNonTextUpdate(
          oldText: '你好',
          selection: TextSelection.collapsed(offset: 0),
          composing: TextRange.empty,
        ),
      );
    expect(controller.newSelection, const TextSelection.collapsed(offset: 0));
  });

  test('full updates preserve untouched rich tokens and Unicode text', () {
    final mention = RichTextItem.fromStart(
      '@someone',
      type: RichTextType.at,
      id: '123',
    );
    final controller = RichTextEditingController(items: [mention]);
    addTearDown(controller.dispose);
    controller
      ..value = const TextEditingValue(
        text: '@someone😀',
        selection: TextSelection.collapsed(offset: 10),
      )
      ..value = const TextEditingValue(
        text: '@someone😁',
        selection: TextSelection.collapsed(offset: 10),
      );
    expect(controller.plainText, '@someone😁');
    expect(controller.items.first, same(mention));
    expect(mention.type, RichTextType.at);
    expect(mention.id, '123');
    expect(controller.items.last.range, const TextRange(start: 8, end: 10));
  });

  test('full updates can replace text inside a rich token', () {
    final controller = RichTextEditingController(
      items: [RichTextItem.fromStart('@someone', type: RichTextType.at)],
    );
    addTearDown(controller.dispose);
    controller.value = const TextEditingValue(
      text: '@somebody',
      selection: TextSelection.collapsed(offset: 9),
    );
    expect(controller.plainText, '@somebody');
    expect(controller.rawText, '@somebody');
    expect(controller.items.every((item) => item.isText), isTrue);
  });

  test('partial deletion of a rich token still removes it atomically', () {
    final controller = RichTextEditingController(
      items: [RichTextItem.fromStart('@someone', type: RichTextType.at)],
    );
    addTearDown(controller.dispose);
    controller.syncRichText(
      const TextEditingDeltaDeletion(
        oldText: '@someone',
        deletedRange: TextRange(start: 7, end: 8),
        selection: TextSelection.collapsed(offset: 7),
        composing: TextRange.empty,
      ),
    );
    expect(controller.plainText, '');
    expect(controller.newSelection, const TextSelection.collapsed(offset: 0));
  });
}
