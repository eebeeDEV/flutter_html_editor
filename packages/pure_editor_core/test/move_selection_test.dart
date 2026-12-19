import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

DocPosition at(String id, int offset) => DocPosition(id, offset);

Editor editor(List<Block> blocks, DocPosition base, DocPosition extent) =>
    Editor(document: Document(blocks))
      ..setSelection(DocSelection(base: base, extent: extent));

List<String> texts(Editor e) => [
  for (final b in e.document.blocks)
    b is ParagraphBlock ? b.text : (b is ImageBlock ? '[${b.alt}]' : '[t]'),
];

void main() {
  test('text later in the same paragraph', () {
    final e = editor(
      [ParagraphBlock(id: 'p', text: 'Hello brave new world')],
      at('p', 6),
      at('p', 12),
    );
    e.moveSelectionTo(at('p', 21));
    expect(texts(e), ['Hello new worldbrave ']);
    expect(e.selectedText, 'brave ');
    e.undo();
    expect(texts(e), ['Hello brave new world']);
  });

  test('text earlier, into another paragraph, with its marks', () {
    final e = Editor(
      document: Document([
        ParagraphBlock(id: 'a', text: 'First.'),
        ParagraphBlock(
          id: 'b',
          content: InlineText([
            TextRun('Second '),
            TextRun('bold', {Mark.bold}),
          ]),
        ),
      ]),
    )..setSelection(DocSelection(base: at('b', 7), extent: at('b', 11)));
    e.moveSelectionTo(at('a', 0));
    expect(texts(e), ['boldFirst.', 'Second ']);
    expect(e.document.paragraph('a').content.runs.first.marks, {Mark.bold});
    expect(e.selection, DocSelection(base: at('a', 0), extent: at('a', 4)));
  });

  test('across paragraphs, to later in the last one', () {
    final e = editor(
      [
        ParagraphBlock(id: 'a', text: 'one two'),
        ParagraphBlock(id: 'b', text: 'three four'),
      ],
      at('a', 4),
      at('b', 5),
    );
    // "two" + break + "three" goes after "four".
    e.moveSelectionTo(at('b', 10));
    expect(texts(e), ['one  fourtwo', 'three']);
    expect(e.selectedText, 'two\nthree');
  });

  test('copy keeps the original', () {
    final e = editor(
      [ParagraphBlock(id: 'p', text: 'abc def')],
      at('p', 0),
      at('p', 3),
    );
    e.moveSelectionTo(at('p', 7), copy: true);
    expect(texts(e), ['abc defabc']);
    expect(e.selection, DocSelection(base: at('p', 7), extent: at('p', 10)));
  });

  test('copy into the selection itself is allowed', () {
    final e = editor(
      [ParagraphBlock(id: 'p', text: 'abcd')],
      at('p', 0),
      at('p', 4),
    );
    e.moveSelectionTo(at('p', 2), copy: true);
    expect(texts(e), ['ababcdcd']);
  });

  test('moving into the selection or to its edge does nothing', () {
    final e = editor(
      [ParagraphBlock(id: 'p', text: 'abcdef')],
      at('p', 1),
      at('p', 4),
    );
    for (final target in [at('p', 2), at('p', 1), at('p', 4)]) {
      e.moveSelectionTo(target);
      expect(texts(e), ['abcdef']);
      expect(e.canUndo, isFalse);
    }
  });

  group('images', () {
    List<Block> doc() => [
      ParagraphBlock(id: 'a', text: 'Before'),
      const ImageBlock(id: 'i', src: 'https://x.test/a.png', alt: 'cat'),
      ParagraphBlock(id: 'b', text: 'Middle text'),
      ParagraphBlock(id: 'c', text: 'End'),
    ];

    test('to the end of a later paragraph, no empty line left', () {
      final e = editor(doc(), at('i', 0), at('i', 1));
      e.moveSelectionTo(at('c', 3));
      expect(texts(e), ['Before', 'Middle text', 'End', '[cat]', '']);
      expect(e.selectedImage, isNotNull);
      e.undo();
      expect(texts(e), ['Before', '[cat]', 'Middle text', 'End']);
    });

    test('into the middle of text splits it', () {
      final e = editor(doc(), at('i', 0), at('i', 1));
      e.moveSelectionTo(at('b', 6));
      expect(texts(e), ['Before', 'Middle', '[cat]', ' text', 'End']);
      expect(e.selectedImage?.alt, 'cat');
    });

    test('to the start of an earlier paragraph', () {
      final e = editor(doc(), at('i', 0), at('i', 1));
      e.moveSelectionTo(at('a', 0));
      expect(texts(e), ['[cat]', 'Before', 'Middle text', 'End']);
    });

    test('right beside itself does nothing', () {
      final e = editor(doc(), at('i', 0), at('i', 1));
      for (final target in [at('a', 6), at('b', 0), at('i', 0), at('i', 1)]) {
        e.moveSelectionTo(target);
        expect(e.canUndo, isFalse, reason: '$target');
      }
    });

    test('out of a table cell leaves the cell an empty line', () {
      final e = editor(
        [
          ParagraphBlock(id: 'a', text: 'Text'),
          TableBlock(
            id: 't',
            rows: [
              [
                TableBlockCell(
                  id: 'cell',
                  blocks: [
                    const ImageBlock(id: 'i', src: 'https://x.test/a.png'),
                  ],
                ),
              ],
            ],
          ),
        ],
        at('i', 0),
        at('i', 1),
      );
      e.moveSelectionTo(at('a', 0));
      expect(e.document.blocks.first, isA<ImageBlock>());
      final cell = e.document.blocks.last as TableBlock;
      final blocks = cell.cellAt(0, 0).blocks;
      expect(blocks.single, isA<ParagraphBlock>());
      expect((blocks.single as ParagraphBlock).text, '');
    });
  });

  test('text with an image in it, to the end', () {
    final e = editor(
      [
        ParagraphBlock(id: 'a', text: 'one'),
        const ImageBlock(id: 'i', src: 'https://x.test/a.png', alt: 'cat'),
        ParagraphBlock(id: 'b', text: 'two'),
        ParagraphBlock(id: 'c', text: 'three'),
      ],
      at('a', 1),
      at('b', 2),
    );
    e.moveSelectionTo(at('c', 5));
    expect(texts(e), ['oo', 'threene', '[cat]', 'tw']);
    expect(e.selectedText, contains('ne'));
  });

  test('insertContentAt drops pictures there, keeping the selection text', () {
    final e = editor(
      [
        ParagraphBlock(id: 'a', text: 'Hello world'),
        ParagraphBlock(id: 'b', text: 'Second'),
      ],
      at('b', 0),
      at('b', 6),
    );
    e.insertContentAt(at('a', 5), [
      const ImageBlock(id: 'x', src: 'data:image/png;base64,AA==', alt: 'p'),
    ]);
    expect(texts(e), ['Hello', '[p]', ' world', 'Second']);
    final image = e.document.blocks[1] as ImageBlock;
    expect(e.selection.base, at(image.id, 0));
    expect(e.selection.extent, at(image.id, 1));
    e.undo();
    expect(texts(e), ['Hello world', 'Second']);
  });
}
