import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

DocPosition at(String id, int offset) => DocPosition(id, offset);
DocSelection caret(String id, int offset) =>
    DocSelection.collapsed(at(id, offset));
DocSelection range(String a, int ao, String b, int bo) =>
    DocSelection(base: at(a, ao), extent: at(b, bo));

ParagraphBlock p(String id, [String text = '', BlockFormat? format]) =>
    ParagraphBlock(id: id, text: text, format: format ?? BlockFormat.paragraph);

Editor editorWith(List<Block> blocks, DocSelection selection) =>
    Editor(document: Document(blocks), selection: selection);

const center = BlockFormat(BlockType.paragraph, 0, BlockAlignment.center);

void main() {
  group('CSS colours', () {
    test('hex, rgb(), rgba() and names', () {
      expect(parseCssColor('#f00'), 0xFF0000);
      expect(parseCssColor('#1A2b3C'), 0x1A2B3C);
      expect(parseCssColor('#1a2b3cff'), 0x1A2B3C);
      expect(parseCssColor('rgb(255, 128, 0)'), 0xFF8000);
      expect(parseCssColor('rgb(255 128 0 / 50%)'), 0xFF8000);
      expect(parseCssColor('rgba(0,0,255,0.8)'), 0x0000FF);
      expect(parseCssColor('rgb(100%, 0%, 0%)'), 0xFF0000);
      expect(parseCssColor(' Orange '), 0xFFA500);
    });

    test('transparent and nonsense are no colour', () {
      expect(parseCssColor('transparent'), isNull);
      expect(parseCssColor('rgba(0, 0, 0, 0)'), isNull);
      expect(parseCssColor('#ff000000'), isNull);
      expect(parseCssColor('#12'), isNull);
      expect(parseCssColor('rgb(1, 2)'), isNull);
      expect(parseCssColor('expression(alert(1))'), isNull);
      expect(formatCssColor(0x0A0B0C), '#0a0b0c');
    });
  });

  group('colour marks', () {
    test('applying a colour replaces the previous one', () {
      final e = editorWith([p('a', 'hello')], range('a', 0, 'a', 5));
      e.applyMark(const Mark.textColor(0xFF0000));
      e.applyMark(const Mark.textColor(0x0000FF));
      e.applyMark(const Mark.highlight(0xFFFF00));
      final marks = e.document.paragraph('a').content.marksOfChar(0);
      expect(marks, {
        const Mark.textColor(0x0000FF),
        const Mark.highlight(0xFFFF00),
      });
      expect(
        e.markOfType(MarkType.textColor).mark,
        const Mark.textColor(0x0000FF),
      );
      e.removeMarkType(MarkType.highlight);
      expect(e.document.paragraph('a').content.marksOfChar(0), {
        const Mark.textColor(0x0000FF),
      });
    });

    test('a colour chosen at the caret colours the typed text only', () {
      final e = editorWith([p('a', 'ab')], caret('a', 1));
      e.applyMark(const Mark.textColor(0x00AA00));
      e.insertText('X');
      final content = e.document.paragraph('a').content;
      expect(content.text, 'aXb');
      expect(content.marksOfChar(0), isEmpty);
      expect(content.marksOfChar(1), {const Mark.textColor(0x00AA00)});
      expect(content.marksOfChar(2), isEmpty);
    });

    test('colours go out as spans and come back', () {
      final doc = Document([
        ParagraphBlock(
          id: 'a',
          content: InlineText([
            TextRun('red ', {const Mark.textColor(0xCC0000)}),
            TextRun('marked', {
              const Mark.textColor(0xCC0000),
              const Mark.highlight(0xFFF59D),
              Mark.bold,
            }),
          ]),
        ),
      ]);
      final html = serializeHtml(doc);
      expect(
        html,
        '<p><span style="color: #cc0000">red '
        '<span style="background-color: #fff59d"><strong>marked</strong>'
        '</span></span></p>\n',
      );
      expect(
        parseHtml(html).paragraph('h0').content,
        doc.paragraph('a').content,
      );
    });
  });

  group('colours from pasted HTML', () {
    InlineText parse(String html) =>
        (parseHtml(html).blocks.single as ParagraphBlock).content;

    test(
      'Google Docs: black text and transparent backgrounds are no colour',
      () {
        final content = parse(
          '<p><span style="color:#000000;background-color:transparent">plain '
          '</span><span style="color:#ff0000;background-color:#ffff00">'
          'both</span></p>',
        );
        expect(content.marksOfChar(0), isEmpty);
        expect(content.marksOfChar(6), {
          const Mark.textColor(0xFF0000),
          const Mark.highlight(0xFFFF00),
        });
      },
    );

    test('<font color>, <mark>, the background shorthand and class rules', () {
      final content = parse(
        '<style>.hl{background: rgb(200, 230, 255) none}</style>'
        '<p><font color="blue">a</font><mark>b</mark>'
        '<span class="hl">c</span>'
        '<span style="background:#fff">d</span></p>',
      );
      expect(content.marksOfChar(0), {const Mark.textColor(0x0000FF)});
      expect(content.marksOfChar(1), {const Mark.highlight(0xFFFF00)});
      expect(content.marksOfChar(2), {const Mark.highlight(0xC8E6FF)});
      expect(content.marksOfChar(3), isEmpty);
    });

    test('an inner colour wins; inner black cancels an outer colour', () {
      final content = parse(
        '<p style="color: green">g<span style="color: red">r</span>'
        '<span style="color: black">k</span></p>',
      );
      expect(content.marksOfChar(0), {const Mark.textColor(0x008000)});
      expect(content.marksOfChar(1), {const Mark.textColor(0xFF0000)});
      expect(content.marksOfChar(2), isEmpty);
    });

    test('unsafe values in colour styles are ignored', () {
      final content = parse(
        '<p><span style="color: url(javascript:alert(1)); '
        'background: expression(1)">x</span></p>',
      );
      expect(content.marksOfChar(0), isEmpty);
    });
  });

  group('alignment', () {
    test('setAlignment aligns every selected block, as one undo step', () {
      final e = editorWith([
        p('a', 'one'),
        p('b', 'two', const BlockFormat(BlockType.bulletList, 1)),
        p('c', 'three'),
      ], range('a', 1, 'b', 1));
      expect(e.alignment, BlockAlignment.start);
      e.setAlignment(BlockAlignment.center);
      expect(e.document.paragraph('a').format, center);
      expect(
        e.document.paragraph('b').format,
        const BlockFormat(BlockType.bulletList, 1, BlockAlignment.center),
      );
      expect(e.document.paragraph('c').format, BlockFormat.paragraph);
      expect(e.alignment, BlockAlignment.center);
      e.setSelection(range('a', 0, 'c', 1));
      expect(e.alignment, isNull);
      e.undo();
      expect(e.document.paragraph('a').format, BlockFormat.paragraph);
      expect(e.document.paragraph('b').format.alignment, BlockAlignment.start);
    });

    test('changing the block type or indent keeps the alignment', () {
      final e = editorWith([p('a', 'one', center)], caret('a', 1));
      e.setBlockType(BlockType.heading1);
      expect(
        e.document.paragraph('a').format,
        const BlockFormat(BlockType.heading1, 0, BlockAlignment.center),
      );
      e.setBlockType(BlockType.bulletList);
      e.indent();
      expect(
        e.document.paragraph('a').format,
        const BlockFormat(BlockType.bulletList, 1, BlockAlignment.center),
      );
      e.setBlockType(BlockType.bulletList); // toggles back to a paragraph
      expect(e.document.paragraph('a').format, center);
    });

    test('Enter continues the alignment, also after a heading', () {
      final e = editorWith([
        p(
          'a',
          'Title',
          const BlockFormat(BlockType.heading1, 0, BlockAlignment.right),
        ),
      ], caret('a', 5));
      e.insertNewline();
      final next = e.document.blocks[1] as ParagraphBlock;
      expect(
        next.format,
        const BlockFormat(BlockType.paragraph, 0, BlockAlignment.right),
      );
    });

    test('Backspace at the start of a centered paragraph merges it', () {
      final e = editorWith([p('a', 'ab'), p('b', 'cd', center)], caret('b', 0));
      e.deleteBackward();
      expect(e.document.blocks, hasLength(1));
      expect(e.document.paragraph('a').text, 'abcd');
    });

    test(
      'Backspace at the start of a centered heading keeps the centering',
      () {
        final e = editorWith([
          p(
            'a',
            'T',
            const BlockFormat(BlockType.heading2, 0, BlockAlignment.center),
          ),
        ], caret('a', 0));
        e.deleteBackward();
        expect(e.document.paragraph('a').format, center);
      },
    );

    test('markdown shortcuts work in an aligned paragraph and keep it', () {
      final e = editorWith([p('a', '', center)], caret('a', 0));
      e.insertText('#');
      e.insertText(' ');
      expect(
        e.document.paragraph('a').format,
        const BlockFormat(BlockType.heading1, 0, BlockAlignment.center),
      );
    });

    test('alignment goes out as text-align and comes back', () {
      final doc = Document([
        p('a', 'mid', center),
        p(
          'b',
          'Head',
          const BlockFormat(BlockType.heading2, 0, BlockAlignment.right),
        ),
        p(
          'c',
          'item',
          const BlockFormat(BlockType.bulletList, 0, BlockAlignment.justify),
        ),
        p('d', 'left'),
      ]);
      final html = serializeHtml(doc);
      expect(
        html,
        '<p style="text-align: center">mid</p>\n'
        '<h2 style="text-align: right">Head</h2>\n'
        '<ul><li style="text-align: justify">item</li></ul>\n'
        '<p>left</p>\n',
      );
      final back = parseHtml(html).blocks.cast<ParagraphBlock>();
      expect(
        back.map((b) => b.format),
        doc.blocks.map((b) => (b as ParagraphBlock).format),
      );
    });

    test('pasted alignment: align attribute, class rules, inherited', () {
      final blocks = parseHtml(
        '<style>p.c{text-align:center}</style>'
        '<div align="right"><p>inherited</p></div>'
        '<p class="c">by class</p>'
        '<pre style="text-align:center">code</pre>',
      ).blocks.cast<ParagraphBlock>();
      expect(blocks.map((b) => b.format.alignment), [
        BlockAlignment.right,
        BlockAlignment.center,
        BlockAlignment.start, // code blocks keep the start side
      ]);
    });
  });
}
