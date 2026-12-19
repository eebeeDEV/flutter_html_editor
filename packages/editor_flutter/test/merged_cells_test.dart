import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

ParagraphBlock p(String id, [String text = '']) =>
    ParagraphBlock(id: id, text: text);

DocSelection caret(String id, int offset) =>
    DocSelection.collapsed(DocPosition(id, offset));

/// Cell `cell-<id>` holding paragraph [id] (with [id] as its text, unless
/// [empty]).
TableBlockCell cell(
  String id, {
  bool empty = false,
  int rowSpan = 1,
  int columnSpan = 1,
}) => TableBlockCell(
  id: 'cell-$id',
  blocks: [p(id, empty ? '' : id)],
  rowSpan: rowSpan,
  columnSpan: columnSpan,
);

/// 3 × 3, columns 100 wide; a1 merged over 2 × 2 unless [merged] is false.
TableBlock grid({bool merged = true}) => TableBlock(
  id: 't',
  columnWidths: const [100, 100, 100],
  rows: [
    [
      cell('a1', rowSpan: merged ? 2 : 1, columnSpan: merged ? 2 : 1),
      cell('a2', empty: merged),
      cell('a3'),
    ],
    [cell('b1', empty: merged), cell('b2', empty: merged), cell('b3')],
    [cell('c1'), cell('c2'), cell('c3')],
  ],
);

void main() {
  late PureEditorController controller;

  Future<void> pumpEditor(WidgetTester tester, TableBlock table) async {
    controller = PureEditorController(
      document: Document([p('x', 'before'), table, p('y', 'after')]),
    );
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              PureEditorToolbar(
                controller: controller,
                editorFocusNode: focus,
                collapsible: false,
              ),
              Expanded(
                child: PureEditor(
                  controller: controller,
                  focusNode: focus,
                  autofocus: true,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// The on-screen box of cell `cell-<id>`, padding included.
  Rect cellRect(WidgetTester tester, String id) {
    final element = tester.allElements.firstWhere(
      (e) => e.widget.key.toString().endsWith(' cell-$id]'),
    );
    final box = element.renderObject! as RenderBox;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  bool built(WidgetTester tester, String id) => tester.allElements.any(
    (e) => e.widget.key.toString().endsWith(' cell-$id]'),
  );

  testWidgets('a merged cell covers its rows and columns', (tester) async {
    await pumpEditor(tester, grid());
    final a1 = cellRect(tester, 'a1');
    final a3 = cellRect(tester, 'a3');
    final b3 = cellRect(tester, 'b3');
    final c1 = cellRect(tester, 'c1');
    expect(a1.width, 200);
    expect(a1.left, c1.left);
    expect(a1.right, a3.left);
    expect(a1.top, a3.top);
    expect(a1.bottom, b3.bottom);
    expect(c1.top, a1.bottom);
    for (final hidden in ['a2', 'b1', 'b2']) {
      expect(built(tester, hidden), isFalse, reason: hidden);
    }
  });

  testWidgets('rows grow to fit a tall merged cell', (tester) async {
    final tall = TableBlock(
      id: 't',
      columnWidths: const [100, 100],
      rows: [
        [
          TableBlockCell(
            id: 'cell-m',
            rowSpan: 2,
            blocks: [for (var i = 0; i < 6; i++) p('m$i', 'line $i')],
          ),
          cell('a2'),
        ],
        [cell('h', empty: true), cell('b2')],
      ],
    );
    await pumpEditor(tester, tall);
    final m = cellRect(tester, 'm');
    final a2 = cellRect(tester, 'a2');
    final b2 = cellRect(tester, 'b2');
    expect(m.height, greaterThan(a2.height * 3));
    // The second row takes what the first doesn't need.
    expect(b2.bottom, m.bottom);
    expect(b2.height, greaterThan(a2.height));
  });

  testWidgets('a click low in a merged cell goes into it', (tester) async {
    await pumpEditor(tester, grid());
    final a1 = cellRect(tester, 'a1');
    await tester.tapAt(Offset(a1.left + 150, a1.bottom - 4));
    await tester.pump(const Duration(milliseconds: 500));
    expect(controller.editor.selection.extent.blockId, 'a1');
  });

  testWidgets('down from a merged cell goes below its last row', (
    tester,
  ) async {
    await pumpEditor(tester, grid());
    controller.editor.setSelection(caret('a1', 1));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(controller.editor.selection.extent.blockId, 'c1');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(controller.editor.selection.extent.blockId, 'a1');
  });

  testWidgets('the table menu merges and splits cells', (tester) async {
    await pumpEditor(tester, grid(merged: false));
    controller.editor.setSelection(
      DocSelection(
        base: const DocPosition('a1', 0),
        extent: const DocPosition('b2', 2),
      ),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Table'));
    await tester.pumpAndSettle();
    final merge = find.byKey(const ValueKey('table-merge'));
    final split = find.byKey(const ValueKey('table-split'));
    expect(tester.widget<MenuItemButton>(split).onPressed, isNull);
    await tester.tap(merge);
    await tester.pumpAndSettle();
    final t = controller.editor.document.table('t');
    expect(t.cellAt(0, 0).rowSpan, 2);
    expect(t.cellAt(0, 0).columnSpan, 2);
    expect(t.cellAt(0, 0).text, 'a1\na2\nb1\nb2');
    expect(cellRect(tester, 'a1').width, 200);
    expect(built(tester, 'b2'), isFalse);

    await tester.tap(find.byTooltip('Table'));
    await tester.pumpAndSettle();
    expect(tester.widget<MenuItemButton>(merge).onPressed, isNull);
    await tester.tap(split);
    await tester.pumpAndSettle();
    expect(controller.editor.document.table('t').cells, hasLength(9));
    expect(cellRect(tester, 'a1').width, 100);
    expect(built(tester, 'b2'), isTrue);
  });
}
