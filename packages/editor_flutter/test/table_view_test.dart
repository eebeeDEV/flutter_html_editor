import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'editor_view_test.dart' show sendDelta;

ParagraphBlock p(String id, [String text = '']) =>
    ParagraphBlock(id: id, text: text);

/// Cell `cell-<id>` holding paragraph [id], with [id] as its text.
TableBlockCell cell(String id) =>
    TableBlockCell(id: 'cell-$id', blocks: [p(id, id)]);

void main() {
  late PureEditorController controller;
  late FocusNode focus;

  /// "before" / table t (a1 a2 / b1 b2) / "after".
  Future<void> pumpEditor(
    WidgetTester tester, {
    bool toolbar = false,
    List<Block>? blocks,
  }) async {
    controller = PureEditorController(
      document: Document(
        blocks ??
            [
              p('x', 'before'),
              TableBlock(
                id: 't',
                rows: [
                  [cell('a1'), cell('a2')],
                  [cell('b1'), cell('b2')],
                ],
              ),
              p('y', 'after'),
            ],
      ),
    );
    focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              if (toolbar)
                PureEditorToolbar(
                  controller: controller,
                  editorFocusNode: focus,
                ),
              Expanded(
                child: PureEditor(
                  controller: controller,
                  focusNode: focus,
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
  }

  /// The on-screen box of cell (or paragraph) [id]: the editor keys each
  /// block's view with a GlobalKey labelled with the block id.
  Rect boxOf(WidgetTester tester, String id) {
    final element = tester.allElements.firstWhere(
      (e) =>
          e.widget is ParagraphBlockView &&
          e.widget.key.toString().endsWith(' $id]'),
    );
    final box = element.renderObject! as RenderBox;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> click(WidgetTester tester, Offset at, {Duration? time}) async {
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.down(at, timeStamp: time ?? Duration.zero);
    await gesture.up(timeStamp: time ?? Duration.zero);
    await tester.pump();
  }

  DocSelection caret(String id, int offset) =>
      DocSelection.collapsed(DocPosition(id, offset));

  testWidgets('shows the cells', (tester) async {
    await pumpEditor(tester);
    expect(find.byType(TableBlockView), findsOneWidget);
    expect(find.byType(ParagraphBlockView), findsNWidgets(6));
  });

  testWidgets('clicking a cell puts the caret there', (tester) async {
    await pumpEditor(tester);
    await click(tester, boxOf(tester, 'b2').centerRight - const Offset(1, 0));
    expect(controller.selection, caret('b2', 2));
    await click(
      tester,
      boxOf(tester, 'a1').centerLeft + const Offset(1, 0),
      time: const Duration(seconds: 1),
    );
    expect(controller.selection, caret('a1', 0));
  });

  testWidgets('clicking a cell\'s padding still lands in it', (tester) async {
    await pumpEditor(tester);
    final cell = boxOf(tester, 'a2');
    await click(tester, cell.bottomCenter + const Offset(0, 3));
    expect(controller.selection.extent.blockId, 'a2');
  });

  testWidgets('typing goes into the cell', (tester) async {
    await pumpEditor(tester);
    controller.editor.setSelection(caret('b1', 2));
    await tester.pump();
    await sendDelta(
      tester,
      oldText: 'b1',
      start: 2,
      end: 2,
      text: '!',
      caret: 3,
    );
    expect(controller.document.paragraph('b1').text, 'b1!');
    expect(controller.document.blocks.length, 3);
  });

  testWidgets('Enter adds a paragraph inside the cell; the row grows', (
    tester,
  ) async {
    await pumpEditor(tester);
    controller.editor.setSelection(caret('a1', 2));
    await tester.pump();
    final rowBelow = boxOf(tester, 'b1').top;
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    final blocks = controller.document.table('t').cellAt(0, 0).blocks;
    expect(blocks, hasLength(2));
    final added = boxOf(tester, blocks[1].id);
    expect(added.top, greaterThan(boxOf(tester, 'a1').bottom - 1));
    expect(boxOf(tester, 'b1').top, greaterThan(rowBelow));
  });

  group('a cell with a picture and two paragraphs', () {
    /// t: a1 holds "one", picture "i" (120 wide) and "two"; a2 holds "a2".
    Future<void> pumpPicture(WidgetTester tester) => pumpEditor(
      tester,
      blocks: [
        p('x', 'before'),
        TableBlock(
          id: 't',
          rows: [
            [
              TableBlockCell(
                id: 'cell-a1',
                blocks: [
                  p('one', 'one'),
                  ImageBlock(id: 'i', src: 'https://x.test/a.png', width: 120),
                  p('two', 'two'),
                ],
              ),
              cell('a2'),
            ],
            [cell('b1'), cell('b2')],
          ],
        ),
        p('y', 'after'),
      ],
    );

    Rect pictureBox(WidgetTester tester) =>
        tester.getRect(find.byType(ImageBlockView));

    testWidgets('shows the picture between the paragraphs', (tester) async {
      await pumpPicture(tester);
      final picture = pictureBox(tester);
      expect(picture.width, 120);
      expect(picture.top, greaterThanOrEqualTo(boxOf(tester, 'one').bottom));
      expect(boxOf(tester, 'two').top, greaterThanOrEqualTo(picture.bottom));
      // The row below starts under the whole cell.
      expect(boxOf(tester, 'b1').top, greaterThan(boxOf(tester, 'two').bottom));
    });

    testWidgets('clicking the picture selects it', (tester) async {
      await pumpPicture(tester);
      await click(tester, pictureBox(tester).center);
      expect(controller.editor.selectedImage?.id, 'i');
    });

    testWidgets('clicking the second paragraph puts the caret there', (
      tester,
    ) async {
      await pumpPicture(tester);
      await click(tester, boxOf(tester, 'two').centerLeft + const Offset(1, 0));
      expect(controller.selection, caret('two', 0));
    });

    testWidgets('clicking low in a short cell stays in that cell', (
      tester,
    ) async {
      await pumpPicture(tester);
      // a2 has one line, but its row is as tall as a1.
      final at = Offset(
        boxOf(tester, 'a2').center.dx,
        boxOf(tester, 'two').bottom - 1,
      );
      await click(tester, at);
      expect(controller.selection.extent.blockId, 'a2');
    });

    testWidgets('arrow down goes through the cell, then to the next row', (
      tester,
    ) async {
      await pumpPicture(tester);
      controller.editor.setSelection(caret('one', 1));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      expect(controller.selection.extent.blockId, 'i');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      expect(controller.selection.extent.blockId, 'two');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      expect(controller.selection.extent.blockId, 'b1');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      expect(controller.selection.extent.blockId, 'two');
    });

    testWidgets('text selected across the cell\'s blocks is drawn there', (
      tester,
    ) async {
      await pumpPicture(tester);
      controller.editor.setSelection(
        const DocSelection(
          base: DocPosition('one', 1),
          extent: DocPosition('two', 2),
        ),
      );
      await tester.pump();
      ParagraphBlockView view(String id) => tester.widget(
        find.byWidgetPredicate(
          (w) => w is ParagraphBlockView && w.key.toString().endsWith(' $id]'),
        ),
      );
      expect(view('one').selection, const TextRange(start: 1, end: 3));
      expect(view('two').selection, const TextRange(start: 0, end: 2));
      expect(
        tester.widget<ImageBlockView>(find.byType(ImageBlockView)).highlighted,
        isTrue,
      );
      expect(view('a2').selection, isNull);
    });
  });

  testWidgets('Tab and Shift+Tab move between cells', (tester) async {
    await pumpEditor(tester);
    controller.editor.setSelection(caret('a1', 0));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    expect(
      controller.selection,
      const DocSelection(
        base: DocPosition('a2', 0),
        extent: DocPosition('a2', 2),
      ),
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
    expect(controller.selection.extent.blockId, 'a1');
  });

  testWidgets('arrow down: into the table, down a column, out of it', (
    tester,
  ) async {
    await pumpEditor(tester);
    // From the end of "before" (a short word, so above the first column).
    controller.editor.setSelection(caret('x', 6));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(controller.selection.extent.blockId, 'a1');

    controller.editor.setSelection(caret('a2', 1));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(controller.selection.extent.blockId, 'b2');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(controller.selection.extent.blockId, 'y');
    // Back up in the same column (kept across up/down presses).
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    expect(controller.selection.extent.blockId, 'b2');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    expect(controller.selection.extent.blockId, 'a2');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    expect(controller.selection.extent.blockId, 'x');
  });

  testWidgets('dragging from cell to cell selects a block of cells', (
    tester,
  ) async {
    await pumpEditor(tester);
    final drag = await tester.startGesture(
      boxOf(tester, 'a1').center,
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveTo(boxOf(tester, 'b2').center);
    await drag.up();
    await tester.pump();
    final range = controller.document.cellRange(controller.selection)!;
    expect(
      [for (final c in range.cells) c.blocks.first.id],
      ['a1', 'a2', 'b1', 'b2'],
    );
    final view = tester.widget<TableBlockView>(find.byType(TableBlockView));
    expect(view.selectedCells, isNotNull);
  });

  testWidgets('dragging out of the table selects all of it', (tester) async {
    await pumpEditor(tester);
    final drag = await tester.startGesture(
      boxOf(tester, 'b1').center,
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveTo(boxOf(tester, 'y').centerRight);
    await drag.up();
    await tester.pump();
    expect(
      controller.selection,
      const DocSelection(
        base: DocPosition('t', 0),
        extent: DocPosition('y', 5),
      ),
    );
    final view = tester.widget<TableBlockView>(find.byType(TableBlockView));
    expect(view.highlighted, isTrue);
  });

  testWidgets('toolbar: pick a size in the grid to insert a table', (
    tester,
  ) async {
    await pumpEditor(tester, toolbar: true, blocks: [p('x', 'hello')]);
    controller.editor.setSelection(caret('x', 5));
    await tester.pump();
    await tester.tap(find.byTooltip('Insert table'));
    await tester.pumpAndSettle();
    final grid = find.byKey(const ValueKey('table-size-grid'));
    // The square in row 2, column 3 (18px squares, 3px gaps).
    final square = tester.getTopLeft(grid) + const Offset(2 * 21 + 9, 21 + 9);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: square);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(square);
    await tester.pump();
    expect(find.text('2 × 3 table'), findsOneWidget);
    await tester.tapAt(square);
    await tester.pumpAndSettle();
    final table = controller.document.blocks.whereType<TableBlock>().single;
    expect(table.rowCount, 2);
    expect(table.columnCount, 3);
    expect(controller.selection, caret(table.cellAt(0, 0).blocks.first.id, 0));
    expect(find.byTooltip('Table'), findsOneWidget); // the table menu
  });

  testWidgets('toolbar: rows, header and delete from the table menu', (
    tester,
  ) async {
    await pumpEditor(tester, toolbar: true);
    controller.editor.setSelection(caret('b1', 0));
    await tester.pump();

    Future<void> choose(String label) async {
      await tester.tap(find.byTooltip('Table'));
      await tester.pumpAndSettle();
      // The menu scrolls when it is taller than the window.
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await choose('Insert row below');
    expect(controller.document.table('t').rowCount, 3);
    await choose('Insert column left');
    expect(controller.document.table('t').columnCount, 3);
    await choose('Header row');
    expect(controller.document.table('t').headerRow, isTrue);
    await choose('Delete table');
    expect(controller.document.blocks.whereType<TableBlock>(), isEmpty);
    expect(focus.hasFocus, isTrue);
  });

  group('resizing', () {
    TableBlock table() => controller.document.table('t');
    Rect tableRect(WidgetTester tester) =>
        tester.getRect(find.byType(TableBlockView));
    Finder border(int b) => find.byKey(ValueKey('table-border-$b'));

    Future<void> drag(WidgetTester tester, Finder handle, double dx) async {
      final mouse = await tester.startGesture(
        tester.getCenter(handle),
        kind: PointerDeviceKind.mouse,
      );
      await mouse.moveBy(Offset(dx / 2, 0));
      await tester.pump();
      await mouse.moveBy(Offset(dx / 2, 0));
      await tester.pump();
      await mouse.up();
      await tester.pump();
    }

    testWidgets('a table without widths fills the page', (tester) async {
      await pumpEditor(tester);
      expect(table().columnWidths, isNull);
      expect(
        tableRect(tester).width,
        closeTo(tester.getSize(find.byType(ParagraphBlockView).first).width, 1),
      );
    });

    testWidgets('dragging a column border moves width between the two', (
      tester,
    ) async {
      await pumpEditor(tester);
      controller.editor.setSelection(caret('y', 2));
      await tester.pump();
      final half = tableRect(tester).width / 2;
      await drag(tester, border(0), -60);
      final widths = table().columnWidths!;
      expect(widths[0], closeTo(half - 60, 1));
      expect(widths[1], closeTo(half + 60, 1));
      // The drag didn't select text.
      expect(controller.selection, caret('y', 2));
      expect(boxOf(tester, 'a1').width, lessThan(boxOf(tester, 'a2').width));
      controller.editor.undo();
      await tester.pump();
      expect(table().columnWidths, isNull);
    });

    testWidgets('dragging the right edge resizes the whole table', (
      tester,
    ) async {
      await pumpEditor(tester);
      final before = tableRect(tester).width;
      await drag(tester, border(1), -200);
      final widths = table().columnWidths!;
      expect(widths[0], closeTo(widths[1], 1));
      expect(table().width, closeTo(before - 200, 2));
      expect(tableRect(tester).width, closeTo(before - 200, 2));
      // Not wider than the page, however far it is dragged.
      await drag(tester, border(1), 2000);
      expect(table().width, closeTo(before, 2));
    });

    testWidgets('a column stops at the minimum width', (tester) async {
      await pumpEditor(tester);
      await drag(tester, border(0), -2000);
      expect(table().columnWidths![0], TableBlock.minColumnWidth);
    });

    testWidgets('the pointer shows a column border can be dragged', (
      tester,
    ) async {
      await pumpEditor(tester);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(border(0)));
      await tester.pump();
      expect(
        RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
        SystemMouseCursors.resizeColumn,
      );
      await mouse.moveTo(boxOf(tester, 'a1').center);
      await tester.pump();
      expect(
        RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
        SystemMouseCursors.text,
      );
    });

    testWidgets('set widths are drawn; too wide ones shrink to fit', (
      tester,
    ) async {
      await pumpEditor(tester);
      controller.editor.setTableColumnWidths('t', [100, 150]);
      await tester.pump();
      expect(tableRect(tester).width, closeTo(250, 0.5));
      expect(boxOf(tester, 'a1').width, lessThan(100));
      // Clicking right of a narrow table puts the caret after it.
      await click(
        tester,
        Offset(tableRect(tester).right + 40, boxOf(tester, 'a1').center.dy),
      );
      expect(controller.selection, caret('t', 1));
      controller.editor.setTableColumnWidths('t', [3000, 1000]);
      await tester.pump();
      final page = tester.getSize(find.byType(PureEditor)).width;
      expect(tableRect(tester).width, lessThanOrEqualTo(page));
      expect(
        boxOf(tester, 'a1').width / boxOf(tester, 'a2').width,
        closeTo(3, 0.2),
      );
    });
  });
}
