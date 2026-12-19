import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

TableBlockCell cell(
  String id, {
  CellVerticalAlign align = CellVerticalAlign.top,
  int rowSpan = 1,
}) => TableBlockCell(
  id: 'cell-$id',
  blocks: [ParagraphBlock(id: id, text: id)],
  verticalAlign: align,
  rowSpan: rowSpan,
);

TableBlock grid({CellVerticalAlign b = CellVerticalAlign.top}) => TableBlock(
  id: 't',
  borderWidth: 0,
  rows: [
    [cell('a'), cell('b', align: b)],
    [cell('c'), cell('d')],
  ],
);

TableBlock parsedTable(String html) =>
    parseHtml(html).blocks.whereType<TableBlock>().single;

void main() {
  test("sets the caret's cell, one undo step", () {
    final e = Editor(
      document: Document([grid()]),
      selection: const DocSelection.collapsed(DocPosition('b', 0)),
    );
    expect(e.cellVerticalAlign, CellVerticalAlign.top);
    e.setCellVerticalAlign(CellVerticalAlign.middle);
    final t = e.document.table('t');
    expect(t.cellAt(0, 1).verticalAlign, CellVerticalAlign.middle);
    expect(t.cellAt(0, 0).verticalAlign, CellVerticalAlign.top);
    expect(e.cellVerticalAlign, CellVerticalAlign.middle);
    e.undo();
    expect(
      e.document.table('t').cellAt(0, 1).verticalAlign,
      CellVerticalAlign.top,
    );
  });

  test('sets every selected cell; mixed reads as null', () {
    final e = Editor(document: Document([grid(b: CellVerticalAlign.bottom)]));
    e.selectTableRows('t', 0);
    expect(e.cellVerticalAlign, isNull);
    e.setCellVerticalAlign(CellVerticalAlign.bottom);
    final t = e.document.table('t');
    expect(t.cellAt(0, 0).verticalAlign, CellVerticalAlign.bottom);
    expect(t.cellAt(1, 0).verticalAlign, CellVerticalAlign.top);
    expect(e.cellVerticalAlign, CellVerticalAlign.bottom);
  });

  test('outside a table: null, and nothing happens', () {
    final e = Editor(
      document: Document([ParagraphBlock(id: 'p', text: 'x'), grid()]),
      selection: const DocSelection.collapsed(DocPosition('p', 0)),
    );
    expect(e.cellVerticalAlign, isNull);
    e.setCellVerticalAlign(CellVerticalAlign.bottom);
    expect(e.canUndo, isFalse);
  });

  test('split cells keep the merged cell\'s alignment', () {
    final t = TableBlock(
      id: 't',
      rows: [
        [cell('a', align: CellVerticalAlign.middle, rowSpan: 2)],
        [TableBlockCell.empty(id: 'cell-x', paragraphId: 'x')],
      ],
    );
    final e = Editor(
      document: Document([t]),
      selection: const DocSelection.collapsed(DocPosition('a', 0)),
    );
    e.splitCells();
    final after = e.document.table('t');
    expect(after.cellAt(1, 0).verticalAlign, CellVerticalAlign.middle);
  });

  test('written only when not top, and read back', () {
    expect(serializeHtml(Document([grid()])), isNot(contains('vertical')));
    for (final align in CellVerticalAlign.values) {
      final html = serializeHtml(Document([grid(b: align)]));
      if (align != CellVerticalAlign.top) {
        expect(html, contains('<td style="vertical-align: ${align.name}">b'));
      }
      expect(parsedTable(html).cellAt(0, 1).verticalAlign, align);
    }
  });

  test('read from style, valign, or the row', () {
    final t = parsedTable(
      '<table>'
      '<tr valign="bottom"><td>a</td><td style="vertical-align: middle">b'
      '</td></tr>'
      '<tr><td valign="center">c</td><td style="vertical-align: baseline">d'
      '</td></tr>'
      '</table>',
    );
    expect(t.cellAt(0, 0).verticalAlign, CellVerticalAlign.bottom);
    expect(t.cellAt(0, 1).verticalAlign, CellVerticalAlign.middle);
    expect(t.cellAt(1, 0).verticalAlign, CellVerticalAlign.middle);
    expect(t.cellAt(1, 1).verticalAlign, CellVerticalAlign.top);
  });
}
