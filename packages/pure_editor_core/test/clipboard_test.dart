import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

DocPosition at(String id, int offset) => DocPosition(id, offset);
DocSelection caret(String id, int offset) =>
    DocSelection.collapsed(at(id, offset));
DocSelection range(String a, int ao, String b, int bo) =>
    DocSelection(base: at(a, ao), extent: at(b, bo));

ParagraphBlock p(String id, [String text = '', BlockFormat? format]) =>
    ParagraphBlock(id: id, text: text, format: format ?? BlockFormat.paragraph);

TableBlockCell cell(String id, [String text = '']) =>
    TableBlockCell(id: 'cell-$id', blocks: [p(id, text)]);

Editor editorWith(List<Block> blocks, DocSelection selection) =>
    Editor(document: Document(blocks), selection: selection);

void main() {
  group('word boundaries', () {
    test('skip spaces and punctuation, then a word', () {
      const text = 'Hello, big world!';
      expect(previousWordBoundary(text, text.length), 11);
      expect(previousWordBoundary(text, 11), 7);
      expect(previousWordBoundary(text, 6), 0);
      expect(nextWordBoundary(text, 0), 5);
      expect(nextWordBoundary(text, 5), 10);
      expect(nextWordBoundary(text, 16), 17);
    });

    test('accents and digits are part of words; emoji are not', () {
      expect(nextWordBoundary('café2 ok', 0), 5);
      const text = 'hi 😀 there';
      expect(nextWordBoundary(text, 2), 11);
      expect(previousWordBoundary(text, 6), 0);
    });
  });

  group('word and document movement', () {
    Editor make(DocSelection s) =>
        editorWith([p('a', 'one two'), p('b', 'three')], s);

    test('word right goes to word ends, then into the next block', () {
      final e = make(caret('a', 0));
      e.moveWordRight();
      expect(e.selection, caret('a', 3));
      e.moveWordRight();
      expect(e.selection, caret('a', 7));
      e.moveWordRight();
      expect(e.selection, caret('b', 0));
      e.moveWordRight(extend: true);
      expect(e.selection, range('b', 0, 'b', 5));
    });

    test('word left goes to word starts, then into the previous block', () {
      final e = make(caret('b', 2));
      e.moveWordLeft();
      expect(e.selection, caret('b', 0));
      e.moveWordLeft();
      expect(e.selection, caret('a', 7));
      e.moveWordLeft(extend: true);
      expect(e.selection, range('a', 7, 'a', 4));
    });

    test('without extend, a selection moves from its start or end', () {
      final e = make(range('a', 5, 'b', 1));
      e.moveWordLeft();
      expect(e.selection, caret('a', 4));
      e.setSelection(range('b', 1, 'a', 0));
      e.moveWordRight();
      expect(e.selection, caret('b', 5));
    });

    test('document start and end', () {
      final e = make(caret('a', 3));
      e.moveToDocumentEnd(extend: true);
      expect(e.selection, range('a', 3, 'b', 5));
      e.moveToDocumentStart();
      expect(e.selection, caret('a', 0));
    });
  });

  group('word deletion', () {
    test('back to the word start, then merging at the block start', () {
      final e = editorWith([p('a', 'one'), p('b', 'two three')], caret('b', 9));
      e.deleteWordBackward();
      expect(e.document.paragraph('b').text, 'two ');
      e.deleteWordBackward();
      expect(e.document.paragraph('b').text, '');
      e.deleteWordBackward();
      expect(e.document.length, 1);
      expect(e.document.paragraph('a').text, 'one');
      e.undo();
      e.undo();
      e.undo();
      expect(e.document.paragraph('b').text, 'two three');
    });

    test('forward to the word end', () {
      final e = editorWith([p('a', 'one two')], caret('a', 3));
      e.deleteWordForward();
      expect(e.document.paragraph('a').text, 'one');
    });

    test('a selection is just deleted', () {
      final e = editorWith([p('a', 'one two')], range('a', 1, 'a', 2));
      e.deleteWordBackward();
      expect(e.document.paragraph('a').text, 'oe two');
    });
  });

  group('selected content', () {
    final picture = ImageBlock(
      id: 'i',
      src: 'https://x.test/a.png',
      alt: 'pic',
    );

    List<Block> doc() => [
      p('h', 'Title', const BlockFormat(BlockType.heading1)),
      ParagraphBlock(
        id: 'a',
        content: InlineText([
          TextRun('plain '),
          TextRun('bold', {Mark.bold}),
        ]),
      ),
      picture,
      p('b', 'after', const BlockFormat(BlockType.bulletList)),
    ];

    test('parts of paragraphs keep their format and marks', () {
      final e = editorWith(doc(), range('h', 2, 'a', 8));
      final content = e.selectedContent;
      expect(content, hasLength(2));
      expect((content[0] as ParagraphBlock).text, 'tle');
      expect((content[0] as ParagraphBlock).type, BlockType.heading1);
      final second = content[1] as ParagraphBlock;
      expect(second.text, 'plain bo');
      expect(second.content.marksOfChar(6), {Mark.bold});
      expect(e.selectedText, 'tle\nplain bo');
    });

    test('a picture counts only when wholly selected', () {
      var e = editorWith(doc(), range('a', 0, 'b', 2));
      expect(e.selectedContent.map((b) => b.id), ['a', 'i', 'b']);
      expect(e.selectedText, 'plain bold\npic\naf');
      e = editorWith(doc(), range('a', 2, 'i', 0));
      expect(e.selectedContent.map((b) => b.id), ['a']);
      e = editorWith(doc(), range('i', 0, 'i', 1));
      expect(e.selectedContent.single, picture);
    });

    test('nothing for a caret', () {
      final e = editorWith(doc(), caret('a', 2));
      expect(e.selectedContent, isEmpty);
      expect(e.selectedText, '');
    });

    test('copy and paste puts back the same content elsewhere', () {
      final e = editorWith(doc(), range('h', 0, 'b', 5));
      final copied = e.selectedContent;
      e.moveToDocumentEnd();
      e.insertNewline();
      e.insertContent(copied);
      final text = e.document.toPlainText();
      expect(
        text,
        'Title\nplain bold\npic\nafter\nTitle\nplain bold\npic\nafter',
      );
      final images = e.document.blocks.whereType<ImageBlock>().toList();
      expect(images, hasLength(2));
      expect(images[1].id, isNot('i'));
    });

    group('in tables', () {
      List<Block> withTable() => [
        p('x', 'before'),
        TableBlock(
          id: 't',
          headerRow: true,
          columnWidths: [50, 60, 70],
          rows: [
            [cell('a1', 'A1'), cell('a2', 'A2'), cell('a3', 'A3')],
            [cell('b1', 'B1'), cell('b2', 'B2'), cell('b3', 'B3')],
          ],
        ),
        p('y', 'after'),
      ];

      test('selected cells become a table of their own', () {
        final e = editorWith(withTable(), range('a2', 1, 'b3', 0));
        final table = e.selectedContent.single as TableBlock;
        expect(table.rows.map((r) => r.map((c) => c.text).toList()), [
          ['A2', 'A3'],
          ['B2', 'B3'],
        ]);
        expect(table.headerRow, isTrue);
        expect(table.columnWidths, [60, 70]);
        expect(e.selectedText, 'A2\tA3\nB2\tB3');
        e.setSelection(range('b1', 0, 'b2', 0));
        expect((e.selectedContent.single as TableBlock).headerRow, isFalse);
      });

      test('text inside one cell', () {
        final e = editorWith(withTable(), range('b2', 1, 'b2', 2));
        expect(e.selectedText, '2');
      });

      test('a whole table with the text around it', () {
        final e = editorWith(withTable(), range('x', 3, 'y', 2));
        expect(e.selectedContent.map((b) => b.id), ['x', 't', 'y']);
        expect(e.selectedText, 'ore\nA1\tA2\tA3\nB1\tB2\tB3\naf');
      });

      test('pasted cells become a new table between paragraphs', () {
        final e = editorWith(withTable(), range('a1', 0, 'b2', 0));
        final copied = e.selectedContent;
        e.setSelection(caret('y', 5));
        e.insertContent(copied);
        final tables = e.document.blocks.whereType<TableBlock>().toList();
        expect(tables, hasLength(2));
        expect(tables[1].columnCount, 2);
        expect(tables[1].id, isNot('t'));
        expect(
          tables[1].cells.map((c) => c.blocks.single.id),
          everyElement(isNot(anyOf('a1', 'a2', 'b1', 'b2'))),
        );
      });
    });
  });

  group('HTML clipboard', () {
    test('the selection as HTML', () {
      final e = editorWith([
        p('h', 'Title', const BlockFormat(BlockType.heading1)),
        ParagraphBlock(
          id: 'a',
          content: InlineText([
            TextRun('some '),
            TextRun('bold', {Mark.bold}),
            TextRun(' text'),
          ]),
        ),
      ], range('h', 2, 'a', 9));
      expect(
        e.selectedHtml,
        '<h1>tle</h1>\n<p>some <strong>bold</strong></p>\n',
      );
      e.setSelection(caret('a', 1));
      expect(e.selectedHtml, '');
    });

    test('HTML from a browser: a whole document with meta and styles', () {
      final e = editorWith([p('a', 'ab')], caret('a', 1));
      e.insertHtml(
        '<html><head><meta charset="utf-8"><style>p{color:red}</style>'
        '</head><body><!--StartFragment--><span style="color: rgb(0,0,0)">'
        'X<b>Y</b></span><!--EndFragment--></body></html>',
      );
      final a = e.document.paragraph('a');
      expect(a.text, 'aXYb');
      expect(a.content.marksOfChar(2), {Mark.bold});
      expect(e.selection, caret('a', 3));
    });

    test('HTML from Google Docs: styles on spans, a normal-weight wrapper', () {
      final e = editorWith([p('a')], caret('a', 0));
      e.insertHtml(
        '<meta charset="utf-8"><b style="font-weight:normal;" '
        'id="docs-internal-guid-1234"><h2 dir="ltr"><span>Heading</span></h2>'
        '<p dir="ltr" style="line-height:1.38;"><span style="font-weight:700;">'
        'Bold</span><span style="font-weight:400;"> and </span>'
        '<span style="font-style:italic;">italic</span></p>'
        '<ul><li dir="ltr"><p dir="ltr"><span>item</span></p></li></ul></b>',
      );
      final blocks = e.document.blocks.cast<ParagraphBlock>();
      expect(blocks.map((b) => b.text), ['Heading', 'Bold and italic', 'item']);
      expect(blocks[0].type, BlockType.heading2);
      expect(blocks[1].content.marksOfChar(0), {Mark.bold});
      expect(blocks[1].content.marksOfChar(5), isEmpty);
      expect(blocks[1].content.marksOfChar(9), {Mark.italic});
      expect(blocks[2].type, BlockType.bulletList);
    });

    test('HTML from Word: conditional comments and Office tags', () {
      final e = editorWith([p('a')], caret('a', 0));
      e.insertHtml(
        '<html xmlns:o="urn:schemas-microsoft-com:office:office"><head>'
        '<!--[if gte mso 9]><xml><o:OfficeDocumentSettings>'
        '</o:OfficeDocumentSettings></xml><![endif]--></head><body>'
        '<!--StartFragment--><p class=MsoNormal><b>Bold<o:p></o:p></b></p>'
        '<p class=MsoNormal>Plain<o:p></o:p></p><!--EndFragment--></body>'
        '</html>',
      );
      final blocks = e.document.blocks.cast<ParagraphBlock>();
      expect(blocks.map((b) => b.text), ['Bold', 'Plain']);
      expect(blocks[0].content.marksOfChar(0), {Mark.bold});
    });

    test('unsafe HTML is cleaned; empty HTML changes nothing', () {
      final e = editorWith([p('a', 'x')], caret('a', 1));
      e.insertHtml(
        '<p>ok<script>alert(1)</script>'
        '<a href="javascript:alert(1)">link</a></p>',
      );
      final a = e.document.paragraph('a');
      expect(a.text, 'xoklink');
      expect(
        a.content.marksOfChar(4).where((m) => m.type == MarkType.link),
        isEmpty,
      );
      final before = e.document;
      e.insertHtml('<html><body> <!-- nothing --> </body></html>');
      expect(e.document, same(before));
      expect(e.canUndo, isTrue);
      e.undo();
      expect(e.document.paragraph('a').text, 'x');
    });

    test('copy as HTML and paste it back keeps tables', () {
      final e = editorWith([
        p('x', 'before'),
        TableBlock(
          id: 't',
          rows: [
            [cell('a1', 'A1'), cell('a2', 'A2')],
          ],
        ),
        p('y', 'after'),
      ], range('x', 0, 'y', 5));
      final html = e.selectedHtml;
      e.moveToDocumentEnd();
      e.insertNewline();
      e.insertHtml(html);
      expect(e.document.blocks.whereType<TableBlock>(), hasLength(2));
      expect(
        e.document.toPlainText(),
        'before\nA1\tA2\nafter\nbefore\nA1\tA2\nafter',
      );
    });

    test('HTML from macOS/iOS (RTF converted): class rules in <style>', () {
      final e = editorWith([p('a')], caret('a', 0));
      e.insertHtml(
        '<html><head><style type="text/css">\n'
        "p.p1 {margin: 0.0px; font: 13.0px 'Helvetica Neue'}\n"
        'span.s1 {font: bold 13.0px Helvetica}\n'
        '.s2, span.s3 {text-decoration: underline}\n'
        '</style></head><body><p class="p1">a <span class="s1">b</span> '
        '<span class="s2">c</span> <span class="s3 s1">d</span></p>'
        '</body></html>',
      );
      final a = e.document.paragraph('a');
      expect(a.text, 'a b c d');
      expect(a.content.marksOfChar(0), isEmpty);
      expect(a.content.marksOfChar(2), {Mark.bold});
      expect(a.content.marksOfChar(4), {Mark.underline});
      expect(a.content.marksOfChar(6), {Mark.bold, Mark.underline});
    });
  });
}
