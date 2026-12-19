import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

DocSelection range(String id, int from, int to) =>
    DocSelection(base: DocPosition(id, from), extent: DocPosition(id, to));

Set<MarkType> marksAt(Editor e, String id, int index) => {
  for (final m in e.document.paragraph(id).content.marksOfChar(index)) m.type,
};

String html(Editor e) => serializeHtml(e.document).trim();

void main() {
  test('toggling superscript and subscript; each replaces the other', () {
    final e = Editor(
      document: Document([ParagraphBlock(id: 'a', text: 'x2 H2O')]),
      selection: range('a', 1, 2),
    );
    e.toggleMark(Mark.superscript);
    expect(html(e), '<p>x<sup>2</sup> H2O</p>');
    expect(e.isMarkActive(MarkType.superscript), isTrue);
    e.toggleMark(Mark.subscript);
    expect(marksAt(e, 'a', 1), {MarkType.subscript});
    e.toggleMark(Mark.subscript);
    expect(marksAt(e, 'a', 1), isEmpty);

    // Typing: the next text is raised, then lowered instead.
    e.setSelection(DocSelection.collapsed(const DocPosition('a', 6)));
    e.toggleMark(Mark.superscript);
    e.toggleMark(Mark.subscript);
    expect(e.typingMarks.map((m) => m.type), [MarkType.subscript]);
    e.insertText('5');
    expect(marksAt(e, 'a', 6), {MarkType.subscript});
  });

  test('applyMark replaces the other one too', () {
    final e = Editor(
      document: Document([ParagraphBlock(id: 'a', text: 'ab')]),
      selection: range('a', 0, 2),
    );
    e.applyMark(Mark.subscript);
    e.applyMark(Mark.superscript);
    expect(marksAt(e, 'a', 0), {MarkType.superscript});
  });

  test('HTML: sup and sub, Google Docs spans, the inner one wins', () {
    Set<MarkType> marks(String source, int index) => {
      for (final m
          in (parseHtml(source).blocks.single as ParagraphBlock).content
              .marksOfChar(index))
        m.type,
    };
    expect(marks('<p>x<sup>2</sup></p>', 1), {MarkType.superscript});
    expect(marks('<p>H<sub>2</sub>O</p>', 1), {MarkType.subscript});
    expect(marks('<p>x<span style="vertical-align:super">2</span></p>', 1), {
      MarkType.superscript,
    });
    expect(marks('<p>H<span style="vertical-align: sub">2</span></p>', 1), {
      MarkType.subscript,
    });
    expect(marks('<p><sub>a<sup>b</sup></sub></p>', 1), {MarkType.superscript});
    expect(
      marks(
        '<p><sup>a<span style="vertical-align:baseline">b</span></sup></p>',
        1,
      ),
      isEmpty,
    );
    // Round trip, nested with bold.
    const source =
        '<p><strong>E=mc<sup>2</sup></strong> and H<sub>2</sub>O</p>';
    expect(serializeHtml(parseHtml(source)).trim(), source);
  });

  test('Markdown keeps them only as HTML', () {
    final doc = parseHtml('<p>x<sup>2</sup> H<sub>2</sub>O</p>');
    expect(serializeMarkdown(doc).trim(), 'x2 H2O');
    final kept = serializeMarkdown(doc, keepHtml: true).trim();
    expect(kept, 'x<sup>2</sup> H<sub>2</sub>O');
    expect(
      serializeHtml(parseMarkdown(kept)).trim(),
      '<p>x<sup>2</sup> H<sub>2</sub>O</p>',
    );
  });
}
