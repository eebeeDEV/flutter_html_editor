import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

TableBlockCell cell(String id, {int rowSpan = 1, int columnSpan = 1}) =>
    TableBlockCell(
      id: 'cell-$id',
      blocks: [ParagraphBlock(id: id, text: id)],
      rowSpan: rowSpan,
      columnSpan: columnSpan,
    );

/// a1 a2 a3
/// b1 b2 b3
/// c1 c2 c3
TableBlock grid() => TableBlock(
  id: 't',
  rows: [
    [cell('a1'), cell('a2'), cell('a3')],
    [cell('b1'), cell('b2'), cell('b3')],
    [cell('c1'), cell('c2'), cell('c3')],
  ],
);

Editor editorWith(TableBlock table) => Editor(
  document: Document([ParagraphBlock(id: 'p', text: 'before'), table]),
);

(int, int, int, int)? rangeOf(Editor e) {
  final r = e.document.cellRange(e.selection);
  return r == null
      ? null
      : (r.firstRow, r.lastRow, r.firstColumn, r.lastColumn);
}

void main() {
  test('selects a row from its first cell to its last', () {
    final e = editorWith(grid());
    e.selectTableRows('t', 1);
    expect(
      e.selection,
      const DocSelection(
        base: DocPosition('b1', 0),
        extent: DocPosition('b3', 2),
      ),
    );
    expect(rangeOf(e), (1, 1, 0, 2));
  });

  test('selects several rows, in either order', () {
    final e = editorWith(grid());
    e.selectTableRows('t', 2, 1);
    expect(rangeOf(e), (1, 2, 0, 2));
  });

  test('selects columns', () {
    final e = editorWith(grid());
    e.selectTableColumns('t', 2);
    expect(rangeOf(e), (0, 2, 2, 2));
    e.selectTableColumns('t', 0, 1);
    expect(rangeOf(e), (0, 2, 0, 1));
  });

  test('a merged cell reaching into the row is included', () {
    // a1 spans two rows: selecting row 1 takes in row 0 too.
    final t = TableBlock(
      id: 't',
      rows: [
        [cell('a1', rowSpan: 2), cell('a2')],
        [cell('x'), cell('b2')],
        [cell('c1'), cell('c2')],
      ],
    );
    final e = editorWith(t);
    e.selectTableRows('t', 1);
    expect(rangeOf(e), (0, 1, 0, 1));
    e.selectTableColumns('t', 1);
    expect(rangeOf(e), (0, 2, 1, 1));
  });

  test('a one-column table: the row is its cell, all its text', () {
    final t = TableBlock(
      id: 't',
      rows: [
        [cell('a')],
        [cell('b')],
      ],
    );
    final e = editorWith(t);
    e.selectTableRows('t', 1);
    expect(
      e.selection,
      const DocSelection(
        base: DocPosition('b', 0),
        extent: DocPosition('b', 1),
      ),
    );
  });

  test('outside the table throws', () {
    final e = editorWith(grid());
    expect(() => e.selectTableRows('t', 3), throwsRangeError);
    expect(() => e.selectTableColumns('t', -1), throwsRangeError);
  });
}
