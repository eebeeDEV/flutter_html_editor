import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

DocPosition at(String id, int offset) => DocPosition(id, offset);
DocSelection caret(String id, int offset) =>
    DocSelection.collapsed(at(id, offset));
DocSelection range(String a, int ao, String b, int bo) =>
    DocSelection(base: at(a, ao), extent: at(b, bo));

ParagraphBlock p(String id, String text) => ParagraphBlock(id: id, text: text);
ImageBlock img(String id) => ImageBlock(id: id, src: 'https://x.test/$id.png');

Editor editorWith(List<Block> blocks, DocSelection selection) =>
    Editor(document: Document(blocks), selection: selection);

/// The document as a compact string: text blocks as their text, images as
/// [id].
String shape(Editor e) => e.document.blocks
    .map(
      (b) => switch (b) {
        ParagraphBlock() => b.text,
        ImageBlock() => '[${b.id}]',
        DividerBlock() => '---',
        TableBlock() => '<${b.id}>',
      },
    )
    .join(' | ');

void main() {
  group('inserting', () {
    test('mid-text, an image splits the paragraph; caret after it', () {
      final e = editorWith([p('a', 'onetwo')], caret('a', 3));
      e.insertImage('https://x.test/pic.png', alt: 'Pic');
      expect(e.document.length, 3);
      final image = e.document.blocks[1] as ImageBlock;
      expect(image.alt, 'Pic');
      expect(shape(e), 'one | [${image.id}] | two');
      expect(e.selection, caret(e.document.blocks[2].id, 0));
    });

    test('in an empty paragraph, the image goes before it', () {
      final e = editorWith([p('a', '')], caret('a', 0));
      e.insertImage('https://x.test/pic.png');
      expect(e.document.blocks.first, isA<ImageBlock>());
      expect(e.document.blocks.last.id, 'a');
      expect(e.selection, caret('a', 0));
    });

    test('at the start of text, the image goes before it', () {
      final e = editorWith([p('a', 'text')], caret('a', 0));
      e.insertImage('https://x.test/pic.png');
      expect(shape(e), startsWith('['));
      expect(e.document.length, 2);
    });

    test('insertContent with text, image, text', () {
      final e = editorWith([p('a', '')], caret('a', 0));
      e.insertContent([p('x', 'before'), img('i'), p('y', 'after')]);
      expect(e.document.length, 3);
      expect(e.document.blocks[0], isA<ParagraphBlock>());
      expect(e.document.blocks[1], isA<ImageBlock>());
      expect((e.document.blocks[2] as ParagraphBlock).text, 'after');
      expect(e.document.blocks.map((b) => b.id).toSet().length, 3);
    });

    test('is one undo step', () {
      final e = editorWith([p('a', 'onetwo')], caret('a', 3));
      e.insertImage('https://x.test/pic.png');
      e.undo();
      expect(shape(e), 'onetwo');
      expect(e.selection, caret('a', 3));
    });
  });

  group('selecting and moving', () {
    final doc = [p('a', 'ab'), img('i'), p('b', 'cd')];

    test(
      'a selected image has no block type, and setting one does nothing',
      () {
        final e = editorWith(doc, range('i', 0, 'i', 1));
        expect(e.selectedBlocks, isEmpty);
        for (final type in BlockType.values) {
          expect(e.isBlockTypeActive(type), isFalse, reason: '$type');
        }
        e.setBlockType(BlockType.bulletList);
        expect(e.canUndo, isFalse);
      },
    );

    test('arrow keys step before, after and past the image', () {
      final e = editorWith(doc, caret('a', 2));
      e.moveRight();
      expect(e.selection, caret('i', 0));
      e.moveRight();
      expect(e.selection, caret('i', 1));
      e.moveRight();
      expect(e.selection, caret('b', 0));
      e.moveLeft();
      e.moveLeft();
      e.moveLeft();
      expect(e.selection, caret('a', 2));
    });

    test('shift+arrow over the image selects it', () {
      final e = editorWith(doc, caret('i', 0));
      e.moveRight(extend: true);
      expect(e.selectedImage?.id, 'i');
    });

    test('selectedImage is null for a caret or text selection', () {
      expect(editorWith(doc, caret('i', 0)).selectedImage, isNull);
      expect(editorWith(doc, range('a', 0, 'b', 1)).selectedImage, isNull);
    });

    test('formatting queries work with the caret at an image', () {
      final e = editorWith(doc, caret('i', 1));
      expect(e.typingMarks, isEmpty);
      expect(e.isMarkActive(MarkType.bold), isFalse);
      expect(e.linkAtSelection, isNull);
    });
  });

  group('deleting', () {
    test('Backspace after an image selects it, again deletes it', () {
      final e = editorWith([p('a', 'x'), img('i'), p('b', 'y')], caret('b', 0));
      e.deleteBackward();
      expect(e.selectedImage?.id, 'i');
      e.deleteBackward();
      expect(shape(e), 'x |  | y'); // the image became an empty line
      e.deleteBackward();
      expect(shape(e), 'x | y');
    });

    test('Backspace in an empty line after an image removes the line', () {
      final e = editorWith([img('i'), p('b', '')], caret('b', 0));
      e.deleteBackward();
      expect(shape(e), '[i]');
      expect(e.selection, caret('i', 1));
    });

    test('Delete before an image selects it; empty line before is removed', () {
      final e = editorWith([p('a', 'x'), img('i')], caret('a', 1));
      e.deleteForward();
      expect(e.selectedImage?.id, 'i');

      final e2 = editorWith([p('a', ''), img('i')], caret('a', 0));
      e2.deleteForward();
      expect(shape(e2), '[i]');
      expect(e2.selection, caret('i', 0));
    });

    test('with the caret just before/after an image', () {
      final before = editorWith([p('a', 'x'), img('i')], caret('i', 0));
      before.deleteBackward(); // moves into the text, deletes nothing
      expect(shape(before), 'x | [i]');
      expect(before.selection, caret('a', 1));

      final after = editorWith([img('i'), p('a', 'x')], caret('i', 1));
      after.deleteBackward();
      expect(after.selectedImage?.id, 'i');
    });

    test('typing over a selected image puts the text in its place', () {
      final e = editorWith([
        p('a', 'x'),
        img('i'),
        p('b', 'y'),
      ], range('i', 0, 'i', 1));
      e.insertText('z');
      expect(shape(e), 'x | z | y');
    });

    test('a selection across text and images deletes them all', () {
      final e = editorWith([
        p('a', 'abc'),
        img('i'),
        img('j'),
        p('b', 'def'),
      ], range('a', 1, 'b', 2));
      e.deleteSelection();
      expect(shape(e), 'af');
      expect(e.selection, caret('a', 1));
      e.undo();
      expect(shape(e), 'abc | [i] | [j] | def');
    });

    test('a selection ending just after an image deletes it', () {
      final e = editorWith([
        p('a', 'abc'),
        img('i'),
        p('b', 'def'),
      ], range('a', 1, 'i', 1));
      e.deleteSelection();
      expect(shape(e), 'a | def');
    });

    test('a selection starting just after an image keeps it', () {
      final e = editorWith([img('i'), p('b', 'def')], range('i', 1, 'b', 2));
      e.deleteSelection();
      expect(shape(e), '[i] | f');
    });

    test('deleting the only block leaves an empty paragraph', () {
      final e = editorWith([img('i')], range('i', 0, 'i', 1));
      e.deleteSelection();
      expect(e.document.length, 1);
      expect(e.document.blocks.single, isA<ParagraphBlock>());
    });
  });

  group('typing and Enter next to an image', () {
    test('typing after an image starts a new line after it', () {
      final e = editorWith([img('i')], caret('i', 1));
      e.insertText('hi');
      expect(shape(e), '[i] | hi');
    });

    test('typing before an image starts a new line before it', () {
      final e = editorWith([img('i')], caret('i', 0));
      e.insertText('hi');
      expect(shape(e), 'hi | [i]');
    });

    test('Enter before an image pushes it down; after it, adds a line', () {
      final e = editorWith([img('i')], caret('i', 0));
      e.insertNewline();
      expect(shape(e), ' | [i]');
      expect(e.selection, caret('i', 0));

      final e2 = editorWith([img('i')], caret('i', 1));
      e2.insertNewline();
      expect(shape(e2), '[i] | ');
      expect(e2.selection.extent.blockId, isNot('i'));
    });
  });

  group('updating', () {
    test('resize, align, describe; each one undo step', () {
      final e = editorWith([img('i')], range('i', 0, 'i', 1));
      e.updateImage('i', width: 320, align: ImageAlign.right);
      var image = e.document.image('i');
      expect(image.width, 320);
      expect(image.align, ImageAlign.right);

      e.updateImage('i', alt: 'A cat');
      expect(e.document.image('i').alt, 'A cat');

      e.updateImage('i', clearWidth: true);
      expect(e.document.image('i').width, isNull);

      e.undo();
      e.undo();
      image = e.document.image('i');
      expect(image.width, 320);
      expect(image.alt, '');
      expect(e.selectedImage?.id, 'i');
    });

    test('an unchanged update records nothing', () {
      final e = editorWith([img('i')], caret('i', 0));
      e.updateImage('i', align: ImageAlign.center);
      expect(e.canUndo, isFalse);
    });
  });

  group('HTML', () {
    List<Block> blocks(String html) => parseHtml(html).blocks;
    String roundTrip(String html) => serializeHtml(parseHtml(html)).trim();
    const png = 'data:image/png;base64,iVBORw0KGgo=';

    test('an image between paragraphs; text around it in a paragraph', () {
      final result = blocks(
        '<p>before <img src="https://x.test/a.png" alt="A  cat"> after</p>',
      );
      expect(result.length, 3);
      expect((result[0] as ParagraphBlock).text, 'before');
      final image = result[1] as ImageBlock;
      expect(image.src, 'https://x.test/a.png');
      expect(image.alt, 'A cat');
      expect((result[2] as ParagraphBlock).text, 'after');
    });

    test('width and alignment are read from attributes and style', () {
      ImageBlock only(String html) =>
          blocks(html).whereType<ImageBlock>().single;
      expect(only('<img src="a.png" width="320">').width, 320);
      expect(only('<img src="a.png" style="width: 200px">').width, 200);
      expect(only('<img src="a.png" width="50%">').width, isNull);
      expect(only('<img src="a.png">').align, ImageAlign.left);
      expect(
        only('<img src="a.png" style="margin: 0 auto">').align,
        ImageAlign.center,
      );
      expect(
        only('<img src="a.png" style="display:block;margin-left:auto">').align,
        ImageAlign.right,
      );
      // The old align attribute and float let the text flow around.
      expect(
        only('<img src="a.png" align="right">').align,
        ImageAlign.floatRight,
      );
      expect(
        only('<img src="a.png" style="float: left">').align,
        ImageAlign.floatLeft,
      );
      expect(
        only('<p style="text-align: center"><img src="a.png"></p>').align,
        ImageAlign.center,
      );
    });

    test('round trip', () {
      const html =
          '<p>Hi</p>\n'
          '<img src="https://x.test/a.png" alt="A &quot;cat&quot;" width="320" '
          'style="display: block; margin-left: auto; margin-right: auto">\n'
          '<img src="$png" alt="" style="display: block; margin-left: auto">';
      expect(roundTrip(html), html);
    });

    test('an image ends an open list', () {
      final html = serializeHtml(
        Document([
          ParagraphBlock(
            id: 'l',
            text: 'item',
            format: const BlockFormat(BlockType.bulletList),
          ),
          img('i'),
        ]),
      );
      expect(html, contains('</ul>\n<img'));
    });

    test('unsafe sources are dropped', () {
      for (final src in [
        'javascript:alert(1)',
        ' JaVa\tscript:alert(1)',
        'data:image/svg+xml;base64,PHN2Zz4=',
        'data:text/html;base64,PHNjcmlwdD4=',
        'vbscript:x',
        '#anchor',
        '',
      ]) {
        expect(
          blocks('<img src="$src">').whereType<ImageBlock>(),
          isEmpty,
          reason: src,
        );
      }
    });

    test('safe sources are kept', () {
      expect(sanitizeImageSrc('https://x.test/a.png'), isNotNull);
      expect(sanitizeImageSrc('images/a.png'), 'images/a.png');
      expect(sanitizeImageSrc('data:image/jpeg;base64,/9j/4A=='), isNotNull);
      expect(
        sanitizeImageSrc('data:image/png;base64,iVBO\nRw0K'),
        'data:image/png;base64,iVBORw0K',
      );
      expect(sanitizeImageSrc('mailto:a@b.c'), isNull);
    });

    test('attributes cannot break out of the tag', () {
      final html = serializeHtml(
        Document([
          const ImageBlock(
            id: 'i',
            src: 'https://x.test/a.png?q="><script>',
            alt: '"><script>alert(1)</script>',
          ),
        ]),
      );
      expect(html, isNot(contains('<script')));
      expect(html, contains('&quot;&gt;&lt;script&gt;'));
    });
  });
}
