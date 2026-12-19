import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

ParagraphBlock item(String id, String text, {bool checked = false}) =>
    ParagraphBlock(
      id: id,
      text: text,
      format: BlockFormat(BlockType.checkList, 0, BlockAlignment.left, checked),
    );

Future<PureEditorController> pump(
  WidgetTester tester,
  List<Block> blocks, {
  bool readOnly = false,
}) async {
  final controller = PureEditorController(
    document: Document(blocks),
    readOnly: readOnly,
  );
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            PureEditorToolbar(controller: controller),
            Expanded(
              child: PureEditor(
                controller: controller,
                autofocus: true,
                imageProvider: (_) => null,
              ),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pump();
  return controller;
}

Finder textOf(String id) => find.byWidgetPredicate(
  (w) => w is ParagraphBlockView && w.key.toString().endsWith(' $id]'),
);

/// The middle of item [id]'s checkbox: in the marker column, beside its
/// first line.
Offset boxOf(WidgetTester tester, String id) {
  final text = tester.getRect(textOf(id));
  return Offset(text.left - 14, text.top + 10);
}

bool checked(PureEditorController c, String id) =>
    c.document.paragraph(id).checked;

void main() {
  testWidgets('a click on the box ticks the item, without moving the caret', (
    tester,
  ) async {
    final c = await pump(tester, [item('a', 'one'), item('b', 'two')]);
    c.editor.setSelection(const DocSelection.collapsed(DocPosition('b', 2)));
    await tester.pump();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: boxOf(tester, 'a'));
    await mouse.down(boxOf(tester, 'a'));
    await mouse.up();
    await tester.pump();
    expect(checked(c, 'a'), isTrue);
    expect(c.selection, const DocSelection.collapsed(DocPosition('b', 2)));
    // Again: unticked; one undo step each.
    await tester.pump(const Duration(milliseconds: 500));
    await mouse.down(boxOf(tester, 'a'));
    await mouse.up();
    await tester.pump();
    expect(checked(c, 'a'), isFalse);
    c.editor.undo();
    expect(checked(c, 'a'), isTrue);
    // A click on the text places the caret as usual.
    await tester.pump(const Duration(milliseconds: 500));
    await mouse.down(
      tester.getRect(textOf('a')).centerLeft + const Offset(2, 0),
    );
    await mouse.up();
    await tester.pump();
    expect(c.selection.extent.blockId, 'a');
    expect(checked(c, 'a'), isTrue);
  });

  testWidgets('a tap ticks it too', (tester) async {
    final c = await pump(tester, [item('a', 'one')]);
    await tester.tapAt(boxOf(tester, 'a'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(checked(c, 'a'), isTrue);
  });

  testWidgets('read-only, the box can\'t be ticked', (tester) async {
    final c = await pump(tester, [item('a', 'one')], readOnly: true);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: boxOf(tester, 'a'));
    await mouse.down(boxOf(tester, 'a'));
    await mouse.up();
    await tester.pump();
    expect(checked(c, 'a'), isFalse);
  });

  testWidgets('a ticked item is greyed and struck through', (tester) async {
    await pump(tester, [item('a', 'done', checked: true), item('b', 'todo')]);
    final done = tester.widget<ParagraphBlockView>(textOf('a')).style;
    final todo = tester.widget<ParagraphBlockView>(textOf('b')).style;
    expect(done.decoration, TextDecoration.lineThrough);
    expect(todo.decoration, isNot(TextDecoration.lineThrough));
  });

  testWidgets('Cmd/Ctrl+Enter ticks the item at the caret', (tester) async {
    final c = await pump(tester, [item('a', 'one')]);
    c.editor.setSelection(const DocSelection.collapsed(DocPosition('a', 1)));
    await tester.pump();
    final primary =
        defaultTargetPlatform == TargetPlatform.macOS ||
            defaultTargetPlatform == TargetPlatform.iOS
        ? LogicalKeyboardKey.meta
        : LogicalKeyboardKey.control;
    await tester.sendKeyDownEvent(primary);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(primary);
    await tester.pump();
    expect(checked(c, 'a'), isTrue);
    expect(c.document.length, 1);
  });

  testWidgets('toolbar: checklist button and horizontal line button', (
    tester,
  ) async {
    final c = await pump(tester, [ParagraphBlock(id: 'a', text: 'onetwo')]);
    c.editor.setSelection(const DocSelection.collapsed(DocPosition('a', 3)));
    await tester.pump();
    await tester.tap(find.byTooltip('Checklist'));
    await tester.pump();
    expect(c.document.paragraph('a').type, BlockType.checkList);
    await tester.tap(find.byTooltip('Checklist'));
    await tester.pump();
    expect(c.document.paragraph('a').type, BlockType.paragraph);

    await tester.tap(find.byTooltip('Horizontal line'));
    await tester.pump();
    expect(c.document.blocks.map((b) => b.runtimeType), [
      ParagraphBlock,
      DividerBlock,
      ParagraphBlock,
    ]);
    expect(find.byType(DividerBlockView), findsOneWidget);
  });

  testWidgets('a line spans the editor; the caret steps over it', (
    tester,
  ) async {
    final c = await pump(tester, [
      ParagraphBlock(id: 'a', text: 'above'),
      const DividerBlock(id: 'hr'),
      ParagraphBlock(id: 'b', text: 'below'),
    ]);
    final line = tester.getRect(find.byType(DividerBlockView));
    final above = tester.getRect(textOf('a'));
    final below = tester.getRect(textOf('b'));
    expect(line.top, greaterThanOrEqualTo(above.bottom));
    expect(line.bottom, lessThanOrEqualTo(below.top));
    expect(line.width, closeTo(above.width, 1));

    c.editor.setSelection(const DocSelection.collapsed(DocPosition('b', 0)));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(c.selection, const DocSelection.collapsed(DocPosition('hr', 1)));
    expect(
      tester
          .widget<DividerBlockView>(find.byType(DividerBlockView))
          .caretOffset,
      1,
    );

    // A click on its left half puts the caret before it.
    await tester.tapAt(line.centerLeft + const Offset(20, 0));
    await tester.pump(const Duration(milliseconds: 400));
    expect(c.selection, const DocSelection.collapsed(DocPosition('hr', 0)));
  });

  testWidgets('"---" then Enter makes a line', (tester) async {
    final c = await pump(tester, [ParagraphBlock(id: 'a')]);
    c.editor.setSelection(const DocSelection.collapsed(DocPosition('a', 0)));
    await tester.pump();
    for (final ch in '---'.split('')) {
      c.editor.insertText(ch);
    }
    await tester.pump();
    expect(find.byType(DividerBlockView), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.byType(DividerBlockView), findsOneWidget);
    expect(c.document.paragraph('a').text, '');
  });
}
