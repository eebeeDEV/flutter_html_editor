import 'dart:ui' show CheckedState;

import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

ParagraphBlock p(
  String id,
  String text, [
  BlockType type = BlockType.paragraph,
]) => ParagraphBlock(id: id, text: text, format: BlockFormat(type));

ParagraphBlock item(String id, String text, {bool checked = false}) =>
    ParagraphBlock(
      id: id,
      text: text,
      format: BlockFormat(BlockType.checkList, 0, BlockAlignment.left, checked),
    );

late PureEditorController controller;

Future<void> pump(
  WidgetTester tester,
  List<Block> blocks, {
  bool readOnly = false,
  bool toolbar = false,
  String? placeholder,
}) async {
  controller = PureEditorController(
    document: Document(blocks),
    readOnly: readOnly,
  );
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            if (toolbar) PureEditorToolbar(controller: controller),
            Expanded(
              child: PureEditor(
                controller: controller,
                autofocus: true,
                imageProvider: (_) => null,
                placeholder: placeholder,
                semanticsLabel: 'Message',
              ),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pump();
}

Finder paragraph(String id) => find.byWidgetPredicate(
  (w) => w is ParagraphBlockView && w.key.toString().endsWith(' $id]'),
);

SemanticsNode nodeOf(WidgetTester tester, String id) =>
    tester.getSemantics(paragraph(id));

void perform(
  WidgetTester tester,
  SemanticsNode node,
  SemanticsAction action, [
  Object? args,
]) => node.owner!.performAction(node.id, action, args);

/// The checkbox of the checklist item [label].
SemanticsFinder box(String label) => find.semantics.byPredicate(
  (node) =>
      node.label == label &&
      node.getSemanticsData().flagsCollection.isChecked != CheckedState.none,
);

void main() {
  testWidgets('paragraphs are editable texts; the caret\'s has the '
      'selection', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, [p('a', 'hello'), p('b', 'world')]);
    controller.editor.setSelection(
      const DocSelection(
        base: DocPosition('b', 1),
        extent: DocPosition('b', 3),
      ),
    );
    await tester.pump();
    expect(
      nodeOf(tester, 'a'),
      isSemantics(
        isTextField: true,
        isMultiline: true,
        value: 'hello',
        isFocused: false,
        hasTapAction: true,
        hasSetSelectionAction: false,
      ),
    );
    final b = nodeOf(tester, 'b');
    expect(
      b,
      isSemantics(
        isTextField: true,
        value: 'world',
        isFocused: true,
        hasSetSelectionAction: true,
        hasMoveCursorForwardByCharacterAction: true,
      ),
    );
    expect(
      b.getSemanticsData().textSelection,
      const TextSelection(baseOffset: 1, extentOffset: 3),
    );
    expect(find.bySemanticsLabel('Message'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('actions: select, move the caret, activate', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, [p('a', 'hello'), p('b', 'world')]);
    controller.editor.setSelection(
      const DocSelection.collapsed(DocPosition('b', 0)),
    );
    await tester.pump();
    perform(tester, nodeOf(tester, 'b'), SemanticsAction.setSelection, {
      'base': 1,
      'extent': 4,
    });
    await tester.pump();
    expect(
      controller.selection,
      const DocSelection(
        base: DocPosition('b', 1),
        extent: DocPosition('b', 4),
      ),
    );
    perform(
      tester,
      nodeOf(tester, 'b'),
      SemanticsAction.moveCursorForwardByCharacter,
      false,
    );
    await tester.pump();
    expect(
      controller.selection,
      const DocSelection.collapsed(DocPosition('b', 4)),
    );
    // Activating another paragraph puts the caret there.
    perform(tester, nodeOf(tester, 'a'), SemanticsAction.tap);
    await tester.pump();
    expect(
      controller.selection,
      const DocSelection.collapsed(DocPosition('a', 5)),
    );
    expect(nodeOf(tester, 'a'), isSemantics(isFocused: true));
    semantics.dispose();
  });

  testWidgets('headings, list items, lines and the placeholder', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, [
      p('h', 'Title', BlockType.heading2),
      p('u', 'apples', BlockType.bulletList),
      p('n', 'first', BlockType.numberedList),
      const DividerBlock(id: 'hr'),
    ]);
    expect(nodeOf(tester, 'h'), isSemantics(isHeader: true));
    expect(nodeOf(tester, 'h').getSemanticsData().headingLevel, 2);
    expect(nodeOf(tester, 'u'), isSemantics(label: '•', value: 'apples'));
    expect(nodeOf(tester, 'n'), isSemantics(label: '1.', value: 'first'));
    expect(find.bySemanticsLabel('Horizontal line'), findsOneWidget);
    // The drawn bullet isn't read twice.
    expect(find.bySemanticsLabel('•'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('an empty editor reads its placeholder as a hint', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, [p('a', '')], placeholder: 'Write something');
    expect(
      nodeOf(tester, 'a'),
      isSemantics(isTextField: true, hint: 'Write something'),
    );
    semantics.dispose();
  });

  testWidgets('read-only: plain text, read with its bullet', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, [
      p('a', 'hello'),
      p('u', 'apples', BlockType.bulletList),
    ], readOnly: true);
    expect(
      nodeOf(tester, 'a'),
      isSemantics(label: 'hello', isTextField: false),
    );
    expect(nodeOf(tester, 'u'), isSemantics(label: '• apples'));
    semantics.dispose();
  });

  testWidgets('checklist boxes are checkboxes a screen reader ticks', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, [item('a', 'milk'), item('b', 'bread', checked: true)]);
    final milk = box('milk');
    expect(
      milk,
      isSemantics(hasCheckedState: true, isChecked: false, hasTapAction: true),
    );
    perform(tester, milk.evaluate().single, SemanticsAction.tap);
    await tester.pump();
    expect(controller.document.paragraph('a').checked, isTrue);
    semantics.dispose();
  });

  testWidgets('read-only boxes can\'t be ticked', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, [item('a', 'milk')], readOnly: true);
    expect(
      box('milk'),
      isSemantics(hasCheckedState: true, hasTapAction: false),
    );
    semantics.dispose();
  });

  testWidgets('the table size grid: grow it, then insert', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, [p('a', 'x')], toolbar: true);
    controller.editor.setSelection(
      const DocSelection.collapsed(DocPosition('a', 1)),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Insert table'));
    await tester.pumpAndSettle();
    final grid = find.semantics.byPredicate(
      (node) => node.label == 'Insert table' && node.value.isNotEmpty,
    );
    expect(grid, isSemantics(value: '1 × 1 table', hasIncreaseAction: true));
    for (var i = 0; i < 2; i++) {
      perform(tester, grid.evaluate().single, SemanticsAction.increase);
      await tester.pump();
    }
    expect(grid, isSemantics(value: '2 × 2 table'));
    perform(tester, grid.evaluate().single, SemanticsAction.tap);
    await tester.pumpAndSettle();
    final table = controller.document.blocks.whereType<TableBlock>().single;
    expect((table.rowCount, table.columnCount), (2, 2));
    semantics.dispose();
  });

  testWidgets('whole-text input updates (browsers with a screen reader) '
      'are applied as edits', (tester) async {
    await pump(tester, [p('a', 'hello'), p('b', 'world')]);
    controller.editor.setSelection(
      const DocSelection.collapsed(DocPosition('a', 5)),
    );
    await tester.pump();
    // What the input method holds now (with any invisible prefix).
    final text = tester.testTextInput.editingState!['text'] as String;
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: '${text}X',
        selection: TextSelection.collapsed(offset: text.length + 1),
      ),
    );
    await tester.pump();
    expect(controller.document.paragraph('a').text, 'helloX');
    expect(
      controller.selection,
      const DocSelection.collapsed(DocPosition('a', 6)),
    );
    // Backspace: the character before the caret goes.
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      ),
    );
    await tester.pump();
    expect(controller.document.paragraph('a').text, 'hello');
    expect(controller.document.paragraph('b').text, 'world');
  });
}
