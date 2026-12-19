import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ParagraphBlock p(String id, [String text = '']) =>
    ParagraphBlock(id: id, text: text);

DocSelection caret(String id, int offset) =>
    DocSelection.collapsed(DocPosition(id, offset));

TableBlockCell cell(String id) =>
    TableBlockCell(id: 'cell-$id', blocks: [p(id, id)]);

TableBlock grid({double borderWidth = 1}) => TableBlock(
  id: 't',
  borderWidth: borderWidth,
  rows: [
    [cell('a1'), cell('a2')],
    [cell('b1'), cell('b2')],
  ],
);

void main() {
  late PureEditorController controller;

  Future<void> pumpEditor(WidgetTester tester, TableBlock table) async {
    controller = PureEditorController(
      document: Document([p('x', 'before'), table, p('y', 'after')]),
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

  TableBlock table() => controller.editor.document.table('t');

  Future<void> openBorders(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Table'));
    await tester.pumpAndSettle();
    // The menu scrolls when it is taller than the window.
    await tester.ensureVisible(find.byKey(const ValueKey('table-borders')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('table-borders')));
    await tester.pumpAndSettle();
  }

  testWidgets('the table menu sets the width and colour of the lines', (
    tester,
  ) async {
    await pumpEditor(tester, grid());
    controller.editor.setSelection(caret('a2', 1));
    await tester.pump();

    await openBorders(tester);
    await tester.tap(find.byKey(const ValueKey('border-width-3')));
    await tester.pumpAndSettle();
    expect(table().borderWidth, 3);
    expect(controller.editor.selection, caret('a2', 1));

    await openBorders(tester);
    await tester.tap(find.byKey(const ValueKey('color-swatch-1565c0')));
    await tester.pumpAndSettle();
    expect(table().borderColor, 0x1565C0);
    expect(table().borderWidth, 3);

    await openBorders(tester);
    await tester.tap(find.byKey(const ValueKey('border-width-0')));
    await tester.pumpAndSettle();
    expect(table().hasBorder, isFalse);

    // A colour for a table without lines gives it thin ones.
    await openBorders(tester);
    await tester.tap(find.byKey(const ValueKey('color-swatch-000000')));
    await tester.pumpAndSettle();
    expect((table().borderWidth, table().borderColor), (1, 0x000000));

    controller.editor.undo();
    await tester.pump();
    expect(table().hasBorder, isFalse);
  });

  testWidgets('cells make room for thick lines', (tester) async {
    await pumpEditor(tester, grid(borderWidth: 0));
    final thin = tester.getRect(find.byType(TableBlockView));
    final a1 = tester.getTopLeft(
      find.byWidgetPredicate(
        (w) => w is ParagraphBlockView && w.key.toString().endsWith(' a1]'),
      ),
    );
    controller.editor.setSelection(caret('a1', 0));
    controller.editor.setTableBorder(width: 3);
    await tester.pump();
    final thick = tester.getRect(find.byType(TableBlockView));
    // Three lines across two rows, 3px each.
    expect(thick.height - thin.height, 9);
    final moved = tester.getTopLeft(
      find.byWidgetPredicate(
        (w) => w is ParagraphBlockView && w.key.toString().endsWith(' a1]'),
      ),
    );
    expect(moved - a1, const Offset(3, 3));
  });

  testWidgets('guide lines for a table without lines, not when read-only', (
    tester,
  ) async {
    await pumpEditor(tester, grid(borderWidth: 0));
    expect(
      tester.widget<TableBlockView>(find.byType(TableBlockView)).showGuides,
      isTrue,
    );
    controller.readOnly = true;
    await tester.pump();
    expect(
      tester.widget<TableBlockView>(find.byType(TableBlockView)).showGuides,
      isFalse,
    );
  });

  testWidgets('the table menu rounds the corners', (tester) async {
    await pumpEditor(tester, grid());
    controller.editor.setSelection(caret('b2', 0));
    await tester.pump();

    await openBorders(tester);
    await tester.tap(find.byKey(const ValueKey('corner-radius-12')));
    await tester.pumpAndSettle();
    expect(table().cornerRadius, 12);
    expect(controller.editor.selection, caret('b2', 0));
    expect(
      controller.toHtml(),
      contains(
        'border-collapse: separate; border-spacing: 0; '
        'border-radius: 12px',
      ),
    );

    await openBorders(tester);
    await tester.tap(find.byKey(const ValueKey('corner-radius-0')));
    await tester.pumpAndSettle();
    expect(table().cornerRadius, 0);
    expect(controller.toHtml(), contains('border-collapse: collapse'));
  });

  testWidgets('rounded tables with and without lines draw', (tester) async {
    for (final width in [0.0, 2.0]) {
      await pumpEditor(
        tester,
        grid(borderWidth: width).copyWith(cornerRadius: 16),
      );
      expect(tester.takeException(), isNull);
      // A click in a corner cell still reaches it.
      final b2 = find.byWidgetPredicate(
        (w) => w is ParagraphBlockView && w.key.toString().endsWith(' b2]'),
      );
      await tester.tapAt(tester.getCenter(b2));
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.editor.selection.extent.blockId, 'b2');
    }
  });
}
