import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

DocPosition at(String id, int offset) => DocPosition(id, offset);
DocSelection caret(String id, int offset) =>
    DocSelection.collapsed(at(id, offset));
DocSelection range(String a, int ao, String b, int bo) =>
    DocSelection(base: at(a, ao), extent: at(b, bo));

ParagraphBlock p(String id, [String text = '']) =>
    ParagraphBlock(id: id, text: text);

TableBlockCell cell(
  String id, {
  int? background,
  int rowSpan = 1,
  int columnSpan = 1,
  bool empty = false,
}) => TableBlockCell(
  id: 'cell-$id',
  blocks: [p(id, empty ? '' : id)],
  background: background,
  rowSpan: rowSpan,
  columnSpan: columnSpan,
);

/// a1 a2 / b1 b2.
TableBlock grid() => TableBlock(
  id: 't',
  rows: [
    [cell('a1'), cell('a2')],
    [cell('b1'), cell('b2')],
  ],
);

Editor editorWith(TableBlock table, DocSelection selection) => Editor(
  document: Document([p('x', 'before'), table, p('y', 'after')]),
  selection: selection,
);

/// Each cell's background as hex, `-` for none, row by row.
List<String> colors(Editor e) {
  final t = e.document.table('t');
  return [
    for (final row in t.rows)
      row
          .map((c) => c.background?.toRadixString(16).padLeft(6, '0') ?? '-')
          .join(' '),
  ];
}

void main() {
  group('model and editor', () {
    test('a cell keeps only the RGB part of its colour', () {
      final c = cell('a', background: 0xFFFFEE58);
      expect(c.background, 0xFFEE58);
      expect(c.copyWith(clearBackground: true).background, isNull);
      expect(c, isNot(cell('a')));
    });

    test('the caret\'s cell gets a colour; undo takes it back', () {
      final e = editorWith(grid(), caret('a2', 1));
      expect(e.cellBackground, isNull);
      e.setCellBackground(0xFFF59D);
      expect(colors(e), ['- fff59d', '- -']);
      expect(e.cellBackground, 0xFFF59D);
      expect(e.selection, caret('a2', 1));
      e.undo();
      expect(colors(e), ['- -', '- -']);
    });

    test('selected cells all get it; mixed colours read as none', () {
      final e = editorWith(grid(), range('a1', 0, 'b1', 1));
      e.setCellBackground(0x90CAF9);
      expect(colors(e), ['90caf9 -', '90caf9 -']);
      expect(e.cellBackground, 0x90CAF9);
      e.setSelection(range('a1', 0, 'b2', 0));
      expect(e.cellBackground, isNull);
      e.setCellBackground(null);
      expect(colors(e), ['- -', '- -']);
    });

    test('outside a table nothing happens', () {
      final e = editorWith(grid(), caret('x', 0));
      e.setCellBackground(0xFF0000);
      expect(colors(e), ['- -', '- -']);
      expect(e.cellBackground, isNull);
      expect(e.canUndo, isFalse);
    });

    test('emptying selected cells keeps their colour and merges', () {
      final t = TableBlock(
        id: 't',
        rows: [
          [
            cell('a1', background: 0xFF0000, columnSpan: 2),
            cell('a2', empty: true),
          ],
          [cell('b1', background: 0x00FF00), cell('b2')],
        ],
      );
      final e = editorWith(t, range('a1', 0, 'b2', 2));
      e.deleteBackward();
      final after = e.document.table('t');
      expect(after.cellAt(0, 0).text, '');
      expect(after.cellAt(0, 0).columnSpan, 2);
      expect(colors(e), ['ff0000 -', '00ff00 -']);
    });

    test('merging keeps the first cell\'s colour; split shares it', () {
      final t = TableBlock(
        id: 't',
        rows: [
          [cell('a1', background: 0xC8E6C9), cell('a2', background: 0xFF0000)],
          [cell('b1'), cell('b2')],
        ],
      );
      final e = editorWith(t, range('a1', 0, 'a2', 0));
      e.mergeCells();
      expect(colors(e).first, 'c8e6c9 -');
      e.splitCells();
      expect(colors(e).first, 'c8e6c9 c8e6c9');
    });

    test('copied and pasted cells keep their colours', () {
      final t = TableBlock(
        id: 't',
        rows: [
          [cell('a1', background: 0xFFCC80), cell('a2')],
        ],
      );
      final e = editorWith(t, range('a1', 0, 'a2', 0));
      final copied = e.selectedContent.single as TableBlock;
      expect(copied.cellAt(0, 0).background, 0xFFCC80);
      e.setSelection(caret('y', 5));
      e.insertContent([copied]);
      final pasted = e.document.blocks.whereType<TableBlock>().last;
      expect(pasted.id, isNot('t'));
      expect(pasted.cellAt(0, 0).background, 0xFFCC80);
    });
  });

  group('HTML', () {
    test('cell colours are written as background-color', () {
      final t = TableBlock(
        id: 't',
        headerRow: true,
        borderWidth: 0,
        rows: [
          [cell('h', background: 0xE0E0E0), cell('h2')],
          [cell('b', background: 0xFFF59D, columnSpan: 2), cell('x')],
        ],
      );
      final html = serializeHtml(Document([t]));
      expect(
        html,
        contains('<th style="background-color: #e0e0e0">h</th><th>h2</th>'),
      );
      expect(
        html,
        contains('<td colspan="2" style="background-color: #fff59d">b</td>'),
      );
      final back = parseHtml(html).blocks.single as TableBlock;
      expect(back.cellAt(0, 0).background, 0xE0E0E0);
      expect(back.cellAt(0, 1).background, isNull);
      expect(back.cellAt(1, 0).background, 0xFFF59D);
    });

    test(
      'colours from bgcolor, the background shorthand, rows and classes',
      () {
        final t =
            parseHtml(
                  '<style>.hot { background: #ff8a80 }</style>'
                  '<table>'
                  '<tr style="background-color: rgb(200, 230, 201)">'
                  '<td>row</td><td bgcolor="#bbdefb">own</td></tr>'
                  '<tr><td class="hot">class</td>'
                  '<td style="background: url(x.png) no-repeat lightblue">'
                  'shorthand</td></tr>'
                  '<tr><td style="background-color: white">white</td>'
                  '<td style="background-color: transparent">clear</td></tr>'
                  '</table>',
                ).blocks.single
                as TableBlock;
        expect(t.cellAt(0, 0).background, 0xC8E6C9);
        expect(t.cellAt(0, 1).background, 0xBBDEFB);
        expect(t.cellAt(1, 0).background, 0xFF8A80);
        expect(t.cellAt(1, 1).background, 0xADD8E6);
        expect(t.cellAt(2, 0).background, isNull);
        expect(t.cellAt(2, 1).background, isNull);
      },
    );

    test('a cell colour does not become a highlight on its text', () {
      final t =
          parseHtml(
                '<table><tr><td style="background-color: #ffeb3b">'
                'text</td></tr></table>',
              ).blocks.single
              as TableBlock;
      final text = (t.cellAt(0, 0).blocks.single as ParagraphBlock).content;
      expect(text.runs.single.marks, isEmpty);
      expect(t.cellAt(0, 0).background, 0xFFEB3B);
    });
  });
}
