import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

DocPosition at(String id, int offset) => DocPosition(id, offset);
DocSelection caret(String id, int offset) =>
    DocSelection.collapsed(at(id, offset));
DocSelection range(String a, int ao, String b, int bo) =>
    DocSelection(base: at(a, ao), extent: at(b, bo));

ParagraphBlock p(String id, [String text = '']) =>
    ParagraphBlock(id: id, text: text);

/// Cell `cell-<id>` holding paragraph [id] with [text] (its id, unless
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

/// A 3 × 3 table `t`: a1..c3, every cell holding its own name.
TableBlock grid({bool header = false}) => TableBlock(
  id: 't',
  headerRow: header,
  rows: [
    for (final r in ['a', 'b', 'c'])
      [
        for (final c in [1, 2, 3]) cell('$r$c'),
      ],
  ],
);

Editor editorWith(TableBlock table, DocSelection selection) => Editor(
  document: Document([p('x', 'before'), table, p('y', 'after')]),
  selection: selection,
);

/// Each row's cells: their text, `-` for hidden ones, and a merged one's
/// span (`a1 2x2`).
List<String> shape(Editor e) {
  final t = e.document.table('t');
  return [
    for (var r = 0; r < t.rowCount; r++)
      [
        for (var c = 0; c < t.columnCount; c++)
          t.isCovered(r, c)
              ? '-'
              : t.cellAt(r, c).text.replaceAll('\n', '+') +
                    (t.cellAt(r, c).isMerged
                        ? ' ${t.cellAt(r, c).rowSpan}x'
                              '${t.cellAt(r, c).columnSpan}'
                        : ''),
      ].join(' | '),
  ];
}

/// a1 merged over 2 × 2; the rest single.
TableBlock mergedGrid() => TableBlock(
  id: 't',
  rows: [
    [
      cell('a1', rowSpan: 2, columnSpan: 2),
      cell('a2', empty: true),
      cell('a3'),
    ],
    [cell('b1', empty: true), cell('b2', empty: true), cell('b3')],
    [cell('c1'), cell('c2'), cell('c3')],
  ],
);

void main() {
  group('model', () {
    test('merged cells hide the places they cover', () {
      final t = mergedGrid();
      expect(t.isCovered(0, 0), isFalse);
      expect(t.isCovered(0, 1), isTrue);
      expect(t.isCovered(1, 1), isTrue);
      expect(t.isCovered(1, 2), isFalse);
      expect(t.ownerOf(1, 1), (0, 0));
      expect(t.cellShownAt(1, 0).id, 'cell-a1');
      expect(t.cells.map((c) => c.id), [
        'cell-a1',
        'cell-a3',
        'cell-b3',
        'cell-c1',
        'cell-c2',
        'cell-c3',
      ]);
      expect(t.allCells, hasLength(9));
      expect(t.cellsInRow(1).map((e) => (e.$1, e.$2.id)), [
        (0, 'cell-a1'),
        (2, 'cell-b3'),
      ]);
    });

    test('spans must fit and must not overlap', () {
      expect(
        () => TableBlock(
          id: 't',
          rows: [
            [cell('a', columnSpan: 3), cell('b')],
          ],
        ),
        throwsArgumentError,
      );
      expect(
        () => TableBlock(
          id: 't',
          rows: [
            [cell('a', rowSpan: 2), cell('b')],
            [cell('c', columnSpan: 2), cell('d')],
          ],
        ),
        throwsArgumentError,
      );
      expect(() => cell('a', rowSpan: 0), throwsArgumentError);
    });

    test('enclose grows a rectangle to hold merged cells whole', () {
      final t = mergedGrid();
      expect(t.enclose(1, 2, 1, 1), (0, 2, 0, 1));
      expect(t.enclose(2, 2, 2, 2), (2, 2, 2, 2));
    });

    test('hidden cells hold no positions but their ids stay taken', () {
      final d = Document([mergedGrid()]);
      expect(d.contains('b2'), isFalse);
      expect(d.isIdTaken('b2'), isTrue);
      expect(d.isIdTaken('cell-b2'), isTrue);
      expect(d.leaves.map((b) => b.id), ['a1', 'a3', 'b3', 'c1', 'c2', 'c3']);
      expect(
        () => Document([
          mergedGrid(),
          p('b2'), // Same id as a hidden paragraph.
        ]),
        throwsArgumentError,
      );
    });

    test('pick keeps what is left of merged cells', () {
      final t = mergedGrid();
      // Without row 0: a1 moves down to row 0 (was b1) with one row left.
      final noTop = t.pick([1, 2], [0, 1, 2]);
      expect(noTop.cellAt(0, 0).id, 'cell-a1');
      expect(
        (noTop.cellAt(0, 0).rowSpan, noTop.cellAt(0, 0).columnSpan),
        (1, 2),
      );
      expect(noTop.isCovered(0, 1), isTrue);
      // Without columns 0 and 1, a1 is gone.
      final right = t.pick([0, 1, 2], [2]);
      expect(right.allCells.map((c) => c.id), [
        'cell-a3',
        'cell-b3',
        'cell-c3',
      ]);
    });
  });

  group('merge and split', () {
    test('merging selected cells joins their contents, one undo step', () {
      final e = editorWith(grid(), range('a1', 0, 'b2', 1));
      expect(e.canMergeCells, isTrue);
      e.mergeCells();
      expect(shape(e), [
        'a1+a2+b1+b2 2x2 | - | a3',
        '- | - | b3',
        'c1 | c2 | c3',
      ]);
      expect(e.selection, caret('a1', 0));
      expect(e.canMergeCells, isFalse);
      expect(e.canSplitCells, isTrue);
      e.undo();
      expect(shape(e), ['a1 | a2 | a3', 'b1 | b2 | b3', 'c1 | c2 | c3']);
    });

    test('empty cells add nothing to the merged cell', () {
      final t = TableBlock(
        id: 't',
        rows: [
          [cell('a1'), cell('a2', empty: true), cell('a3', empty: true)],
        ],
      );
      final e = editorWith(t, range('a1', 0, 'a3', 0));
      e.mergeCells();
      expect(shape(e), ['a1 1x3 | - | -']);
      final all = Editor(document: Document([t]), selection: caret('a2', 0))
        ..setSelection(range('a2', 0, 'a3', 0))
        ..mergeCells();
      // Both empty: the merged cell keeps its own empty paragraph.
      expect(all.document.table('t').cellAt(0, 1).blocks.single.id, 'a2');
    });

    test('a selection reaching into a merged cell grows to hold it', () {
      final e = editorWith(mergedGrid(), range('c2', 0, 'b3', 0));
      final cells = e.document.cellRange(e.selection)!;
      expect((cells.firstRow, cells.lastRow), (0, 2));
      expect((cells.firstColumn, cells.lastColumn), (0, 2));
    });

    test('merging over a merged cell makes one bigger cell', () {
      final e = editorWith(mergedGrid(), range('a1', 0, 'c1', 0));
      e.mergeCells();
      expect(shape(e), ['a1+c1+c2 3x2 | - | a3', '- | - | b3', '- | - | c3']);
    });

    test('split gives the cells back, content in the top-left one', () {
      final e = editorWith(mergedGrid(), caret('a1', 1));
      expect(e.canMergeCells, isFalse);
      expect(e.canSplitCells, isTrue);
      e.splitCells();
      expect(shape(e), ['a1 |  | a3', ' |  | b3', 'c1 | c2 | c3']);
      final t = e.document.table('t');
      expect(t.cells, hasLength(9));
      expect(t.cellAt(0, 0).text, 'a1');
      expect(t.cellAt(1, 1).text, '');
      expect(e.selection, caret('a1', 1));
      expect(e.canSplitCells, isFalse);
      e.undo();
      expect(e.document.table('t'), mergedGrid());
    });

    test('merging cells that hold pictures keeps them', () {
      final t = TableBlock(
        id: 't',
        rows: [
          [
            TableBlockCell(
              id: 'cell-i',
              blocks: [const ImageBlock(id: 'img', src: 'a.png')],
            ),
            cell('a2'),
          ],
        ],
      );
      final e = editorWith(t, range('img', 0, 'a2', 2));
      e.mergeCells();
      expect(e.document.table('t').cellAt(0, 0).blocks.map((b) => b.id), [
        'img',
        'a2',
      ]);
      // The hidden cell got a paragraph with a new id.
      final hidden = e.document.table('t').cellAt(0, 1).blocks.single;
      expect(hidden.id, isNot('a2'));
    });
  });

  group('moving around', () {
    test('Tab and Shift+Tab skip hidden cells', () {
      final e = editorWith(mergedGrid(), caret('a1', 0));
      e.moveToNextCell();
      expect(e.selection.extent.blockId, 'a3');
      e.moveToNextCell();
      expect(e.selection.extent.blockId, 'b3');
      e.moveToNextCell();
      expect(e.selection.extent.blockId, 'c1');
      e.moveToPreviousCell();
      expect(e.selection.extent.blockId, 'b3');
      e.moveToPreviousCell();
      e.moveToPreviousCell();
      expect(e.selection.extent.blockId, 'a1');
    });

    test('down from a merged cell goes below its last row', () {
      final e = editorWith(mergedGrid(), caret('a1', 0));
      e.moveToNextBlock();
      expect(e.selection.extent.blockId, 'c1');
      e.moveToPreviousBlock();
      expect(e.selection.extent.blockId, 'a1');
      // Up from b3 to a3; up from c2 into the merged cell.
      e.setSelection(caret('c2', 0));
      e.moveToPreviousBlock();
      expect(e.selection.extent.blockId, 'a1');
    });

    test('right and left step over hidden cells', () {
      final e = editorWith(mergedGrid(), caret('a1', 2));
      e.moveRight();
      expect(e.selection, caret('a3', 0));
      e.moveLeft();
      expect(e.selection, caret('a1', 2));
      e.setSelection(caret('b3', 0));
      e.moveLeft();
      expect(e.selection, caret('a3', 2));
    });
  });

  group('rows and columns', () {
    test('a row inserted inside a merged cell makes it taller', () {
      final e = editorWith(mergedGrid(), caret('b3', 0));
      e.insertTableRow(); // Above row 1, which a1 covers.
      expect(shape(e), [
        'a1 3x2 | - | a3',
        '- | - | ',
        '- | - | b3',
        'c1 | c2 | c3',
      ]);
    });

    test('a row inserted next to a merged cell leaves it as it is', () {
      final e = editorWith(mergedGrid(), caret('c3', 0));
      e.insertTableRow(); // Above row 2: a1 ends at row 1.
      expect(shape(e)[0], 'a1 2x2 | - | a3');
      expect(shape(e)[2], ' |  | ');
    });

    test('a column inserted inside a merged cell makes it wider', () {
      final e = editorWith(mergedGrid(), caret('c2', 0));
      e.insertTableColumn(); // Left of column 1, which a1 covers.
      expect(shape(e), [
        'a1 2x3 | - | - | a3',
        '- | - | - | b3',
        'c1 |  | c2 | c3',
      ]);
    });

    test('the caret in a merged cell inserts below all its rows', () {
      final e = editorWith(mergedGrid(), caret('a1', 0));
      e.insertTableRow(below: true);
      expect(shape(e)[2], ' |  | ');
      expect(shape(e)[3], 'c1 | c2 | c3');
    });

    test('deleting the first row of a merged cell moves it down', () {
      final e = editorWith(mergedGrid(), caret('a3', 0));
      e.deleteTableRows();
      expect(shape(e), ['a1 1x2 | - | b3', 'c1 | c2 | c3']);
      expect(e.selection.extent.blockId, 'b3');
    });

    test('deleting rows from a merged cell deletes all its rows', () {
      final e = editorWith(mergedGrid(), caret('a1', 0));
      e.deleteTableRows();
      expect(shape(e), ['c1 | c2 | c3']);
    });

    test('deleting a column a merged cell covers makes it narrower', () {
      final e = editorWith(mergedGrid(), caret('a3', 0));
      e.deleteTableColumns(); // Column 2: a1 untouched.
      expect(shape(e), ['a1 2x2 | -', '- | -', 'c1 | c2']);
      e.setSelection(caret('c2', 0));
      e.deleteTableColumns();
      expect(shape(e), ['a1 2x1', '-', 'c1']);
    });
  });

  group('copy and paste', () {
    test('copied cells keep their merged cells', () {
      final e = editorWith(mergedGrid(), range('a1', 0, 'b3', 0));
      final copied = e.selectedContent.single as TableBlock;
      expect(copied.rowCount, 2);
      expect(copied.cellAt(0, 0).rowSpan, 2);
      expect(copied.cellAt(0, 0).columnSpan, 2);
      expect(Document([copied]).toPlainText(), 'a1\t\ta3\n\t\tb3');
    });

    test('a pasted table with merged cells gets new ids, same spans', () {
      final e = Editor(document: Document([p('x')]), selection: caret('x', 0));
      e.insertContent([mergedGrid()]);
      final t = e.document.blocks.whereType<TableBlock>().single;
      expect(t.id, isNot('t'));
      expect(t.cellAt(0, 0).rowSpan, 2);
      expect(t.cellAt(0, 0).text, 'a1');
      expect(t.isCovered(1, 1), isTrue);
    });
  });

  group('HTML', () {
    test('merged cells are written with rowspan and colspan', () {
      final html = serializeHtml(
        Document([mergedGrid().copyWith(borderWidth: 0)]),
      );
      expect(
        html,
        contains(
          '<tr><td rowspan="2" colspan="2">a1</td><td>a3</td></tr>\n'
          '<tr><td>b3</td></tr>\n'
          '<tr><td>c1</td><td>c2</td><td>c3</td></tr>',
        ),
      );
    });

    test('round trip', () {
      final doc = parseHtml(serializeHtml(Document([mergedGrid()])));
      final t = doc.blocks.single as TableBlock;
      expect(t.cells.map((c) => c.text), ['a1', 'a3', 'b3', 'c1', 'c2', 'c3']);
      expect((t.cellAt(0, 0).rowSpan, t.cellAt(0, 0).columnSpan), (2, 2));
    });

    test('a row span pushes the next row\'s cells to the right', () {
      final t =
          parseHtml(
                '<table><tr><td rowspan="2">A</td><td>B</td><td>C</td></tr>'
                '<tr><td>D</td><td>E</td></tr></table>',
              ).blocks.single
              as TableBlock;
      expect(t.columnCount, 3);
      expect(t.cellAt(1, 1).text, 'D');
      expect(t.cellAt(1, 2).text, 'E');
      expect(t.isCovered(1, 0), isTrue);
    });

    test('spans past the table or over other cells are cut short', () {
      final t =
          parseHtml(
                '<table><tr><td rowspan="5">A</td><td>B</td></tr>'
                '<tr><td colspan="9">C</td></tr></table>',
              ).blocks.single
              as TableBlock;
      expect(t.rowCount, 2);
      expect(t.cellAt(0, 0).rowSpan, 2);
      expect(t.columnCount, 10);
      expect(t.cellAt(1, 1).columnSpan, 9);

      final overlap =
          parseHtml(
                '<table><tr><td>A</td><td rowspan="2">B</td></tr>'
                '<tr><td colspan="3">C</td></tr></table>',
              ).blocks.single
              as TableBlock;
      // C can't reach over B's second row: it keeps one column.
      expect(overlap.cellAt(1, 0).text, 'C');
      expect(overlap.cellAt(1, 0).columnSpan, 1);
    });

    test('rowspan="0" reaches the end of the table', () {
      final t =
          parseHtml(
                '<table><tr><td rowspan="0">A</td><td>B</td></tr>'
                '<tr><td>C</td></tr><tr><td>D</td></tr></table>',
              ).blocks.single
              as TableBlock;
      expect(t.cellAt(0, 0).rowSpan, 3);
      expect(t.cellAt(2, 1).text, 'D');
    });

    test('colspan in the first row says nothing about column widths', () {
      final t =
          parseHtml(
                '<table><tr><td colspan="2" width="200">A</td></tr>'
                '<tr><td width="50">B</td><td>C</td></tr></table>',
              ).blocks.single
              as TableBlock;
      expect(t.cellAt(0, 0).columnSpan, 2);
      expect(t.columnWidths, isNull);
    });

    test('a header cell spanning rows keeps the header row in the body', () {
      final t = TableBlock(
        id: 't',
        headerRow: true,
        borderWidth: 0,
        rows: [
          [cell('h', rowSpan: 2), cell('h2')],
          [cell('x', empty: true), cell('b2')],
        ],
      );
      final html = serializeHtml(Document([t]));
      expect(html, isNot(contains('<thead>')));
      expect(html, contains('<tr><th rowspan="2">h</th><th>h2</th></tr>'));
      final back = parseHtml(html).blocks.single as TableBlock;
      expect(back.headerRow, isTrue);
      expect(back.cellAt(0, 0).rowSpan, 2);
    });
  });
}
