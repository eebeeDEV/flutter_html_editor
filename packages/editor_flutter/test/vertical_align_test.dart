import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Row 0: a short cell [a] beside a tall one (four lines).
TableBlock table({CellVerticalAlign align = CellVerticalAlign.top}) =>
    TableBlock(
      id: 't',
      rows: [
        [
          TableBlockCell(
            id: 'cell-a',
            blocks: [ParagraphBlock(id: 'a', text: 'short')],
            verticalAlign: align,
          ),
          TableBlockCell(
            id: 'cell-b',
            blocks: [
              for (var i = 0; i < 4; i++)
                ParagraphBlock(id: 'b$i', text: 'line $i'),
            ],
          ),
        ],
      ],
    );

void main() {
  late PureEditorController controller;

  Future<void> pumpEditor(WidgetTester tester, TableBlock t) async {
    controller = PureEditorController(
      document: Document([ParagraphBlock(id: 'x', text: 'before'), t]),
    );
    addTearDown(controller.dispose);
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

  Finder paragraph(String id) => find.byWidgetPredicate(
    (w) => w is ParagraphBlockView && w.key.toString().endsWith(' $id]'),
  );

  /// How far cell a's text sits from the top of the table, and the room
  /// left below it.
  (double above, double below) gaps(WidgetTester tester) {
    final text = tester.getRect(paragraph('a'));
    final grid = tester.getRect(find.byType(TableBlockView));
    return (text.top - grid.top, grid.bottom - text.bottom);
  }

  testWidgets('top, middle and bottom', (tester) async {
    await pumpEditor(tester, table());
    final (topAbove, topBelow) = gaps(tester);
    expect(topBelow, greaterThan(topAbove + 40));

    await pumpEditor(tester, table(align: CellVerticalAlign.middle));
    final (midAbove, midBelow) = gaps(tester);
    expect((midAbove - midBelow).abs(), lessThan(2));

    await pumpEditor(tester, table(align: CellVerticalAlign.bottom));
    final (bottomAbove, bottomBelow) = gaps(tester);
    expect(bottomAbove, closeTo(topBelow, 1));
    expect(bottomBelow, closeTo(topAbove, 1));
  });

  testWidgets('a click above bottom-aligned text stays in that cell', (
    tester,
  ) async {
    await pumpEditor(tester, table(align: CellVerticalAlign.bottom));
    final text = tester.getRect(paragraph('a'));
    final grid = tester.getRect(find.byType(TableBlockView));
    await tester.tapAt(
      Offset(text.center.dx, grid.top + 12),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(controller.selection.extent.blockId, 'a');
  });

  testWidgets('the table menu sets it', (tester) async {
    await pumpEditor(tester, table());
    controller.editor.setSelection(
      const DocSelection.collapsed(DocPosition('a', 2)),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('Table'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('table-vertical-align')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('vertical-align-middle')).first);
    await tester.pumpAndSettle();

    expect(
      controller.document.table('t').cellAt(0, 0).verticalAlign,
      CellVerticalAlign.middle,
    );
    expect(
      controller.selection,
      const DocSelection.collapsed(DocPosition('a', 2)),
    );
    final (above, below) = gaps(tester);
    expect((above - below).abs(), lessThan(2));
  });
}
