import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

String html(Editor e) => serializeHtml(e.document).trim();

ParagraphBlock first(Document d) => d.blocks.whereType<ParagraphBlock>().first;

void main() {
  test('the first letter decides', () {
    expect(strongDirectionOf('שלום'), BlockDirection.rtl);
    expect(strongDirectionOf('مرحبا'), BlockDirection.rtl);
    expect(strongDirectionOf('hello שלום'), BlockDirection.ltr);
    expect(strongDirectionOf('123, שלום'), BlockDirection.rtl);
    expect(strongDirectionOf('Ça va'), BlockDirection.ltr);
    expect(strongDirectionOf('12 + 3 = 15 👍'), isNull);
    expect(strongDirectionOf(''), isNull);
    final p = ParagraphBlock(id: 'a', text: '42');
    expect(p.directionOr(), BlockDirection.ltr);
    expect(p.directionOr(BlockDirection.rtl), BlockDirection.rtl);
  });

  test('setting and toggling the direction; one undo step each', () {
    final e = Editor(
      document: Document([
        ParagraphBlock(id: 'a', text: 'hello'),
        ParagraphBlock(id: 'b', text: 'שלום'),
      ]),
      selection: DocSelection.collapsed(const DocPosition('a', 0)),
    );
    expect(e.direction, BlockDirection.ltr);
    e.setSelection(
      const DocSelection(
        base: DocPosition('a', 0),
        extent: DocPosition('b', 1),
      ),
    );
    expect(e.direction, isNull); // mixed
    e.toggleDirection();
    expect(e.document.paragraph('a').format.direction, BlockDirection.rtl);
    expect(e.document.paragraph('b').format.direction, BlockDirection.rtl);
    expect(e.direction, BlockDirection.rtl);
    e.toggleDirection();
    expect(e.direction, BlockDirection.ltr);
    e.undo();
    expect(e.direction, BlockDirection.rtl);
    e.setDirection(BlockDirection.auto);
    expect(e.direction, isNull);

    // Empty lines follow the app's direction.
    e.defaultDirection = BlockDirection.rtl;
    expect(e.directionOf(ParagraphBlock(id: 'x')), BlockDirection.rtl);
  });

  test('Enter and "# " keep the direction', () {
    final e = Editor(
      document: Document([
        ParagraphBlock(
          id: 'a',
          text: 'ab',
          format: const BlockFormat(
            BlockType.paragraph,
            0,
            BlockAlignment.start,
            false,
            BlockDirection.rtl,
          ),
        ),
      ]),
      selection: DocSelection.collapsed(const DocPosition('a', 2)),
    );
    e.insertNewline();
    final second = e.document.blocks.last as ParagraphBlock;
    expect(second.format.direction, BlockDirection.rtl);
    e.insertText('#');
    e.insertText(' ');
    final heading = e.document.blocks.last as ParagraphBlock;
    expect(heading.type, BlockType.heading1);
    expect(heading.format.direction, BlockDirection.rtl);
  });

  test('alignment: the start side follows the direction', () {
    final e = Editor(
      document: Document([ParagraphBlock(id: 'a', text: 'שלום')]),
      selection: DocSelection.collapsed(const DocPosition('a', 0)),
    );
    e.setAlignment(BlockAlignment.right);
    expect(e.alignment, BlockAlignment.start);
    e.setAlignment(BlockAlignment.left);
    expect(e.alignment, BlockAlignment.left);
    expect(html(e), '<p dir="auto" style="text-align: left">שלום</p>');
    e.setDirection(BlockDirection.ltr);
    e.setAlignment(BlockAlignment.left);
    expect(e.alignment, BlockAlignment.start);
    expect(html(e), '<p dir="ltr">שלום</p>');
  });

  test('HTML: dir and direction, inherited, and written back', () {
    Document read(String s) => parseHtml(s);
    expect(
      first(read('<p dir="rtl">abc</p>')).format.direction,
      BlockDirection.rtl,
    );
    expect(
      first(read('<p style="direction: rtl">abc</p>')).format.direction,
      BlockDirection.rtl,
    );
    final doc = read(
      '<div dir="rtl"><p>א</p><ul><li>ב</li></ul>'
      '<p dir="ltr">c</p></div><p>d</p>',
    );
    final blocks = doc.blocks.cast<ParagraphBlock>();
    expect(blocks.map((b) => b.format.direction), [
      BlockDirection.rtl,
      BlockDirection.rtl,
      BlockDirection.ltr,
      BlockDirection.auto,
    ]);
    expect(
      serializeHtml(doc).trim(),
      '<p dir="rtl">א</p>\n<ul><li dir="rtl">ב</li></ul>\n'
      '<p dir="ltr">c</p>\n<p>d</p>',
    );

    // Google Docs writes the natural side out: it is the start side.
    final gdocs = first(
      read('<p dir="rtl" style="text-align: right">שלום</p>'),
    );
    expect(gdocs.format.alignment, BlockAlignment.start);
    expect(
      first(read('<p style="text-align: left">hi</p>')).format.alignment,
      BlockAlignment.start,
    );
    expect(
      first(read('<p style="text-align: right">שלום</p>')).format.alignment,
      BlockAlignment.start,
    );
    expect(
      first(read('<p style="text-align: left">שלום</p>')).format.alignment,
      BlockAlignment.left,
    );

    // Right-to-left text without a dir gets dir="auto", and reads back.
    final hebrew = Document([ParagraphBlock(id: 'a', text: 'שלום world')]);
    final written = serializeHtml(hebrew).trim();
    expect(written, '<p dir="auto">שלום world</p>');
    expect(first(read(written)).format.direction, BlockDirection.auto);
  });

  test('Markdown keeps a set direction as HTML with keepHtml', () {
    final doc = Document([
      ParagraphBlock(
        id: 'a',
        text: 'abc',
        format: const BlockFormat(
          BlockType.paragraph,
          0,
          BlockAlignment.start,
          false,
          BlockDirection.rtl,
        ),
      ),
      ParagraphBlock(id: 'b', text: 'שלום'),
    ]);
    expect(
      serializeMarkdown(doc, keepHtml: true).trim(),
      '<p dir="rtl">abc</p>\n\nשלום',
    );
    expect(serializeMarkdown(doc).trim(), 'abc\n\nשלום');
  });
}
