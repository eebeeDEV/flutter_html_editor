import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

TableBlockCell cell(String id, {int? background}) => TableBlockCell(
  id: 'cell-$id',
  blocks: [ParagraphBlock(id: id, text: id)],
  background: background,
);

TableBlock grid({double borderWidth = 1, int? borderColor}) => TableBlock(
  id: 't',
  borderWidth: borderWidth,
  borderColor: borderColor ?? TableBlock.defaultBorderColor,
  rows: [
    [cell('a1'), cell('a2')],
    [cell('b1'), cell('b2')],
  ],
);

TableBlock parsedTable(String html) =>
    parseHtml(html).blocks.whereType<TableBlock>().single;

void main() {
  group('model and editing', () {
    test('a new table has thin light grey lines', () {
      final e = Editor(document: Document([ParagraphBlock(id: 'p')]));
      e.insertTable(2, 2);
      final t = e.document.blocks.whereType<TableBlock>().single;
      expect(t.borderWidth, 1);
      expect(t.borderColor, 0xBFBFBF);
      expect(t.hasBorder, isTrue);
    });

    test('setTableBorder changes width and colour, one undo step each', () {
      final e = Editor(
        document: Document([grid()]),
        selection: const DocSelection.collapsed(DocPosition('b2', 1)),
      );
      e.setTableBorder(width: 3);
      expect(e.document.table('t').borderWidth, 3);
      e.setTableBorder(color: 0x1565C0);
      expect(e.document.table('t').borderColor, 0x1565C0);
      expect(e.document.table('t').borderWidth, 3);
      e.setTableBorder(width: 0);
      expect(e.document.table('t').hasBorder, isFalse);
      // The caret stays where it was.
      expect(e.selection, const DocSelection.collapsed(DocPosition('b2', 1)));

      e.undo();
      expect(e.document.table('t').borderWidth, 3);
      e.undo();
      expect(e.document.table('t').borderColor, 0xBFBFBF);
      e.undo();
      expect(e.document.table('t').borderWidth, 1);
      expect(e.canUndo, isFalse);
    });

    test('no change, outside a table or a bad width', () {
      final e = Editor(
        document: Document([ParagraphBlock(id: 'p'), grid()]),
        selection: const DocSelection.collapsed(DocPosition('p', 0)),
      );
      e.setTableBorder(width: 3);
      expect(e.document.table('t').borderWidth, 1);
      e.setSelection(const DocSelection.collapsed(DocPosition('a1', 0)));
      e.setTableBorder(width: 1);
      expect(e.canUndo, isFalse);
      expect(() => e.setTableBorder(width: -1), throwsArgumentError);
      expect(
        () => TableBlock(
          id: 'x',
          borderWidth: double.nan,
          rows: [
            [cell('c')],
          ],
        ),
        throwsArgumentError,
      );
    });

    test('kept when rows are deleted and when copied', () {
      final e = Editor(
        document: Document([
          ParagraphBlock(id: 'p'),
          grid(borderWidth: 2, borderColor: 0xFF0000),
        ]),
        selection: const DocSelection.collapsed(DocPosition('b1', 0)),
      );
      e.deleteTableRows();
      expect(e.document.table('t').borderWidth, 2);
      expect(e.document.table('t').borderColor, 0xFF0000);

      e.selectAll();
      final copied = e.selectedContent;
      e.setSelection(const DocSelection.collapsed(DocPosition('p', 0)));
      e.insertContent(copied);
      final tables = e.document.blocks.whereType<TableBlock>().toList();
      expect(tables, hasLength(2));
      for (final t in tables) {
        expect(t.borderWidth, 2);
        expect(t.borderColor, 0xFF0000);
      }
    });
  });

  group('HTML out', () {
    test('lines on every cell, collapsed', () {
      final html = serializeHtml(
        Document([
          TableBlock(
            id: 't',
            borderWidth: 2,
            borderColor: 0x1565C0,
            rows: [
              [cell('a', background: 0xFFF59D), cell('b')],
            ],
          ),
        ]),
      );
      expect(html, contains('<table style="border-collapse: collapse">'));
      expect(
        html,
        contains(
          '<td style="border: 2px solid #1565c0; '
          'background-color: #fff59d">a</td>'
          '<td style="border: 2px solid #1565c0">b</td>',
        ),
      );
    });

    test('no lines: no border styles', () {
      final html = serializeHtml(Document([grid(borderWidth: 0)]));
      expect(html, startsWith('<table>\n'));
      expect(html, isNot(contains('border')));
    });

    test('round trip', () {
      for (final t in [
        grid(),
        grid(borderWidth: 0),
        grid(borderWidth: 3, borderColor: 0x2E7D32),
        grid(borderWidth: 1.5, borderColor: 0x000000),
      ]) {
        final html = serializeHtml(Document([t]));
        final back = parsedTable(html);
        expect(back.borderWidth, t.borderWidth, reason: html);
        expect(back.borderColor, t.hasBorder ? t.borderColor : 0xBFBFBF);
        expect(serializeHtml(parseHtml(html)), html);
      }
    });
  });

  group('HTML in', () {
    test('a cell border', () {
      final t = parsedTable(
        '<table><tr><td style="border: 1px solid #333">a</td></tr></table>',
      );
      expect((t.borderWidth, t.borderColor), (1, 0x333333));
    });

    test('Word: solid windowtext 1pt', () {
      final t = parsedTable(
        '<table style="border-collapse:collapse;border:none">'
        '<tr><td style="border:solid windowtext 1.0pt;padding:0">a</td></tr>'
        '</table>',
      );
      expect(t.borderWidth, 1.33);
      expect(t.borderColor, 0x000000);
    });

    test('longhands, rgb() colours and keywords', () {
      var t = parsedTable(
        '<table><tr><td style="border-width: 2px; border-style: dashed; '
        'border-color: rgb(255, 0, 0)">a</td></tr></table>',
      );
      expect((t.borderWidth, t.borderColor), (2, 0xFF0000));
      t = parsedTable(
        '<table><tr><td style="border: thick double green">a</td></tr>'
        '</table>',
      );
      expect((t.borderWidth, t.borderColor), (5, 0x008000));
      // A style alone is medium; colour defaults to black.
      t = parsedTable(
        '<table><tr><td style="border: solid">a</td></tr></table>',
      );
      expect((t.borderWidth, t.borderColor), (3, 0x000000));
    });

    test('none, or a width without a style, draws nothing', () {
      expect(
        parsedTable(
          '<table><tr><td style="border: none">a</td></tr></table>',
        ).borderWidth,
        0,
      );
      expect(
        parsedTable(
          '<table><tr><td style="border: 2px">a</td></tr></table>',
        ).borderWidth,
        0,
      );
    });

    test('the table border attribute', () {
      var t = parsedTable('<table border="1"><tr><td>a</td></tr></table>');
      expect((t.borderWidth, t.borderColor), (1, 0x808080));
      t = parsedTable(
        '<table border="4" bordercolor="#00f"><tr><td>a</td></tr></table>',
      );
      expect((t.borderWidth, t.borderColor), (1, 0x0000FF));
      expect(
        parsedTable(
          '<table border="0"><tr><td>a</td></tr></table>',
        ).borderWidth,
        0,
      );
    });

    test("the table's style, when cells say nothing", () {
      final t = parsedTable(
        '<table style="border: 2px solid #999"><tr><td>a</td></tr></table>',
      );
      expect((t.borderWidth, t.borderColor), (2, 0x999999));
    });

    test('cells win over the table', () {
      final t = parsedTable(
        '<table border="1" style="border: 4px solid red">'
        '<tr><td style="border: 1px solid blue">a</td></tr></table>',
      );
      expect((t.borderWidth, t.borderColor), (1, 0x0000FF));
    });

    test('nothing said: no lines', () {
      final t = parsedTable('<table><tr><td>a</td></tr></table>');
      expect(t.hasBorder, isFalse);
    });
  });

  group('rounded corners', () {
    TableBlock rounded({double width = 1, double radius = 8}) => TableBlock(
      id: 't',
      borderWidth: width,
      cornerRadius: radius,
      rows: [
        [cell('a1'), cell('a2')],
        [cell('b1'), cell('b2')],
      ],
    );

    test('setTableBorder sets the radius, one undo step', () {
      final e = Editor(
        document: Document([rounded(radius: 0)]),
        selection: const DocSelection.collapsed(DocPosition('a1', 0)),
      );
      e.setTableBorder(radius: 12);
      expect(e.document.table('t').cornerRadius, 12);
      expect(e.document.table('t').borderWidth, 1);
      e.undo();
      expect(e.document.table('t').cornerRadius, 0);
      expect(() => e.setTableBorder(radius: -2), throwsArgumentError);
    });

    test('written with separate borders and rounded corner cells', () {
      final html = serializeHtml(Document([rounded()]));
      expect(
        html,
        contains(
          '<table style="border-collapse: separate; border-spacing: 0; '
          'border-radius: 8px">',
        ),
      );
      const line = '1px solid #bfbfbf';
      expect(
        html,
        contains(
          '<tr><td style="border: $line; border-top-left-radius: 8px">a1</td>'
          '<td style="border-top: $line; border-right: $line; '
          'border-bottom: $line; border-top-right-radius: 8px">a2</td></tr>',
        ),
      );
      expect(
        html,
        contains(
          '<tr><td style="border-left: $line; border-right: $line; '
          'border-bottom: $line; border-bottom-left-radius: 8px">b1</td>'
          '<td style="border-right: $line; border-bottom: $line; '
          'border-bottom-right-radius: 8px">b2</td></tr>',
        ),
      );
    });

    test('a merged cell covering a corner gets its rounding', () {
      final t = TableBlock(
        id: 't',
        cornerRadius: 4,
        rows: [
          [
            TableBlockCell(
              id: 'cell-a',
              blocks: [ParagraphBlock(id: 'a', text: 'a')],
              rowSpan: 2,
            ),
            cell('b'),
          ],
          [
            TableBlockCell(
              id: 'cell-x',
              blocks: [ParagraphBlock(id: 'x')],
            ),
            cell('c'),
          ],
        ],
      );
      final html = serializeHtml(Document([t]));
      expect(
        html,
        contains(
          '<td rowspan="2" style="border: 1px solid #bfbfbf; '
          'border-top-left-radius: 4px; border-bottom-left-radius: 4px">a</td>',
        ),
      );
    });

    test('one cell: every corner', () {
      final t = TableBlock(
        id: 't',
        borderWidth: 0,
        cornerRadius: 16,
        rows: [
          [cell('a')],
        ],
      );
      final html = serializeHtml(Document([t]));
      expect(html, contains('<td style="border-radius: 16px">a</td>'));
    });

    test('round trip', () {
      for (final t in [
        rounded(),
        rounded(width: 3, radius: 12),
        rounded(width: 0, radius: 4),
      ]) {
        final html = serializeHtml(Document([t]));
        final back = parsedTable(html);
        expect(back.cornerRadius, t.cornerRadius, reason: html);
        expect(back.borderWidth, t.borderWidth, reason: html);
        expect(serializeHtml(parseHtml(html)), html);
      }
    });

    test("read from another page's table", () {
      final t = parsedTable(
        '<table style="border-radius: 10px 10px 0 0">'
        '<tr><td style="border-right: 2px solid #333; '
        'border-bottom: 2px solid #333">a</td></tr></table>',
      );
      expect(t.cornerRadius, 10);
      expect((t.borderWidth, t.borderColor), (2, 0x333333));
      // A bottom line alone isn't a grid.
      expect(
        parsedTable(
          '<table><tr><td style="border-bottom: 1px solid red">a</td></tr>'
          '</table>',
        ).hasBorder,
        isFalse,
      );
    });
  });
}
