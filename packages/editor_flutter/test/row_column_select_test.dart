import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

TableBlockCell cell(String id) => TableBlockCell(
  id: 'cell-$id',
  blocks: [ParagraphBlock(id: id, text: id)],
);

void main() {
  late PureEditorController controller;

  Future<void> pumpEditor(WidgetTester tester, {bool readOnly = false}) async {
    controller = PureEditorController(
      readOnly: readOnly,
      document: Document([
        ParagraphBlock(id: 'x', text: 'before'),
        TableBlock(
          id: 't',
          rows: [
            [cell('a1'), cell('a2'), cell('a3')],
            [cell('b1'), cell('b2'), cell('b3')],
            [cell('c1'), cell('c2'), cell('c3')],
          ],
        ),
        ParagraphBlock(id: 'y', text: 'after'),
      ]),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PureEditor(controller: controller, autofocus: true),
        ),
      ),
    );
    await tester.pump();
  }

  Finder paragraph(String id) => find.byWidgetPredicate(
    (w) => w is ParagraphBlockView && w.key.toString().endsWith(' $id]'),
  );

  Rect table(WidgetTester tester) =>
      tester.getRect(find.byType(TableBlockView));

  /// Just left of the row holding [id].
  Offset beside(WidgetTester tester, String id) =>
      Offset(table(tester).left - 6, tester.getCenter(paragraph(id)).dy);

  /// Just above the column holding [id].
  Offset above(WidgetTester tester, String id) =>
      Offset(tester.getCenter(paragraph(id)).dx, table(tester).top - 6);

  (int, int, int, int)? selectedCells() {
    final r = controller.document.cellRange(controller.selection);
    return r == null
        ? null
        : (r.firstRow, r.lastRow, r.firstColumn, r.lastColumn);
  }

  Future<void> click(WidgetTester tester, Offset at) async {
    await tester.tapAt(at, kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 600));
  }

  testWidgets('a click beside a row selects it', (tester) async {
    await pumpEditor(tester);
    await click(tester, beside(tester, 'b2'));
    expect(selectedCells(), (1, 1, 0, 2));
  });

  testWidgets('a click above a column selects it', (tester) async {
    await pumpEditor(tester);
    await click(tester, above(tester, 'a3'));
    expect(selectedCells(), (0, 2, 2, 2));
  });

  testWidgets('dragging along the strip selects several rows', (tester) async {
    await pumpEditor(tester);
    final gesture = await tester.startGesture(
      beside(tester, 'a1'),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await gesture.moveTo(beside(tester, 'c1'));
    await tester.pump();
    expect(selectedCells(), (0, 2, 0, 2));
    await gesture.up();
    await tester.pump();
  });

  testWidgets('Shift-click adds columns', (tester) async {
    await pumpEditor(tester);
    await click(tester, above(tester, 'a1'));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await click(tester, above(tester, 'a2'));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
    expect(selectedCells(), (0, 2, 0, 1));
  });

  testWidgets('a tap with a finger selects the row', (tester) async {
    await pumpEditor(tester);
    await tester.tapAt(beside(tester, 'c3'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(selectedCells(), (2, 2, 0, 2));
  });

  testWidgets('also when read-only, to copy', (tester) async {
    await pumpEditor(tester, readOnly: true);
    await click(tester, beside(tester, 'a1'));
    expect(selectedCells(), (0, 0, 0, 2));
  });

  testWidgets('a click in a cell still places the caret', (tester) async {
    await pumpEditor(tester);
    await click(tester, tester.getCenter(paragraph('b2')));
    expect(controller.selection.isCollapsed, isTrue);
    expect(controller.selection.extent.blockId, 'b2');
  });

  testWidgets('the pointer points at the row or column', (tester) async {
    await pumpEditor(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    MouseCursor cursor() =>
        RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1)!;

    await mouse.addPointer(location: tester.getCenter(paragraph('b2')));
    await tester.pump();
    expect(cursor(), SystemMouseCursors.text);
    await mouse.moveTo(beside(tester, 'b2'));
    await tester.pump();
    expect(cursor(), SystemMouseCursors.resizeRight);
    await mouse.moveTo(above(tester, 'a2'));
    await tester.pump();
    expect(cursor(), SystemMouseCursors.resizeDown);
  });
}
