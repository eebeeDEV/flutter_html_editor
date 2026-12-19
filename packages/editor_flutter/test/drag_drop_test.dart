import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late PureEditorController controller;

  Future<void> pumpEditor(WidgetTester tester) async {
    controller = PureEditorController(
      document: Document([
        ParagraphBlock(id: 'a', text: 'Hello brave world'),
        ParagraphBlock(id: 'b', text: 'Second line'),
        const ImageBlock(
          id: 'i',
          src: 'https://x.test/a.png',
          alt: 'cat',
          width: 120,
          align: ImageAlign.left,
        ),
        ParagraphBlock(id: 'c', text: 'Last line'),
      ]),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PureEditor(
            key: UniqueKey(),
            controller: controller,
            autofocus: true,
            imageProvider: (_) => null,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Finder blockView(String id) => find.byWidgetPredicate(
    (w) =>
        (w is ParagraphBlockView || w is ImageBlockView) &&
        w.key.toString().endsWith(' $id]'),
  );

  /// The middle of the caret at [offset] of paragraph [id], on screen.
  Offset caretAt(WidgetTester tester, String id, int offset) {
    final box = tester.renderObject<RenderParagraphBlock>(blockView(id));
    return box.localToGlobal(box.caretRect(offset).center);
  }

  Future<TestGesture> press(WidgetTester tester, Offset at) async {
    final gesture = await tester.startGesture(
      at,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    return gesture;
  }

  Future<void> dragTo(
    WidgetTester tester,
    TestGesture gesture,
    Offset to,
  ) async {
    await gesture.moveTo(to - const Offset(0, 6));
    await tester.pump();
    await gesture.moveTo(to);
    await tester.pump();
  }

  void selectBrave() => controller.editor.setSelection(
    const DocSelection(base: DocPosition('a', 6), extent: DocPosition('a', 12)),
  );

  testWidgets('drags selected text to another paragraph', (tester) async {
    await pumpEditor(tester);
    selectBrave();
    await tester.pump();
    final gesture = await press(tester, caretAt(tester, 'a', 8));
    // Pressing keeps the selection.
    expect(controller.editor.selectedText, 'brave ');
    await dragTo(tester, gesture, caretAt(tester, 'b', 6));
    // A drop caret shows where it would go.
    final target = tester.widget<ParagraphBlockView>(blockView('b'));
    expect(target.caretOffset, 6);
    expect(target.showCaret, isTrue);
    await gesture.up();
    await tester.pump();
    expect(controller.document.paragraph('a').text, 'Hello world');
    expect(controller.document.paragraph('b').text, 'Secondbrave  line');
    expect(controller.editor.selectedText, 'brave ');
    controller.editor.undo();
    expect(controller.document.paragraph('a').text, 'Hello brave world');
    expect(controller.document.paragraph('b').text, 'Second line');
  });

  testWidgets('with Alt held, copies', (tester) async {
    await pumpEditor(tester);
    selectBrave();
    await tester.pump();
    final gesture = await press(tester, caretAt(tester, 'a', 8));
    await dragTo(tester, gesture, caretAt(tester, 'c', 0));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await gesture.up();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pump();
    expect(controller.document.paragraph('a').text, 'Hello brave world');
    expect(controller.document.paragraph('c').text, 'brave Last line');
  });

  testWidgets('a click in the selection without dragging places the caret', (
    tester,
  ) async {
    await pumpEditor(tester);
    selectBrave();
    await tester.pump();
    final gesture = await press(tester, caretAt(tester, 'a', 8));
    await gesture.up();
    await tester.pump();
    expect(
      controller.selection,
      const DocSelection.collapsed(DocPosition('a', 8)),
    );
    expect(controller.document.paragraph('a').text, 'Hello brave world');
  });

  testWidgets('a tiny movement is still a click', (tester) async {
    await pumpEditor(tester);
    selectBrave();
    await tester.pump();
    final from = caretAt(tester, 'a', 8);
    final gesture = await press(tester, from);
    await gesture.moveTo(from + const Offset(1, 0));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(controller.selection.isCollapsed, isTrue);
    expect(controller.document.paragraph('a').text, 'Hello brave world');
  });

  testWidgets('dragging outside the selection still selects', (tester) async {
    await pumpEditor(tester);
    selectBrave();
    await tester.pump();
    final gesture = await press(tester, caretAt(tester, 'b', 0));
    await dragTo(tester, gesture, caretAt(tester, 'b', 6));
    await gesture.up();
    await tester.pump();
    expect(controller.editor.selectedText, 'Second');
    expect(controller.document.paragraph('a').text, 'Hello brave world');
  });

  testWidgets('drags a picture, selected by the press, elsewhere', (
    tester,
  ) async {
    await pumpEditor(tester);
    final picture = tester.getCenter(blockView('i'));
    final gesture = await press(tester, picture);
    expect(controller.editor.selectedImage?.id, 'i');
    await dragTo(tester, gesture, caretAt(tester, 'a', 5));
    await gesture.up();
    await tester.pump();
    final blocks = controller.document.blocks;
    expect(blocks.map((b) => b is ParagraphBlock ? b.text : '[img]'), [
      'Hello',
      '[img]',
      ' brave world',
      'Second line',
      'Last line',
    ]);
    expect(controller.editor.selectedImage, isNotNull);
  });

  testWidgets('read-only: no dragging', (tester) async {
    await pumpEditor(tester);
    controller.readOnly = true;
    selectBrave();
    await tester.pump();
    final gesture = await press(tester, caretAt(tester, 'a', 8));
    await dragTo(tester, gesture, caretAt(tester, 'b', 6));
    await gesture.up();
    await tester.pump();
    expect(controller.document.paragraph('a').text, 'Hello brave world');
  });
}
