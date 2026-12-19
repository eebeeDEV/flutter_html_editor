import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget host(PureEditorController controller) => Directionality(
  textDirection: TextDirection.ltr,
  child: DefaultTextStyle(
    style: const TextStyle(fontSize: 16, color: Color(0xFF000000)),
    child: PureEditor(controller: controller),
  ),
);

/// Global position of the character boundary [offset] in block [index].
Offset at(WidgetTester tester, int index, int offset) {
  final box = tester.renderObject<RenderParagraphBlock>(
    find.byType(ParagraphBlockView).at(index),
  );
  return box.localToGlobal(box.caretRect(offset).center);
}

Future<void> click(
  WidgetTester tester,
  Offset position, {
  Duration time = Duration.zero,
}) async {
  final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await gesture.down(position, timeStamp: time);
  await gesture.up(timeStamp: time);
  await tester.pump();
}

DocSelection range(String id, int start, int end) =>
    DocSelection(base: DocPosition(id, start), extent: DocPosition(id, end));

void main() {
  testWidgets('single click places the caret; typing goes there', (
    tester,
  ) async {
    final controller = PureEditorController.fromPlainText('hello world');
    await tester.pumpWidget(host(controller));
    await click(tester, at(tester, 0, 5));
    expect(
      controller.selection,
      const DocSelection.collapsed(DocPosition('p0', 5)),
    );
  });

  testWidgets('double click selects the word; typing replaces it', (
    tester,
  ) async {
    final controller = PureEditorController.fromPlainText('hello world again');
    await tester.pumpWidget(host(controller));
    // Near the end of "world", where a single click lands before "d".
    final p = at(tester, 0, 10);
    await click(tester, p);
    await click(tester, p, time: const Duration(milliseconds: 150));
    expect(controller.selection, range('p0', 6, 11));

    controller.editor.insertText('there');
    expect(controller.document.toPlainText(), 'hello there again');
  });

  testWidgets('slow second click is a new single click', (tester) async {
    final controller = PureEditorController.fromPlainText('hello world');
    await tester.pumpWidget(host(controller));
    final p = at(tester, 0, 8);
    await click(tester, p);
    await click(tester, p, time: const Duration(seconds: 1));
    expect(controller.selection.isCollapsed, isTrue);
  });

  testWidgets('triple click selects the paragraph', (tester) async {
    final controller = PureEditorController.fromPlainText('one two\nthree');
    await tester.pumpWidget(host(controller));
    final p = at(tester, 0, 1);
    for (var i = 0; i < 3; i++) {
      await click(tester, p, time: Duration(milliseconds: 100 * i));
    }
    expect(controller.selection, range('p0', 0, 7));
  });

  testWidgets('double click + drag extends by whole words, both ways', (
    tester,
  ) async {
    final controller = PureEditorController.fromPlainText('alpha beta gamma');
    await tester.pumpWidget(host(controller));
    final beta = at(tester, 0, 7);
    await click(tester, beta);
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.down(beta, timeStamp: const Duration(milliseconds: 100));
    await tester.pump();
    expect(controller.selection, range('p0', 6, 10));

    await gesture.moveTo(at(tester, 0, 13)); // inside "gamma"
    await tester.pump();
    expect(controller.selection, range('p0', 6, 16));

    await gesture.moveTo(at(tester, 0, 2)); // inside "alpha"
    await tester.pump();
    expect(controller.selection, range('p0', 10, 0));
    await gesture.up();
  });

  testWidgets('click + drag selects characters across paragraphs', (
    tester,
  ) async {
    final controller = PureEditorController.fromPlainText('first\nsecond');
    await tester.pumpWidget(host(controller));
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.down(at(tester, 0, 2));
    await gesture.moveTo(at(tester, 1, 3));
    await gesture.up();
    await tester.pump();
    expect(
      controller.selection,
      const DocSelection(
        base: DocPosition('p0', 2),
        extent: DocPosition('p1', 3),
      ),
    );
  });
}
