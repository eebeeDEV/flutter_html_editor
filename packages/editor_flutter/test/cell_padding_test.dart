import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

TableBlockCell cell(String id) => TableBlockCell(
  id: 'cell-$id',
  blocks: [ParagraphBlock(id: id, text: id)],
);

void main() {
  late PureEditorController controller;

  Future<void> pumpEditor(WidgetTester tester, {double? padding}) async {
    controller = PureEditorController(
      document: Document([
        ParagraphBlock(id: 'x', text: 'before'),
        TableBlock(
          id: 't',
          borderWidth: 0,
          cellPadding: padding,
          rows: [
            [cell('a1'), cell('a2')],
            [cell('b1'), cell('b2')],
          ],
        ),
      ]),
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

  /// Where cell a1's text starts, from the table's corner.
  Offset inset(WidgetTester tester) {
    final text = find.byWidgetPredicate(
      (w) => w is ParagraphBlockView && w.key.toString().endsWith(' a1]'),
    );
    return tester.getTopLeft(text) -
        tester.getTopLeft(find.byType(TableBlockView));
  }

  testWidgets("the editor's own padding until one is set", (tester) async {
    await pumpEditor(tester);
    const own = PureEditorStyles();
    expect(
      inset(tester),
      Offset(own.tableCellPadding.left, own.tableCellPadding.top),
    );
  });

  testWidgets("a table's padding on every side", (tester) async {
    await pumpEditor(tester, padding: 16);
    expect(inset(tester), const Offset(16, 16));
  });

  testWidgets('the table menu sets and resets it', (tester) async {
    await pumpEditor(tester);
    controller.editor.setSelection(
      const DocSelection.collapsed(DocPosition('b2', 1)),
    );
    await tester.pump();

    Future<void> choose(String key) async {
      await tester.tap(find.byTooltip('Table'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('table-cell-padding')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(key)).first);
      await tester.pumpAndSettle();
    }

    await choose('cell-padding-12');
    expect(controller.document.table('t').cellPadding, 12);
    expect(inset(tester), const Offset(12, 12));
    expect(
      controller.selection,
      const DocSelection.collapsed(DocPosition('b2', 1)),
    );

    await choose('cell-padding-0');
    expect(controller.document.table('t').cellPadding, 0);
    expect(inset(tester), Offset.zero);

    await choose('cell-padding-default');
    expect(controller.document.table('t').cellPadding, isNull);
  });
}
