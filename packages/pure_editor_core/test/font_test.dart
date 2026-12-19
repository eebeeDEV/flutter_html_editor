import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

DocSelection range(int start, int end) => DocSelection(
  base: DocPosition('p0', start),
  extent: DocPosition('p0', end),
);
DocSelection caret(int offset) =>
    DocSelection.collapsed(DocPosition('p0', offset));

Editor editorWith(String text, {DocSelection? selection}) => Editor(
  document: Document([ParagraphBlock(id: 'p0', text: text)]),
  selection: selection,
);

String html(Editor e) => serializeHtml(e.document).trim();

const georgia = Mark.fontFamily('Georgia');
const big = Mark.fontSize(24);

void main() {
  group('font on a selection', () {
    test('changes only the selected word', () {
      final e = editorWith('one two three', selection: range(4, 7));
      e.applyMark(georgia);
      expect(
        html(e),
        '<p>one <span style="font-family: Georgia">two</span> three</p>',
      );
    });

    test('a second font replaces the first; size combines with family', () {
      final e = editorWith('word', selection: range(0, 4));
      e.applyMark(georgia);
      e.applyMark(const Mark.fontFamily('Times New Roman'));
      e.applyMark(big);
      expect(
        html(e),
        '<p><span style="font-family: \'Times New Roman\'">'
        '<span style="font-size: 24px">word</span></span></p>',
      );
    });

    test('removeMarkType goes back to the default font', () {
      final e = editorWith('word', selection: range(0, 4));
      e.applyMark(georgia);
      e.removeMarkType(MarkType.fontFamily);
      expect(html(e), '<p>word</p>');
    });

    test('is one undo step', () {
      final e = editorWith('word', selection: range(0, 4));
      e.applyMark(big);
      e.undo();
      expect(html(e), '<p>word</p>');
    });
  });

  group('font with a caret (nothing selected)', () {
    test('applies to the next typed text only', () {
      final e = editorWith('hello world', selection: caret(5));
      e.applyMark(georgia);
      expect(html(e), '<p>hello world</p>'); // nothing else changed
      e.insertText(' new');
      expect(
        html(e),
        '<p>hello<span style="font-family: Georgia"> new</span> world</p>',
      );
    });

    test('typing then continues in that font', () {
      final e = editorWith('', selection: caret(0));
      e.applyMark(big);
      for (final ch in 'abc'.split('')) {
        e.insertText(ch);
      }
      expect(html(e), '<p><span style="font-size: 24px">abc</span></p>');
    });

    test('moving the caret forgets an unused font choice', () {
      final e = editorWith('ab', selection: caret(1));
      e.applyMark(georgia);
      e.moveRight();
      e.insertText('c');
      expect(html(e), '<p>abc</p>');
    });
  });

  group('markOfType (what the font pickers show)', () {
    test('caret: the font the next text gets', () {
      final e = editorWith('ab', selection: range(0, 2));
      e.applyMark(georgia);
      e.setSelection(caret(2));
      expect(e.markOfType(MarkType.fontFamily), (mark: georgia, mixed: false));
      expect(e.markOfType(MarkType.fontSize), (mark: null, mixed: false));
    });

    test('selection with two fonts is mixed', () {
      final e = editorWith('ab', selection: range(0, 1));
      e.applyMark(georgia);
      e.setSelection(range(0, 2));
      expect(e.markOfType(MarkType.fontFamily), (mark: null, mixed: true));
    });
  });

  group('HTML', () {
    test('round-trips', () {
      const input =
          '<p>a <span style="font-family: Georgia">b</span> '
          '<span style="font-size: 13.33px">c</span></p>';
      expect(serializeHtml(parseHtml(input)).trim(), input);
    });

    test('reads font styles from other editors', () {
      final doc = parseHtml(
        '<p><span style="font-family: &quot;Comic Sans MS&quot;, cursive; '
        'font-size: 12pt">x</span><font face="Verdana">y</font></p>',
      );
      final runs = (doc.blocks.single as ParagraphBlock).content.runs;
      expect(runs[0].marks, {
        const Mark.fontFamily('Comic Sans MS'),
        const Mark.fontSize(16),
      });
      expect(runs[1].marks, {const Mark.fontFamily('Verdana')});
    });

    test('unsafe or unknown font values are dropped', () {
      final doc = parseHtml(
        '<p><span style="font-family: x\';background:url(evil)">a</span>'
        '<span style="font-family: inherit; font-size: 9999px">b</span>'
        '<span style="font-size: calc(1px + 2px)">c</span></p>',
      );
      expect(serializeHtml(doc).trim(), '<p>abc</p>');
    });

    test('parseCssFontSize units', () {
      expect(parseCssFontSize('18px'), 18);
      expect(parseCssFontSize('12pt'), 16);
      expect(parseCssFontSize('1.5em'), 24);
      expect(parseCssFontSize('large'), 18);
      expect(parseCssFontSize('-3px'), isNull);
    });
  });
}
