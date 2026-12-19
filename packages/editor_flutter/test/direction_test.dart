import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

late PureEditorController controller;

Future<void> pump(
  WidgetTester tester,
  List<Block> blocks, {
  TextDirection app = TextDirection.ltr,
  bool toolbar = false,
}) async {
  controller = PureEditorController(document: Document(blocks));
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Directionality(
        textDirection: app,
        child: Scaffold(
          body: Column(
            children: [
              if (toolbar)
                PureEditorToolbar(controller: controller, collapsible: false),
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
    ),
  );
  await tester.pump();
}

RenderParagraphBlock renderOf(WidgetTester tester, String id) =>
    tester.renderObject<RenderParagraphBlock>(
      find.descendant(
        of: find.byType(PureEditor),
        matching: find.byWidgetPredicate(
          (w) =>
              w is ParagraphBlockView &&
              w.content == controller.document.paragraph(id).content,
        ),
      ),
    );

/// The caret's place on screen at [offset] in block [id].
Offset caretAt(WidgetTester tester, String id, int offset) {
  final box = renderOf(tester, id);
  return box.localToGlobal(box.caretRect(offset).center);
}

Rect lineOf(WidgetTester tester, String id) {
  final box = renderOf(tester, id);
  return box.localToGlobal(Offset.zero) & box.size;
}

ParagraphBlock p(
  String id,
  String text, {
  BlockType type = BlockType.paragraph,
  BlockDirection direction = BlockDirection.auto,
}) => ParagraphBlock(
  id: id,
  text: text,
  format: BlockFormat(type, 0, BlockAlignment.start, false, direction),
);

void main() {
  testWidgets('Hebrew runs right to left: the caret starts at the right', (
    tester,
  ) async {
    await pump(tester, [p('a', 'hello'), p('b', 'שלום עולם')]);
    final ltr = lineOf(tester, 'a');
    final rtl = lineOf(tester, 'b');
    expect(caretAt(tester, 'a', 0).dx, lessThan(ltr.left + 5));
    expect(caretAt(tester, 'b', 0).dx, greaterThan(rtl.right - 5));
    // Further into the text is further left.
    expect(caretAt(tester, 'b', 4).dx, lessThan(caretAt(tester, 'b', 0).dx));
  });

  testWidgets('the arrows move the way the text runs', (tester) async {
    await pump(tester, [p('a', 'שלום')]);
    controller.editor.setSelection(
      DocSelection.collapsed(const DocPosition('a', 1)),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(controller.selection.extent.offset, 2);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(controller.selection.extent.offset, 0);
  });

  testWidgets('list markers and quote bars on the right', (tester) async {
    await pump(tester, [
      p('a', 'one', type: BlockType.bulletList, direction: BlockDirection.rtl),
      p('b', 'two', type: BlockType.bulletList),
    ]);
    final bullets = find.text('•');
    expect(bullets, findsNWidgets(2));
    final rtlBullet = tester.getCenter(bullets.first);
    final ltrBullet = tester.getCenter(bullets.last);
    expect(rtlBullet.dx, greaterThan(lineOf(tester, 'a').right));
    expect(ltrBullet.dx, lessThan(lineOf(tester, 'b').left));
  });

  testWidgets('a right-to-left checklist box is clicked on the right', (
    tester,
  ) async {
    await pump(tester, [p('a', 'לקנות חלב', type: BlockType.checkList)]);
    final line = lineOf(tester, 'a');
    await tester.tapAt(Offset(line.right + 14, line.top + 10));
    await tester.pump(const Duration(milliseconds: 400));
    expect(controller.document.paragraph('a').checked, isTrue);
  });

  testWidgets('an app that runs right to left: empty lines too', (
    tester,
  ) async {
    await pump(tester, [p('a', ''), p('b', 'hello')], app: TextDirection.rtl);
    expect(controller.editor.defaultDirection, BlockDirection.rtl);
    expect(
      caretAt(tester, 'a', 0).dx,
      greaterThan(lineOf(tester, 'a').right - 5),
    );
    // English still runs left to right.
    expect(caretAt(tester, 'b', 0).dx, lessThan(lineOf(tester, 'b').left + 5));
  });

  testWidgets('the toolbar button switches the direction', (tester) async {
    await pump(tester, [p('a', 'hello')], toolbar: true);
    controller.editor.setSelection(
      DocSelection.collapsed(const DocPosition('a', 0)),
    );
    await tester.pump();
    final button = find.byKey(const ValueKey('toolbar-text-direction'));
    await tester.tap(button);
    await tester.pump();
    expect(
      controller.document.paragraph('a').format.direction,
      BlockDirection.rtl,
    );
    // English in a right-to-left line: the word sits at the right.
    expect(
      caretAt(tester, 'a', 0).dx,
      greaterThan(lineOf(tester, 'a').center.dx),
    );
    // The alignment button shows the start side: right.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('toolbar-align')),
        matching: find.byIcon(Icons.format_align_right),
      ),
      findsOneWidget,
    );
    await tester.tap(button);
    await tester.pump();
    expect(
      controller.document.paragraph('a').format.direction,
      BlockDirection.ltr,
    );
  });
}
