import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

Editor editorWithImage({ImageAlign align = ImageAlign.center}) => Editor(
  document: Document([
    ParagraphBlock(id: 'a', text: 'before'),
    ImageBlock(id: 'img', src: 'https://example.com/cat.png', align: align),
    ParagraphBlock(id: 'b', text: 'after'),
  ]),
);

void main() {
  group('editCaption', () {
    test('adds an empty caption, aligned like the image, caret in it', () {
      final e = editorWithImage(align: ImageAlign.right);
      e.editCaption('img');
      final caption = e.captionOf('img')!;
      expect(caption.type, BlockType.caption);
      expect(caption.format.alignment, BlockAlignment.right);
      expect(e.document.indexOf(caption.id), 2);
      expect(e.selection, DocSelection.collapsed(DocPosition(caption.id, 0)));
      e.undo();
      expect(e.captionOf('img'), isNull);
      expect(e.document.blocks.length, 3);
    });

    test('with a caption already, goes to its end', () {
      final e = editorWithImage();
      e.editCaption('img');
      e.insertText('A cat');
      e.setSelection(const DocSelection.collapsed(DocPosition('a', 0)));
      e.editCaption('img');
      final caption = e.captionOf('img')!;
      expect(e.document.blocks.length, 4);
      expect(e.selection, DocSelection.collapsed(DocPosition(caption.id, 5)));
    });

    test('works for an image in a table cell', () {
      final e = Editor(
        document: Document([
          TableBlock(
            id: 't',
            rows: [
              [
                TableBlockCell(
                  id: 'c',
                  blocks: [
                    const ImageBlock(id: 'img', src: 'https://e.com/a.png'),
                  ],
                ),
              ],
            ],
          ),
        ]),
      );
      e.editCaption('img');
      final caption = e.captionOf('img')!;
      expect(e.document.cellOf(caption.id)!.id, 'c');
      expect(e.document.siblingsOf('img').last, caption);
    });

    test('a paragraph after an image is not its caption', () {
      expect(editorWithImage().captionOf('img'), isNull);
    });
  });

  group('typing in a caption', () {
    test('Enter at the end goes on with a plain paragraph', () {
      final e = editorWithImage(align: ImageAlign.right);
      e.editCaption('img');
      e.insertText('A cat');
      e.insertNewline();
      final caret = e.document.paragraph(e.selection.extent.blockId);
      expect(caret.format, BlockFormat.paragraph);
      expect(e.captionOf('img')!.text, 'A cat');
    });

    test('Enter in an empty caption makes it a plain paragraph', () {
      final e = editorWithImage();
      e.editCaption('img');
      e.insertNewline();
      expect(e.captionOf('img'), isNull);
      final line = e.document.paragraph(e.selection.extent.blockId);
      expect(line.format, BlockFormat.paragraph);
    });

    test('Backspace in an empty caption removes it', () {
      final e = editorWithImage();
      e.editCaption('img');
      e.deleteBackward();
      expect(e.document.blocks.map((b) => b.id), ['a', 'img', 'b']);
      expect(e.selection, const DocSelection.collapsed(DocPosition('img', 1)));
    });

    test('Backspace at the start of a caption selects the image', () {
      final e = editorWithImage();
      e.editCaption('img');
      e.insertText('A cat');
      e.setSelection(
        DocSelection.collapsed(DocPosition(e.captionOf('img')!.id, 0)),
      );
      e.deleteBackward();
      expect(e.selectedImage?.id, 'img');
      expect(e.captionOf('img')!.text, 'A cat');
    });
  });

  test('aligning the image aligns its caption, in one undo step', () {
    final e = editorWithImage();
    e.editCaption('img');
    e.insertText('A cat');
    e.updateImage('img', align: ImageAlign.left);
    expect(e.captionOf('img')!.format.alignment, BlockAlignment.start);
    e.undo();
    expect(e.document.image('img').align, ImageAlign.center);
    expect(e.captionOf('img')!.format.alignment, BlockAlignment.center);
  });

  group('HTML', () {
    test('an image with a caption is a figure', () {
      final e = editorWithImage(align: ImageAlign.right);
      e.editCaption('img');
      e.insertText('A ');
      e.toggleMark(Mark.bold);
      e.insertText('cat');
      expect(
        serializeHtml(e.document),
        '<p>before</p>\n'
        '<figure><img src="https://example.com/cat.png" alt="" '
        'style="display: block; margin-left: auto">'
        '<figcaption style="text-align: right">A <strong>cat</strong>'
        '</figcaption></figure>\n'
        '<p>after</p>\n',
      );
    });

    test('a figure reads back as an image and its caption', () {
      final doc = parseHtml(
        '<figure><img src="https://example.com/cat.png" alt="Cat">'
        '<figcaption>A <em>cat</em></figcaption></figure><p>after</p>',
      );
      expect(doc.blocks.length, 3);
      expect(doc.blocks[0], isA<ImageBlock>());
      final caption = doc.blocks[1] as ParagraphBlock;
      expect(caption.type, BlockType.caption);
      expect(caption.text, 'A cat');
      expect((doc.blocks[2] as ParagraphBlock).type, BlockType.paragraph);
      expect(serializeHtml(parseHtml(serializeHtml(doc))), serializeHtml(doc));
    });

    test('a caption on its own stays a caption', () {
      final doc = Document([
        ParagraphBlock(
          id: 'c',
          text: 'Lone',
          format: const BlockFormat(BlockType.caption),
        ),
      ]);
      final html = serializeHtml(doc);
      expect(html, '<figure><figcaption>Lone</figcaption></figure>\n');
      expect(
        (parseHtml(html).blocks.single as ParagraphBlock).type,
        BlockType.caption,
      );
    });

    test('a figure without a caption is just its image', () {
      final doc = parseHtml(
        '<figure><img src="https://example.com/cat.png"></figure>',
      );
      expect(doc.blocks.single, isA<ImageBlock>());
    });
  });
}
