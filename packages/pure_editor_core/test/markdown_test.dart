import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

String html(Document document) => serializeHtml(document);

/// Markdown read, as the editor's HTML.
String read(String markdown) => html(parseMarkdown(markdown));

/// HTML written back as Markdown.
String write(String html, {bool keepHtml = false}) =>
    serializeMarkdown(parseHtml(html), keepHtml: keepHtml);

void main() {
  group('reading', () {
    test('headings, both kinds', () {
      expect(
        read('# One\n\n## Two ##\n\nThree\n=====\n\nFour\n----'),
        '<h1>One</h1>\n<h2>Two</h2>\n<h1>Three</h1>\n<h2>Four</h2>\n',
      );
    });

    test('emphasis by the rules', () {
      expect(
        read('*a* **b** _c_ __d__ ***e*** ~~f~~'),
        '<p><em>a</em> <strong>b</strong> <em>c</em> <strong>d</strong> '
        '<strong><em>e</em></strong> <s>f</s></p>\n',
      );
      // Not emphasis: inside words with _, spaces inside, lone stars.
      expect(
        read('snake_case_name, 2 * 3 * 4, ** no **'),
        '<p>snake_case_name, 2 * 3 * 4, ** no **</p>\n',
      );
      expect(
        read('*a **b** c* and **x *y* z**'),
        '<p><em>a </em><strong><em>b</em></strong><em> c</em> and '
        '<strong>x <em>y</em> z</strong></p>\n',
      );
    });

    test('code spans and escapes', () {
      expect(
        read(r'`a*b*` and `` x ` y `` and \*not\* \\'),
        '<p><code>a*b*</code> and <code>x ` y</code> and *not* \\</p>\n',
      );
    });

    test('links: inline, by reference, <autolinks> and bare addresses', () {
      expect(
        read(
          '[one](https://a.test) [two][r] [r] <https://c.test> '
          'and https://d.test/x.\n\n[r]: https://b.test "Title"',
        ),
        '<p><a href="https://a.test">one</a> <a href="https://b.test">two</a> '
        '<a href="https://b.test">r</a> '
        '<a href="https://c.test">https://c.test</a> and '
        '<a href="https://d.test/x">https://d.test/x</a>.</p>\n',
      );
      // Unsafe addresses are dropped, as in HTML.
      expect(read('[x](javascript:alert(1))'), '<p>x</p>\n');
    });

    test('pictures', () {
      final doc = parseMarkdown('![A *cat*](https://x.test/cat.png)');
      final image = doc.blocks.single as ImageBlock;
      expect(image.src, 'https://x.test/cat.png');
      expect(image.alt, 'A cat');
    });

    test('lists, nested and numbered', () {
      final doc = parseMarkdown(
        '- one\n- two\n  - deeper *x*\n    1. deepest\n- three\n\n'
        '3. c\n4. d',
      );
      expect(
        [
          for (final b in doc.blocks.cast<ParagraphBlock>())
            '${b.type.name}${b.indent} ${b.text}',
        ],
        [
          'bulletList0 one',
          'bulletList0 two',
          'bulletList1 deeper x',
          'numberedList2 deepest',
          'bulletList0 three',
          'numberedList0 c',
          'numberedList0 d',
        ],
      );
    });

    test('quotes, with lazy lines, and code blocks', () {
      expect(
        read('> a\nlazy\n>\n> b\n\n```dart\nx < 1\n```\n\n    indented'),
        '<blockquote><p>a lazy</p><p>b</p></blockquote>\n'
        '<pre><code>x &lt; 1\nindented</code></pre>\n',
      );
    });

    test('hard breaks', () {
      final doc = parseMarkdown('a  \nb\\\nc\nd');
      expect([
        for (final b in doc.blocks.cast<ParagraphBlock>()) b.text,
      ], anyOf(equals(['a\nb\nc d']), equals(['a', 'b', 'c d'])));
    });

    test('tables with column alignment and lines', () {
      final doc = parseMarkdown(
        '| A | B | C |\n|:--|:-:|--:|\n| 1 \\| 2 | **x** | `y` |\n| z |',
      );
      final table = doc.blocks.single as TableBlock;
      expect(table.headerRow, isTrue);
      expect(table.borderWidth, 1);
      expect(table.borderColor, TableBlock.defaultBorderColor);
      expect(table.rowCount, 3);
      String text(int r, int c) =>
          (table.cellAt(r, c).blocks.single as ParagraphBlock).text;
      BlockAlignment align(int r, int c) =>
          (table.cellAt(r, c).blocks.single as ParagraphBlock).format.alignment;
      expect(text(1, 0), '1 | 2');
      expect(text(2, 0), 'z');
      expect(text(2, 2), '');
      expect(
        [align(1, 0), align(1, 1), align(1, 2)],
        [BlockAlignment.start, BlockAlignment.center, BlockAlignment.right],
      );
    });

    test('HTML inside Markdown is kept, and made safe', () {
      expect(
        read(
          'A <u>line</u>.\n\n<p style="text-align: center">mid</p>\n\n'
          '<script>alert(1)</script>',
        ),
        '<p>A <u>line</u>.</p>\n<p style="text-align: center">mid</p>\n',
      );
    });
  });

  group('writing', () {
    test('formatting Markdown has', () {
      expect(
        write(
          '<h2>Title</h2><p><strong>b</strong>, <em>i</em>, <s>s</s>, '
          '<code>c</code>, <a href="https://x.test/a b">link</a></p>',
        ),
        '## Title\n\n**b**, *i*, ~~s~~, `c`, [link](https://x.test/a%20b)\n',
      );
    });

    test('spaces move out of emphasis; odd spots use tags or _', () {
      expect(write('<p>a<strong> b </strong>c</p>'), 'a **b** c\n');
      expect(
        write('<p>x<strong>"q"</strong>y</p>'),
        'x<strong>"q"</strong>y\n',
      );
      expect(
        write('<p><strong><em>both</em> bold</strong></p>'),
        '__*both* bold__\n',
      );
      expect(write('<p><em>a <strong>b</strong> c</em></p>'), '*a **b** c*\n');
    });

    test('escapes what would read as Markdown', () {
      expect(
        write('<p># not *a* [heading] 1_000 _x_ `y` &amp;amp;</p>'),
        r'\# not \*a\* \[heading\] 1_000 \_x\_ \`y\` \&amp;'
        '\n',
      );
      expect(write('<p>1. not a list</p>'), '1\\. not a list\n');
      expect(write('<p>- nor this</p>'), '\\- nor this\n');
    });

    test('lists, quotes, code', () {
      expect(
        write(
          '<ul><li>a<ul><li>b<ol><li>c</li></ol></li></ul></li><li>d</li></ul>'
          '<ol><li>e</li><li>f</li></ol>'
          '<blockquote><p>q1</p><p>q2</p></blockquote>'
          '<pre><code>x = `y`\nz</code></pre>',
        ),
        '- a\n  - b\n    1. c\n- d\n\n1. e\n2. f\n\n> q1\n>\n> q2\n\n'
        '```\nx = `y`\nz\n```\n',
      );
    });

    test('code with three backticks gets a longer fence', () {
      expect(write('<pre><code>```\nx</code></pre>'), '````\n```\nx\n````\n');
    });

    test('a table', () {
      expect(
        write(
          '<table><thead><tr><th>A</th><th><p style="text-align: center">B</p></th>'
          '</tr></thead><tbody><tr><td>1|2</td>'
          '<td><p style="text-align: center"><strong>x</strong></p></td></tr>'
          '</tbody></table>',
        ),
        '| A | B |\n| --- | :---: |\n| 1\\|2 | **x** |\n',
      );
    });

    test('what Markdown can\'t say is dropped', () {
      expect(
        write(
          '<p style="text-align: center"><u>u</u> '
          '<span style="color: #ff0000">red</span></p>'
          '<img src="https://x.test/a.png" alt="a" width="200" '
          'style="display: block; margin-left: auto; margin-right: auto">',
        ),
        'u red\n\n![a](https://x.test/a.png)\n',
      );
    });

    test('with keepHtml it is written as HTML instead', () {
      final markdown = write(
        '<p style="text-align: center">mid</p>'
        '<p><u>u</u> <span style="color: #ff0000">red</span> **</p>'
        '<img src="https://x.test/a.png" alt="a" width="200" '
        'style="display: block">',
        keepHtml: true,
      );
      expect(
        markdown,
        '<p style="text-align: center">mid</p>\n\n'
        '<u>u</u> <span style="color: #ff0000">red</span> \\*\\*\n\n'
        '<img src="https://x.test/a.png" alt="a" width="200" '
        'style="display: block">\n',
      );
    });
  });

  group('round trips', () {
    test('Markdown the editor writes reads back the same', () {
      const original =
          '<h1>Title</h1>\n'
          '<p>Some <strong>bold</strong>, <em>italic</em>, <s>struck</s>, '
          '<code>a`b</code>, <a href="https://x.test">a link</a>, 2 * 3 '
          'and snake_case and [brackets] and #hash.</p>\n'
          '<h3>Smaller</h3>\n'
          '<ul><li>one<ul><li>two <em>x</em></li></ul></li><li>three</li></ul>\n'
          '<ol><li>first</li><li>second</li></ol>\n'
          '<blockquote><p>q <strong>b</strong></p><p>r</p></blockquote>\n'
          '<pre><code>code\n  indented</code></pre>\n'
          '<img src="https://x.test/c.png" alt="c">\n'
          '<p><strong>x <em>y</em></strong><em>z</em></p>\n';
      final doc = parseHtml(original);
      final again = parseMarkdown(serializeMarkdown(doc));
      expect(html(again), html(doc));
    });

    test('with keepHtml, everything comes back', () {
      const original =
          '<p style="text-align: center">Centered <u>under</u> '
          '<span style="color: #c62828">red</span> '
          '<span style="background-color: #fff59d">high</span> '
          '<span style="font-family: Georgia">font</span> '
          '<span style="font-size: 24px">big</span></p>\n'
          '<figure><img src="https://x.test/c.png" alt="c" width="120" '
          'style="display: block"><figcaption>A caption</figcaption></figure>\n'
          '<p>Wrapped beside</p>\n'
          '<table style="border-collapse: collapse">\n'
          '<tbody>\n<tr><td style="border: 2px solid #000000; '
          'background-color: #e3f2fd" colspan="2">merged</td></tr>\n'
          '<tr><td style="border: 2px solid #000000">a</td>'
          '<td style="border: 2px solid #000000">b</td></tr>\n'
          '</tbody>\n</table>\n'
          '<p><br></p>\n'
          '<p>End</p>\n';
      final doc = parseHtml(original);
      final markdown = serializeMarkdown(doc, keepHtml: true);
      expect(html(parseMarkdown(markdown)), html(doc));
    });

    test('Markdown read and written again stays the same', () {
      const markdown =
          '# Title\n\n'
          'Text with **bold**, *italic*, ~~gone~~ and `code`.\n\n'
          '- a\n  - b\n- c\n\n'
          '1. one\n2. two\n\n'
          '> quoted\n\n'
          '```\ncode\n```\n\n'
          '| A | B |\n| --- | ---: |\n| 1 | 2 |\n\n'
          '![pic](https://x.test/p.png)\n';
      expect(serializeMarkdown(parseMarkdown(markdown)), markdown);
    });
  });
}
