import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

DocPosition at(String blockId, int offset) => DocPosition(blockId, offset);
DocSelection range(String a, int ao, String b, int bo) =>
    DocSelection(base: at(a, ao), extent: at(b, bo));
DocSelection caret(String blockId, int offset) =>
    DocSelection.collapsed(at(blockId, offset));

Editor editorWith(List<String> lines, {DocSelection? selection}) => Editor(
  document: Document([
    for (var i = 0; i < lines.length; i++)
      ParagraphBlock(id: 'p$i', text: lines[i]),
  ]),
  selection: selection,
);

String html(Editor e) => serializeHtml(e.document).trim();

void main() {
  insertContentTests();
  group('InlineText', () {
    test('normalizes: drops empty runs, merges equal neighbours', () {
      final t = InlineText([
        TextRun('a', {Mark.bold}),
        TextRun(''),
        TextRun('b', {Mark.bold}),
        TextRun('c'),
      ]);
      expect(t.runs, [
        TextRun('ab', {Mark.bold}),
        TextRun('c'),
      ]);
    });

    test('slice keeps formatting', () {
      final t = InlineText([
        TextRun('abc', {Mark.bold}),
        TextRun('def'),
      ]);
      expect(
        t.slice(2, 4),
        InlineText([
          TextRun('c', {Mark.bold}),
          TextRun('d'),
        ]),
      );
      expect(t.slice(0, 0), InlineText.empty);
    });

    test('addMark replaces a mark of the same type', () {
      final t = InlineText.plain('link', {const Mark.link('a')});
      expect(
        t.addMark(0, 4, const Mark.link('b')),
        InlineText.plain('link', {const Mark.link('b')}),
      );
    });

    test('equal content compares equal regardless of how it was built', () {
      final a = InlineText.plain('ab', {Mark.italic, Mark.bold});
      final b =
          InlineText.plain('a', {Mark.bold, Mark.italic}) +
          InlineText.plain('b', {Mark.italic, Mark.bold});
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });
  });

  group('toggleMark on a selection', () {
    test('adds a mark, toggling again removes it', () {
      final e = editorWith(['hello world'], selection: range('p0', 0, 'p0', 5));
      e.toggleMark(Mark.bold);
      expect(html(e), '<p><strong>hello</strong> world</p>');
      expect(e.isMarkActive(MarkType.bold), isTrue);
      e.toggleMark(Mark.bold);
      expect(html(e), '<p>hello world</p>');
    });

    test('partly formatted selection: first toggle formats all of it', () {
      final e = editorWith(['abcd'], selection: range('p0', 1, 'p0', 2));
      e.toggleMark(Mark.bold);
      e.setSelection(range('p0', 0, 'p0', 4));
      expect(e.isMarkActive(MarkType.bold), isFalse);
      e.toggleMark(Mark.bold);
      expect(html(e), '<p><strong>abcd</strong></p>');
    });

    test('works across paragraphs', () {
      final e = editorWith(['one', 'two'], selection: range('p0', 1, 'p1', 2));
      e.toggleMark(Mark.italic);
      expect(html(e), '<p>o<em>ne</em></p>\n<p><em>tw</em>o</p>');
    });

    test('keeps the selection and is one undo step', () {
      final sel = range('p0', 0, 'p1', 3);
      final e = editorWith(['one', 'two'], selection: sel);
      e.toggleMark(Mark.underline);
      expect(e.selection, sel);
      e.undo();
      expect(html(e), '<p>one</p>\n<p>two</p>');
      e.redo();
      expect(html(e), '<p><u>one</u></p>\n<p><u>two</u></p>');
    });
  });

  group('typing marks', () {
    test('typed text continues the formatting before the caret', () {
      final e = editorWith(['ab'], selection: range('p0', 0, 'p0', 2));
      e.toggleMark(Mark.bold);
      e.setSelection(caret('p0', 2));
      e.insertText('c');
      expect(html(e), '<p><strong>abc</strong></p>');
    });

    test('toggling with a caret affects only the next typed text', () {
      final e = editorWith(['ab'], selection: caret('p0', 2));
      e.toggleMark(Mark.bold);
      expect(e.isMarkActive(MarkType.bold), isTrue);
      expect(e.document.toPlainText(), 'ab'); // nothing changed yet
      e.insertText('X');
      expect(html(e), '<p>ab<strong>X</strong></p>');
    });

    test('moving the caret forgets a pending toggle', () {
      final e = editorWith(['ab'], selection: caret('p0', 2));
      e.toggleMark(Mark.bold);
      e.moveLeft();
      e.insertText('X');
      expect(html(e), '<p>aXb</p>');
    });

    test('typing after a link does not extend the link', () {
      final e = editorWith(['site'], selection: range('p0', 0, 'p0', 4));
      e.setLink('https://example.com');
      e.setSelection(caret('p0', 4));
      e.insertText('!');
      expect(html(e), '<p><a href="https://example.com">site</a>!</p>');
    });

    test('IME replacement keeps the replaced text\'s formatting', () {
      final e = editorWith(['teh'], selection: range('p0', 0, 'p0', 3));
      e.toggleMark(Mark.italic);
      e.setSelection(caret('p0', 3));
      e.replaceText('p0', 0, 3, 'the');
      expect(html(e), '<p><em>the</em></p>');
    });

    test('backspace + undo restores formatted text exactly', () {
      final e = editorWith(['abc'], selection: range('p0', 1, 'p0', 2));
      e.toggleMark(Mark.bold);
      final formatted = e.document;
      e.setSelection(caret('p0', 2));
      e.deleteBackward();
      expect(html(e), '<p>ac</p>');
      e.undo();
      expect(e.document, formatted);
    });

    test('split and merge keep formatting', () {
      final e = editorWith(['abcd'], selection: range('p0', 0, 'p0', 4));
      e.toggleMark(Mark.bold);
      e.setSelection(caret('p0', 2));
      e.insertNewline();
      expect(html(e), '<p><strong>ab</strong></p>\n<p><strong>cd</strong></p>');
      e.deleteBackward();
      expect(html(e), '<p><strong>abcd</strong></p>');
    });
  });

  group('links', () {
    test('setLink on a selection, linkAtSelection reads it back', () {
      final e = editorWith(['go here'], selection: range('p0', 3, 'p0', 7));
      e.setLink('https://a.com');
      expect(html(e), '<p>go <a href="https://a.com">here</a></p>');
      e.setSelection(caret('p0', 5));
      expect(e.linkAtSelection, 'https://a.com');
      expect(e.isMarkActive(MarkType.link), isTrue);
    });

    test('removing with a caret unlinks the whole link', () {
      final e = editorWith(['go here'], selection: range('p0', 3, 'p0', 7));
      e.setLink('https://a.com');
      e.setSelection(caret('p0', 5));
      e.setLink(null);
      expect(html(e), '<p>go here</p>');
    });

    test('adding with a caret inserts the URL as linked text', () {
      final e = editorWith(['see '], selection: caret('p0', 4));
      e.setLink('https://a.com');
      expect(html(e), '<p>see <a href="https://a.com">https://a.com</a></p>');
      expect(e.selection, caret('p0', 17));
    });
  });

  test('clearFormatting removes all marks', () {
    final e = editorWith(['abc'], selection: range('p0', 0, 'p0', 3));
    e.toggleMark(Mark.bold);
    e.toggleMark(Mark.italic);
    e.setLink('https://a.com');
    e.clearFormatting();
    expect(html(e), '<p>abc</p>');
  });
}

void insertContentTests() {
  group('insertContent', () {
    ParagraphBlock b(String s) =>
        ParagraphBlock(id: 'x', content: InlineText.plain(s, {Mark.bold}));

    test('single paragraph goes inline at the caret', () {
      final e = editorWith(['ad'], selection: caret('p0', 1));
      e.insertContent([b('bc')]);
      expect(html(e), '<p>a<strong>bc</strong>d</p>');
      expect(e.selection, caret('p0', 3));
    });

    test('several paragraphs split around the caret; one undo step', () {
      final e = editorWith(['ad'], selection: caret('p0', 1));
      e.insertContent([b('1'), ParagraphBlock(id: 'y', text: '2'), b('3')]);
      expect(
        html(e),
        '<p>a<strong>1</strong></p>\n<p>2</p>\n<p><strong>3</strong>d</p>',
      );
      e.undo();
      expect(html(e), '<p>ad</p>');
    });

    test('replaces the selection (load HTML = select all + insert)', () {
      final e = editorWith(['old', 'stuff']);
      e.selectAll();
      e.insertContent(parseHtml('<p>new <em>doc</em></p><p>2</p>').blocks);
      expect(html(e), '<p>new <em>doc</em></p>\n<p>2</p>');
    });
  });
}
