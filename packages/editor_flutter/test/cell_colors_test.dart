import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ParagraphBlock p(String id, [String text = '']) =>
    ParagraphBlock(id: id, text: text);

DocSelection caret(String id, int offset) =>
    DocSelection.collapsed(DocPosition(id, offset));

TableBlockCell cell(String id, {int? background}) =>
    TableBlockCell(id: 'cell-$id', blocks: [p(id, id)], background: background);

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

  /// The colour drawn behind cell `cell-<id>`, or null.
  Color? backgroundOf(WidgetTester tester, String id) {
    final keyed = find.byWidgetPredicate(
      (w) => w.key.toString().endsWith(' cell-$id]'),
    );
    final boxes = find.ancestor(of: keyed, matching: find.byType(ColoredBox));
    for (final box in tester.widgetList<ColoredBox>(boxes)) {
      if (box.color.a == 1) return box.color;
    }
    return null;
  }

  TableBlock grid({int? a1}) => TableBlock(
    id: 't',
    rows: [
      [cell('a1', background: a1), cell('a2')],
      [cell('b1'), cell('b2')],
    ],
  );

  testWidgets('a cell is drawn in its colour', (tester) async {
    await pumpEditor(tester, grid(a1: 0xFFF9C4));
    expect(backgroundOf(tester, 'a1'), const Color(0xFFFFF9C4));
    expect(backgroundOf(tester, 'a2'), isNull);
  });

  testWidgets('the table menu sets and clears a cell colour', (tester) async {
    await pumpEditor(tester, grid());
    controller.editor.setSelection(caret('a2', 1));
    await tester.pump();

    Future<void> openCellColors() async {
      await tester.tap(find.byTooltip('Table'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('table-cell-color')));
      await tester.pumpAndSettle();
    }

    await openCellColors();
    await tester.tap(find.byKey(const ValueKey('color-swatch-c8e6c9')));
    await tester.pumpAndSettle();
    expect(
      controller.editor.document.table('t').cellAt(0, 1).background,
      0xC8E6C9,
    );
    expect(backgroundOf(tester, 'a2'), const Color(0xFFC8E6C9));
    expect(controller.editor.selection, caret('a2', 1));

    await openCellColors();
    await tester.tap(find.byKey(const ValueKey('cell-color-none')));
    await tester.pumpAndSettle();
    expect(
      controller.editor.document.table('t').cellAt(0, 1).background,
      isNull,
    );
    expect(backgroundOf(tester, 'a2'), isNull);
  });

  testWidgets('outside a table the cell colour item is disabled', (
    tester,
  ) async {
    await pumpEditor(tester, grid());
    controller.editor.setSelection(
      const DocSelection(
        base: DocPosition('t', 0),
        extent: DocPosition('t', 1),
      ),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Table'));
    await tester.pumpAndSettle();
    final item = tester.widget<SubmenuButton>(
      find.byKey(const ValueKey('table-cell-color')),
    );
    expect(item.menuChildren, isEmpty);
  });
}
