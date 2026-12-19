import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

DocPosition at(String id, int offset) => DocPosition(id, offset);
DocSelection caret(String id, int offset) =>
    DocSelection.collapsed(at(id, offset));
DocSelection range(String a, int ao, String b, int bo) =>
    DocSelection(base: at(a, ao), extent: at(b, bo));

ParagraphBlock p(String id, [String text = '']) =>
    ParagraphBlock(id: id, text: text);

/// Table `t` with cells named by [names] (row by row), each holding its
/// own name as text unless [empty].
TableBlock table(
  List<List<String>> names, {
  String id = 't',
  bool header = false,
  bool empty = false,
}) => TableBlock(
  id: id,
  headerRow: header,
  rows: [
    for (final row in names) [for (final n in row) cell(n, empty ? '' : n)],
  ],
);

/// Cell `cell-<id>` holding paragraph [id] with [text].
TableBlockCell cell(String id, [String text = '']) =>
    TableBlockCell(id: 'cell-$id', blocks: [p(id, text)]);

/// before | t (a1 a2 / b1 b2) | after
Editor editorWith(DocSelection selection, {List<Block>? blocks}) => Editor(
  document: Document(
    blocks ??
        [
          p('x', 'before'),
          table([
            ['a1', 'a2'],
            ['b1', 'b2'],
          ]),
          p('y', 'after'),
        ],
  ),
  selection: selection,
);

/// The table as rows of cell texts.
List<List<String>> texts(Editor e, [String id = 't']) => [
  for (final row in e.document.table(id).rows) [for (final c in row) c.text],
];

/// The blocks of one cell: paragraphs as their text, images as `[img]`.
String cellShape(Editor e, int row, int column, [String id = 't']) => e.document
    .table(id)
    .cellAt(row, column)
    .blocks
    .map(
      (b) => switch (b) {
        ParagraphBlock() => b.text,
        ImageBlock() => '[img]',
        DividerBlock() => '---',
        TableBlock() => '<table>',
      },
    )
    .join(', ');

/// The document as a compact string: paragraphs as their text, tables as
/// `<rows of cells>`.
String shape(Editor e) => e.document.blocks
    .map(
      (b) => switch (b) {
        ParagraphBlock() => b.text,
        ImageBlock() => '[${b.id}]',
        DividerBlock() => '---',
        TableBlock() =>
          '<${b.rows.map((r) => r.map((c) => c.text).join(',')).join('/')}>',
      },
    )
    .join(' | ');

void main() {
  group('model', () {
    final doc = Document([
      p('x', 'before'),
      table([
        ['a1', 'a2'],
        ['b1', 'b2'],
      ]),
      p('y', 'after'),
    ]);

    test('cells are found by id and belong to their table', () {
      expect(doc.contains('b1'), isTrue);
      expect(doc.paragraph('b1').text, 'b1');
      expect(doc.indexOf('b1'), 1);
      expect(doc.isInCell('b1'), isTrue);
      expect(doc.isInCell('t'), isFalse);
      expect(doc.cellLocation('b2'), const CellLocation(1, 1, 1));
      expect(doc.tableOfCell('a1')!.id, 't');
    });

    test('positions are ordered before, through the cells, after', () {
      final order = [
        at('x', 6),
        at('t', 0),
        at('a1', 0),
        at('a1', 2),
        at('a2', 0),
        at('b1', 1),
        at('b2', 2),
        at('t', 1),
        at('y', 0),
      ];
      for (var i = 0; i + 1 < order.length; i++) {
        expect(doc.compare(order[i], order[i + 1]), lessThan(0));
        expect(doc.compare(order[i + 1], order[i]), greaterThan(0));
      }
    });

    test('replacing a cell rebuilds its table', () {
      final updated = doc.replaceBlock(p('a2', 'new'));
      expect(updated.paragraph('a2').text, 'new');
      expect(updated.table('t').cellAt(0, 1).text, 'new');
    });

    test('ids must be unique, cells included', () {
      expect(
        () => Document([
          p('a1'),
          table([
            ['a1'],
          ]),
        ]),
        throwsArgumentError,
      );
    });

    test('tables must be rectangular', () {
      expect(
        () => TableBlock(
          id: 't',
          rows: [
            [cell('a')],
            [cell('b'), cell('c')],
          ],
        ),
        throwsArgumentError,
      );
    });

    test('a selection leaving the table takes the whole table', () {
      expect(
        doc.normalizeSelection(range('a2', 1, 'y', 2)),
        range('t', 0, 'y', 2),
      );
      expect(
        doc.normalizeSelection(range('y', 2, 'b1', 0)),
        range('y', 2, 't', 0),
      );
      expect(
        doc.normalizeSelection(range('x', 1, 'a1', 1)),
        range('x', 1, 't', 1),
      );
      // Inside one table it stays.
      expect(
        doc.normalizeSelection(range('a1', 1, 'b2', 1)),
        range('a1', 1, 'b2', 1),
      );
    });

    test('cell to cell is a rectangle of cells', () {
      final cells = doc.cellRange(range('a2', 1, 'b1', 0))!;
      expect(
        [for (final c in cells.cells) c.blocks.first.id],
        ['a1', 'a2', 'b1', 'b2'],
      );
      expect(doc.cellRange(range('a1', 0, 'a1', 2)), isNull);
    });

    test('plain text has tabs between cells', () {
      expect(doc.toPlainText(), 'before\na1\ta2\nb1\tb2\nafter');
    });
  });

  group('typing in cells', () {
    test('typing and deleting stay in the cell', () {
      final e = editorWith(caret('a1', 2));
      e.insertText('!');
      e.deleteBackward();
      e.deleteBackward();
      expect(texts(e), [
        ['a', 'a2'],
        ['b1', 'b2'],
      ]);
    });

    test('Enter starts a new paragraph inside the cell', () {
      final e = editorWith(caret('a1', 1));
      e.insertNewline();
      e.insertText('z');
      final blocks = e.document.table('t').cellAt(0, 0).blocks;
      expect([for (final b in blocks) (b as ParagraphBlock).text], ['a', 'z1']);
      expect(e.selection, caret(blocks[1].id, 1));
      expect(e.document.length, 3);
    });

    test('Backspace at a cell start and Delete at its end do nothing', () {
      final e = editorWith(caret('b1', 0));
      e.deleteBackward();
      e.setSelection(caret('a2', 2));
      e.deleteForward();
      expect(e.canUndo, isFalse);
      expect(shape(e), 'before | <a1,a2/b1,b2> | after');
    });

    test('markdown shortcuts and block types work in cells', () {
      final e = editorWith(caret('a1', 0));
      e.insertText('#');
      e.insertText(' ');
      expect(e.document.paragraph('a1').text, 'a1');
      expect(e.document.paragraph('a1').type, BlockType.heading1);
      expect(e.selectedBlocks.map((b) => b.id), ['a1']);
      e.setBlockType(BlockType.bulletList);
      expect(e.document.paragraph('a1').type, BlockType.bulletList);
    });

    test('bold in a cell, and undo', () {
      final e = editorWith(range('b2', 0, 'b2', 2));
      e.toggleMark(Mark.bold);
      expect(e.document.paragraph('b2').content.marksOfChar(0), {Mark.bold});
      e.undo();
      expect(e.document.paragraph('b2').content.marksOfChar(0), isEmpty);
    });

    test('pasting into a cell keeps paragraphs and pictures in the cell', () {
      final e = editorWith(caret('a1', 2));
      e.insertContent([
        p('n1', 'one'),
        ImageBlock(id: 'i', src: 'https://x.test/a.png'),
        p('n2', 'two'),
      ]);
      expect(cellShape(e, 0, 0), 'a1one, [img], two');
      expect(e.document.length, 3);
    });

    test('pasting a table into a cell gives one line per row', () {
      final e = editorWith(caret('b2', 0));
      e.insertContent([
        table([
          ['p', 'q'],
          ['r', 's'],
        ], id: 'pasted'),
      ]);
      expect(cellShape(e, 1, 1), 'p q, r sb2');
      expect(e.document.blocks.whereType<TableBlock>(), hasLength(1));
    });
  });

  group('moving', () {
    test('right: before the table, through the cells, after it', () {
      final e = editorWith(caret('x', 6));
      final seen = <DocPosition>[];
      for (var i = 0; i < 14; i++) {
        e.moveRight();
        seen.add(e.selection.extent);
      }
      expect(seen, [
        at('t', 0),
        at('a1', 0),
        at('a1', 1),
        at('a1', 2),
        at('a2', 0),
        at('a2', 1),
        at('a2', 2),
        at('b1', 0),
        at('b1', 1),
        at('b1', 2),
        at('b2', 0),
        at('b2', 1),
        at('b2', 2),
        at('t', 1),
      ]);
      e.moveRight();
      expect(e.selection, caret('y', 0));
    });

    test('left mirrors right', () {
      final e = editorWith(caret('y', 0));
      e.moveLeft();
      expect(e.selection, caret('t', 1));
      e.moveLeft();
      expect(e.selection, caret('b2', 2));
      e.setSelection(caret('b1', 0));
      e.moveLeft();
      expect(e.selection, caret('a2', 2));
      e.setSelection(caret('a1', 0));
      e.moveLeft();
      expect(e.selection, caret('t', 0));
      e.moveLeft();
      expect(e.selection, caret('x', 6));
    });

    test('up and down go to the cell above and below', () {
      final e = editorWith(caret('a2', 1));
      e.moveToNextBlock();
      expect(e.selection, caret('b2', 1));
      e.moveToNextBlock();
      expect(e.selection, caret('t', 1));
      e.setSelection(caret('a1', 1));
      e.moveToPreviousBlock();
      expect(e.selection, caret('t', 0));
    });

    test('Shift+arrow out of the table selects all of it', () {
      final e = editorWith(caret('b2', 2));
      e.moveRight(extend: true);
      expect(e.selection, range('t', 0, 't', 1));
      e.moveRight(extend: true);
      expect(e.selection, range('t', 0, 'y', 0));
    });

    test('Tab selects the next cell; in the last cell it adds a row', () {
      final e = editorWith(caret('a1', 0));
      expect(e.moveToNextCell(), isTrue);
      expect(e.selection, range('a2', 0, 'a2', 2));
      e.moveToNextCell();
      expect(e.selection, range('b1', 0, 'b1', 2));
      e.moveToNextCell();
      e.moveToNextCell();
      expect(e.document.table('t').rowCount, 3);
      final added = e.document.table('t').cellAt(2, 0);
      expect(e.selection, caret(added.blocks.first.id, 0));
      expect(e.moveToPreviousCell(), isTrue);
      expect(e.selection, range('b2', 0, 'b2', 2));
      e.undo();
      expect(e.document.table('t').rowCount, 2);
    });

    test('Tab outside a table is left to others', () {
      final e = editorWith(caret('x', 0));
      expect(e.moveToNextCell(), isFalse);
      expect(e.moveToPreviousCell(), isFalse);
    });
  });

  group('selecting and deleting', () {
    test('selected cells are emptied; the caret goes to the first', () {
      final e = editorWith(range('b2', 1, 'a2', 0));
      e.deleteSelection();
      expect(texts(e), [
        ['a1', ''],
        ['b1', ''],
      ]);
      expect(e.selection, caret('a2', 0));
    });

    test('typing over selected cells replaces their text', () {
      final e = editorWith(range('a1', 0, 'b1', 1));
      e.insertText('z');
      expect(texts(e), [
        ['z', 'a2'],
        ['', 'b2'],
      ]);
    });

    test('bold over selected cells formats all of them', () {
      final e = editorWith(range('a1', 0, 'a2', 0));
      e.toggleMark(Mark.bold);
      expect(e.isMarkActive(MarkType.bold), isTrue);
      expect(e.document.paragraph('a2').content.marksOfChar(1), {Mark.bold});
      expect(e.document.paragraph('b1').content.marksOfChar(0), isEmpty);
    });

    test('deleting across a table removes it and joins the text', () {
      final e = editorWith(range('x', 3, 'y', 2));
      e.deleteSelection();
      expect(shape(e), 'befter');
      e.undo();
      expect(shape(e), 'before | <a1,a2/b1,b2> | after');
    });

    test('Backspace after a table selects it, then deletes it', () {
      final e = editorWith(caret('y', 0));
      e.deleteBackward();
      expect(e.selection, range('t', 0, 't', 1));
      expect(e.selectedTable!.id, 't');
      e.deleteBackward();
      expect(shape(e), 'before |  | after');
    });

    test('Enter or typing next to a table makes a new line', () {
      final e = editorWith(caret('t', 1));
      e.insertText('z');
      expect(shape(e), 'before | <a1,a2/b1,b2> | z | after');
      e.setSelection(caret('t', 0));
      e.insertNewline();
      expect(shape(e), 'before |  | <a1,a2/b1,b2> | z | after');
    });

    test('formatting a selection across a table includes its cells', () {
      final e = editorWith(range('x', 0, 'y', 5));
      e.toggleMark(Mark.italic);
      expect(e.document.paragraph('b2').content.marksOfChar(0), {Mark.italic});
      expect(e.isMarkActive(MarkType.italic), isTrue);
    });
  });

  group('table commands', () {
    test('insert a table mid-text: the paragraph splits around it', () {
      final e = editorWith(caret('x', 3), blocks: [p('x', 'before')]);
      e.insertTable(2, 3);
      final t = e.document.blocks[1] as TableBlock;
      expect(t.rowCount, 2);
      expect(t.columnCount, 3);
      expect(shape(e), 'bef | <,,/,,> | ore');
      final first = t.cellAt(0, 0).blocks.first.id;
      expect(e.selection, caret(first, 0));
      e.insertText('hi');
      expect(e.document.paragraph(first).text, 'hi');
      e.undo();
      e.undo();
      expect(shape(e), 'before');
    });

    test('a table in an empty document gets a line after it', () {
      final e = Editor();
      e.insertTable(1, 1);
      expect(shape(e), '<> | ');
    });

    test('no table inside a table', () {
      final e = editorWith(caret('a1', 0));
      e.insertTable(2, 2);
      expect(e.canUndo, isFalse);
    });

    test('rows above and below the selected cells', () {
      final e = editorWith(caret('b1', 0));
      e.insertTableRow();
      e.insertTableRow(below: true);
      expect(texts(e), [
        ['a1', 'a2'],
        ['', ''],
        ['b1', 'b2'],
        ['', ''],
      ]);
      expect(e.selection, caret('b1', 0));
    });

    test('columns left and right', () {
      final e = editorWith(caret('a2', 0));
      e.insertTableColumn(after: true);
      e.insertTableColumn();
      expect(texts(e), [
        ['a1', '', 'a2', ''],
        ['b1', '', 'b2', ''],
      ]);
    });

    test('delete rows and columns of the selected cells', () {
      final e = editorWith(caret('a2', 1));
      e.deleteTableRows();
      expect(texts(e), [
        ['b1', 'b2'],
      ]);
      expect(e.selection, caret('b2', 0));
      e.deleteTableColumns();
      expect(texts(e), [
        ['b1'],
      ]);
      expect(e.selection, caret('b1', 0));
      e.deleteTableColumns(); // The last column: the table goes.
      expect(shape(e), 'before |  | after');
    });

    test('deleting every row deletes the table', () {
      final e = editorWith(range('a1', 0, 'b2', 0));
      e.deleteTableRows();
      expect(shape(e), 'before |  | after');
      e.undo();
      expect(shape(e), 'before | <a1,a2/b1,b2> | after');
    });

    test('header row on and off', () {
      final e = editorWith(caret('b1', 0));
      e.toggleTableHeaderRow();
      expect(e.document.table('t').headerRow, isTrue);
      e.toggleTableHeaderRow();
      expect(e.document.table('t').headerRow, isFalse);
    });

    test('deleting the header row drops the header', () {
      final e = editorWith(
        caret('a1', 0),
        blocks: [
          table([
            ['a1'],
            ['b1'],
          ], header: true),
        ],
      );
      e.deleteTableRows();
      expect(e.document.table('t').headerRow, isFalse);
    });

    test('commands do nothing outside a table', () {
      final e = editorWith(caret('x', 0));
      e.insertTableRow();
      e.insertTableColumn();
      e.deleteTableRows();
      e.deleteTableColumns();
      e.deleteTable();
      e.toggleTableHeaderRow();
      expect(e.canUndo, isFalse);
      expect(e.selectedTable, isNull);
      expect(e.selectedCell, isNull);
    });

    test('pasted tables get new ids', () {
      final e = editorWith(caret('y', 5));
      e.insertContent([
        table([
          ['a1'],
        ]),
      ]);
      final tables = e.document.blocks.whereType<TableBlock>().toList();
      expect(tables.length, 2);
      expect(tables.last.id, isNot('t'));
      expect(tables.last.cellAt(0, 0).id, isNot('a1'));
      expect(tables.last.cellAt(0, 0).text, 'a1');
    });
  });

  group('HTML', () {
    String cells(Document d) => d.blocks
        .map(
          (b) => switch (b) {
            TableBlock() =>
              '${b.headerRow ? 'H' : ''}<${b.rows.map((r) => r.map((c) => c.text).join(',')).join('/')}>',
            ParagraphBlock() => b.text,
            ImageBlock() => '[img]',
            DividerBlock() => '---',
          },
        )
        .join(' | ');

    test('a table with a header', () {
      final d = parseHtml(
        '<p>x</p><table><thead><tr><th>Name</th><th>Age</th></tr></thead>'
        '<tbody><tr><td>Ann</td><td>30</td></tr></tbody></table><p>y</p>',
      );
      expect(cells(d), 'x | H<Name,Age/Ann,30> | y');
    });

    test('a first row of th is a header', () {
      final d = parseHtml(
        '<table><tr><th>a</th></tr><tr><td>b</td></tr></table>',
      );
      expect(cells(d), 'H<a/b>');
    });

    test('blocks and br inside a cell are line breaks', () {
      final d = parseHtml(
        '<table><tr><td><p>one</p><p>two</p></td>'
        '<td>a<br>b<ul><li>c</li></ul></td></tr></table>',
      );
      expect(cells(d), '<one\ntwo,a\nb\nc>');
    });

    test('colspan and short rows are padded', () {
      final d = parseHtml(
        '<table><tr><td colspan="2">wide</td><td>c</td></tr>'
        '<tr><td>x</td></tr></table>',
      );
      expect(cells(d), '<wide,,c/x,,>');
    });

    test('formatting, links and pictures in cells are kept, unsafe things '
        'dropped', () {
      final d = parseHtml(
        '<table><tr><td><b>bold</b> <a href="https://a.test">l</a>'
        '<script>alert(1)</script><img src="https://x.test/a.png">'
        '<a href="javascript:x">bad</a></td></tr></table>',
      );
      final blocks = (d.blocks.single as TableBlock).cellAt(0, 0).blocks;
      expect(blocks, hasLength(3));
      final first = blocks[0] as ParagraphBlock;
      expect(first.text, 'bold l');
      expect(first.content.marksOfChar(0), {Mark.bold});
      expect(first.content.marksOfChar(5), {Mark.link('https://a.test')});
      expect((blocks[1] as ImageBlock).src, 'https://x.test/a.png');
      final last = blocks[2] as ParagraphBlock;
      expect(last.text, 'bad');
      expect(last.content.marksOfChar(0), isEmpty);
    });

    test('a nested table becomes text in its cell', () {
      final d = parseHtml(
        '<table><tr><td>out<table><tr><td>in1</td><td>in2</td></tr>'
        '</table></td><td>b</td></tr></table>',
      );
      expect(cells(d), '<out\nin1\nin2,b>');
    });

    test('a caption becomes a paragraph before the table', () {
      final d = parseHtml(
        '<table><caption>Prices</caption><tr><td>1</td></tr></table>',
      );
      expect(cells(d), 'Prices | <1>');
    });

    test('an unclosed table still ends up in the document', () {
      expect(cells(parseHtml('<table><tr><td>a<td>b')), '<a,b>');
    });

    test('serializes with thead, th and br', () {
      final d = Document([
        TableBlock(
          id: 't',
          headerRow: true,
          borderWidth: 0,
          rows: [
            [cell('a', 'A'), cell('b', 'B')],
            [
              TableBlockCell(
                id: 'cell-c',
                blocks: [
                  ParagraphBlock(
                    id: 'c',
                    content: InlineText([
                      TextRun('1 < 2', {Mark.bold}),
                      TextRun('\nnext'),
                    ]),
                  ),
                ],
              ),
              cell('d'),
            ],
          ],
        ),
      ]);
      expect(
        serializeHtml(d),
        '<table>\n'
        '<thead>\n<tr><th>A</th><th>B</th></tr>\n</thead>\n'
        '<tbody>\n<tr><td><strong>1 &lt; 2</strong><br>next</td><td></td></tr>\n'
        '</tbody>\n</table>\n',
      );
    });

    test('round trip', () {
      final original = Document([
        p('x', 'before'),
        table([
          ['a1', 'a2'],
          ['b1', 'b2'],
        ], header: true),
        p('y', 'after'),
      ]);
      final again = parseHtml(serializeHtml(original));
      expect(cells(again), cells(original));
      expect(serializeHtml(again), serializeHtml(original));
    });
  });

  group('blocks in cells', () {
    const src = 'https://x.test/a.png';

    /// t: a1 holds "one", a picture "i" and "two"; a2, b1, b2 hold text.
    Editor withPicture(DocSelection selection) => editorWith(
      selection,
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
                  ImageBlock(id: 'i', src: src),
                  p('two', 'two'),
                ],
              ),
              cell('a2', 'a2'),
            ],
            [cell('b1', 'b1'), cell('b2', 'b2')],
          ],
        ),
        p('y', 'after'),
      ],
    );

    test('a picture goes into the cell at the caret', () {
      final e = editorWith(caret('a2', 2));
      e.insertImage(src, alt: 'pic');
      expect(cellShape(e, 0, 1), 'a2, [img], ');
      expect(e.document.length, 3);
      final image = e.document.table('t').cellAt(0, 1).blocks[1];
      expect(e.document.isInCell(image.id), isTrue);
      e.undo();
      expect(cellShape(e, 0, 1), 'a2');
    });

    test('a picture at the start of an empty cell', () {
      final e = editorWith(
        caret('a1', 0),
        blocks: [
          table([
            ['a1'],
          ], empty: true),
        ],
      );
      e.insertImage(src);
      expect(cellShape(e, 0, 0), '[img], ');
    });

    test('the picture in a cell can be selected, changed and deleted', () {
      final e = withPicture(caret('two', 0));
      e.deleteBackward();
      expect(e.selectedImage?.id, 'i');
      e.updateImage('i', width: 120);
      expect(e.document.image('i').width, 120);
      e.deleteBackward();
      expect(cellShape(e, 0, 0), 'one, , two');
      expect(e.document.length, 3);
    });

    test('Backspace merges paragraphs in a cell, not across cells', () {
      final e = editorWith(caret('a1', 1));
      e.insertNewline();
      e.deleteBackward();
      expect(cellShape(e, 0, 0), 'a1');
      expect(e.selection, caret('a1', 1));
      e.setSelection(caret('a2', 0));
      e.deleteBackward();
      expect(cellShape(e, 0, 1), 'a2');
    });

    test('Delete at the end of a cell\'s last block does nothing', () {
      final e = withPicture(caret('two', 3));
      e.deleteForward();
      expect(e.canUndo, isFalse);
    });

    test('right arrow goes through every block of a cell', () {
      final e = withPicture(caret('one', 3));
      final seen = <DocPosition>[];
      for (var i = 0; i < 4; i++) {
        e.moveRight();
        seen.add(e.selection.extent);
      }
      expect(seen, [at('i', 0), at('i', 1), at('two', 0), at('two', 1)]);
      e.setSelection(caret('two', 3));
      e.moveRight();
      expect(e.selection, caret('a2', 0));
      e.moveLeft();
      expect(e.selection, caret('two', 3));
    });

    test('down goes to the next block in the cell, then the cell below', () {
      final e = withPicture(caret('one', 1));
      e.moveToNextBlock();
      expect(e.selection.extent.blockId, 'i');
      e.moveToNextBlock();
      expect(e.selection, caret('two', 1));
      e.moveToNextBlock();
      expect(e.selection, caret('b1', 1));
      e.moveToPreviousBlock();
      expect(e.selection, caret('two', 1));
    });

    test('a selection inside one cell is ordinary text', () {
      final e = withPicture(range('one', 1, 'two', 1));
      expect(e.document.cellRange(e.selection), isNull);
      e.toggleMark(Mark.bold);
      expect(e.document.paragraph('one').content.marksOfChar(1), {Mark.bold});
      expect(e.document.paragraph('two').content.marksOfChar(0), {Mark.bold});
      expect(e.document.paragraph('two').content.marksOfChar(1), isEmpty);
      e.deleteSelection();
      expect(cellShape(e, 0, 0), 'owo');
      expect(e.selection, caret('one', 1));
    });

    test('deleting selected cells empties them, pictures too', () {
      final e = withPicture(range('one', 0, 'b1', 0));
      e.deleteSelection();
      expect(cellShape(e, 0, 0), '');
      expect(cellShape(e, 1, 0), '');
      expect(cellShape(e, 0, 1), 'a2');
      expect(e.selection, caret('one', 0));
      e.undo();
      expect(cellShape(e, 0, 0), 'one, [img], two');
    });

    test('Tab selects all of a cell with several blocks', () {
      final e = withPicture(caret('b2', 0));
      e.moveToPreviousCell(); // b1
      e.moveToPreviousCell(); // a2
      e.moveToPreviousCell(); // a1
      expect(e.selection, range('one', 0, 'two', 3));
    });

    test('a selected table formats the text in every cell block', () {
      final e = withPicture(range('t', 0, 't', 1));
      e.toggleMark(Mark.italic);
      expect(e.document.paragraph('two').content.marksOfChar(0), {Mark.italic});
      expect(e.document.paragraph('b2').content.marksOfChar(0), {Mark.italic});
    });

    test('new ids never reuse a cell id', () {
      final e = editorWith(
        caret('a1', 0),
        blocks: [
          TableBlock(
            id: 't',
            rows: [
              [
                TableBlockCell(id: 'b1', blocks: [p('a1', 'a1')]),
              ],
            ],
          ),
        ],
      );
      e.insertNewline();
      final blocks = e.document.table('t').cellAt(0, 0).blocks;
      expect(blocks[0].id, isNot('b1'));
    });

    test('HTML: cells with pictures and several paragraphs round-trip', () {
      const html =
          '<table>\n<tbody>\n'
          '<tr><td><p>one</p>\n'
          '<img src="https://x.test/a.png" alt="" style="display: block">\n'
          '<p>two</p></td><td>plain</td></tr>\n'
          '<tr><td><ul><li>a</li><li>b</li></ul></td><td></td></tr>\n'
          '</tbody>\n</table>\n';
      final d = parseHtml(html);
      final t = d.blocks.single as TableBlock;
      expect(t.cellAt(0, 0).blocks, hasLength(3));
      expect(t.cellAt(1, 0).blocks.map((b) => (b as ParagraphBlock).type), [
        BlockType.bulletList,
        BlockType.bulletList,
      ]);
      expect(serializeHtml(d), html);
    });

    test('HTML: <br> in a cell starts a new paragraph there', () {
      final t =
          parseHtml('<table><tr><td>a<br>b</td></tr></table>').blocks.single
              as TableBlock;
      expect(
        [for (final b in t.cellAt(0, 0).blocks) (b as ParagraphBlock).text],
        ['a', 'b'],
      );
    });

    test('HTML: a list around the table does not format its cells', () {
      final d = parseHtml(
        '<ul><li>item<table><tr><td>cell</td></tr></table></li></ul>',
      );
      final t = d.blocks.whereType<TableBlock>().single;
      expect(
        (t.cellAt(0, 0).blocks.single as ParagraphBlock).format,
        BlockFormat.paragraph,
      );
    });
  });

  group('column widths', () {
    /// before | t (a1 a2 / b1 b2) with columns 100 and 300 | after
    Editor sized(DocSelection selection) => editorWith(
      selection,
      blocks: [
        p('x', 'before'),
        TableBlock(
          id: 't',
          columnWidths: [100, 300],
          rows: [
            [cell('a1', 'a1'), cell('a2', 'a2')],
            [cell('b1', 'b1'), cell('b2', 'b2')],
          ],
        ),
        p('y', 'after'),
      ],
    );

    test('need one positive width per column', () {
      expect(
        () => TableBlock(
          id: 't',
          columnWidths: [100],
          rows: [
            [cell('a'), cell('b')],
          ],
        ),
        throwsArgumentError,
      );
      expect(
        () => TableBlock(
          id: 't',
          columnWidths: [100, 0],
          rows: [
            [cell('a'), cell('b')],
          ],
        ),
        throwsArgumentError,
      );
    });

    test('setting widths is one undo step; null goes back to equal', () {
      final e = editorWith(caret('a1', 0));
      e.setTableColumnWidths('t', [150, 10]);
      expect(e.document.table('t').columnWidths, [
        150,
        TableBlock.minColumnWidth,
      ]);
      expect(e.document.table('t').width, 150 + TableBlock.minColumnWidth);
      expect(e.selection, caret('a1', 0));
      e.undo();
      expect(e.document.table('t').columnWidths, isNull);
      e.redo();
      e.setTableColumnWidths('t', null);
      expect(e.document.table('t').columnWidths, isNull);
    });

    test('a new column takes an equal share; the table keeps its width', () {
      final e = sized(caret('a1', 0));
      e.insertTableColumn(after: true);
      final widths = e.document.table('t').columnWidths!;
      expect(widths, hasLength(3));
      expect(widths[1], closeTo(400 / 3, 0.001));
      expect(e.document.table('t').width, closeTo(400, 0.001));
      expect(widths[0] / widths[2], closeTo(100 / 300, 0.001));
    });

    test('deleting a column removes its width', () {
      final e = sized(caret('a2', 0));
      e.deleteTableColumns();
      expect(e.document.table('t').columnWidths, [100]);
    });

    test('rows and pasted copies keep the widths', () {
      final e = sized(caret('a1', 0));
      e.insertTableRow(below: true);
      expect(e.document.table('t').columnWidths, [100, 300]);
      e.setSelection(caret('y', 5));
      e.insertContent([e.document.table('t')]);
      final copy = e.document.blocks.whereType<TableBlock>().last;
      expect(copy.id, isNot('t'));
      expect(copy.columnWidths, [100, 300]);
    });

    test('HTML: widths round-trip in a colgroup', () {
      final e = sized(caret('a1', 0));
      final html = serializeHtml(e.document);
      expect(
        html,
        contains(
          '<table style="width: 400px; border-collapse: collapse">\n'
          '<colgroup>'
          '<col style="width: 100px"><col style="width: 300px"></colgroup>',
        ),
      );
      final t = parseHtml(html).blocks.whereType<TableBlock>().single;
      expect(t.columnWidths, [100, 300]);
      expect(serializeHtml(parseHtml(html)), html);
    });

    test('HTML: widths from the first row, percentages of the table', () {
      TableBlock read(String html) =>
          parseHtml(html).blocks.whereType<TableBlock>().single;
      expect(
        read(
          '<table><tr><td width="80">a</td><td style="width: 120px">b</td>'
          '</tr><tr><td>c</td><td>d</td></tr></table>',
        ).columnWidths,
        [80, 120],
      );
      expect(
        read(
          '<table width="400"><col width="25%"><col><tr><td>a</td>'
          '<td>b</td></tr></table>',
        ).columnWidths,
        [100, 300],
      );
      expect(
        read(
          '<table style="width: 300px"><tr><td>a</td><td>b</td></tr>'
          '</table>',
        ).columnWidths,
        [150, 150],
      );
      // Percentages alone mean nothing in pixels: equal columns.
      expect(
        read(
          '<table width="100%"><tr><td width="30%">a</td><td>b</td></tr>'
          '</table>',
        ).columnWidths,
        isNull,
      );
      // A cell spanning two columns gives no width for either.
      expect(
        read(
          '<table><tr><td colspan="2" width="200">a</td><td width="50">'
          'b</td></tr></table>',
        ).columnWidths,
        [50, 50, 50],
      );
    });
  });
}
