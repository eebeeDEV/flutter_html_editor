import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

TableBlockCell cell(String id) => TableBlockCell(
  id: 'cell-$id',
  blocks: [ParagraphBlock(id: id, text: id)],
);

TableBlock grid({double? padding}) => TableBlock(
  id: 't',
  borderWidth: 0,
  cellPadding: padding,
  rows: [
    [cell('a'), cell('b')],
  ],
);

TableBlock parsedTable(String html) =>
    parseHtml(html).blocks.whereType<TableBlock>().single;

void main() {
  test('setTableCellPadding sets and clears it, one undo step each', () {
    final e = Editor(
      document: Document([grid()]),
      selection: const DocSelection.collapsed(DocPosition('a', 0)),
    );
    e.setTableCellPadding(12);
    expect(e.document.table('t').cellPadding, 12);
    e.setTableCellPadding(null);
    expect(e.document.table('t').cellPadding, isNull);
    e.undo();
    expect(e.document.table('t').cellPadding, 12);
    e.undo();
    expect(e.document.table('t').cellPadding, isNull);
    expect(() => e.setTableCellPadding(-1), throwsArgumentError);
  });

  test('kept when rows and columns change', () {
    final e = Editor(
      document: Document([grid(padding: 4)]),
      selection: const DocSelection.collapsed(DocPosition('a', 0)),
    );
    e.insertTableRow(below: true);
    e.insertTableColumn(after: true);
    expect(e.document.table('t').cellPadding, 4);
  });

  test('written on every cell, only when set', () {
    expect(serializeHtml(Document([grid()])), isNot(contains('padding')));
    final html = serializeHtml(Document([grid(padding: 6)]));
    expect(html, contains('<td style="padding: 6px">a</td>'));
    expect(html, contains('<td style="padding: 6px">b</td>'));
  });

  test('round trip', () {
    for (final padding in [0.0, 4.0, 10.5]) {
      final html = serializeHtml(Document([grid(padding: padding)]));
      expect(parsedTable(html).cellPadding, padding, reason: html);
    }
    expect(parsedTable(serializeHtml(Document([grid()]))).cellPadding, isNull);
  });

  test("read from other pages: the largest side, or cellpadding", () {
    expect(
      parsedTable(
        '<table><tr><td style="padding: 2px 10px">a</td></tr></table>',
      ).cellPadding,
      10,
    );
    // Word: 0cm above and below, 5.4pt left and right.
    expect(
      parsedTable(
        '<table><tr><td style="padding:0cm 5.4pt 0cm 5.4pt">a</td></tr>'
        '</table>',
      ).cellPadding,
      7.2,
    );
    expect(
      parsedTable(
        '<table><tr><td style="padding-left: 3px; padding-top: 1em">a</td>'
        '</tr></table>',
      ).cellPadding,
      16,
    );
    expect(
      parsedTable(
        '<table cellpadding="5"><tr><td>a</td></tr></table>',
      ).cellPadding,
      5,
    );
    // A cell's own padding wins over the table's attribute.
    expect(
      parsedTable(
        '<table cellpadding="5"><tr><td style="padding: 2px">a</td></tr>'
        '</table>',
      ).cellPadding,
      2,
    );
    expect(
      parsedTable('<table><tr><td>a</td></tr></table>').cellPadding,
      isNull,
    );
  });
}
