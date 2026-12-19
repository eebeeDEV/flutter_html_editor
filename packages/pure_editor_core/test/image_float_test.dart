import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

void main() {
  Document doc(ImageAlign align, {bool caption = false}) => Document([
    ImageBlock(id: 'i', src: 'https://x.test/a.png', width: 200, align: align),
    if (caption)
      ParagraphBlock(
        id: 'c',
        text: 'A cat',
        format: const BlockFormat(BlockType.caption),
      ),
    ParagraphBlock(id: 'p', text: 'Text beside it.'),
  ]);

  test('isFloat and side', () {
    expect(ImageAlign.floatLeft.isFloat, isTrue);
    expect(ImageAlign.right.isFloat, isFalse);
    expect(ImageAlign.floatRight.side, ImageAlign.right);
    expect(ImageAlign.center.side, ImageAlign.center);
  });

  test('a floating image is written with float and margins', () {
    expect(
      serializeHtml(doc(ImageAlign.floatLeft)),
      '<img src="https://x.test/a.png" alt="" width="200" '
      'style="float: left; margin: 0 16px 8px 0">\n'
      '<p>Text beside it.</p>\n',
    );
  });

  test('with a caption, the figure floats', () {
    expect(
      serializeHtml(doc(ImageAlign.floatRight, caption: true)),
      '<figure style="float: right; margin: 0 0 8px 16px; width: 200px">'
      '<img src="https://x.test/a.png" alt="" width="200" '
      'style="display: block">'
      '<figcaption>A cat</figcaption></figure>\n'
      '<p>Text beside it.</p>\n',
    );
  });

  for (final align in [ImageAlign.floatLeft, ImageAlign.floatRight]) {
    for (final caption in [false, true]) {
      test('round trip: $align${caption ? ' with a caption' : ''}', () {
        final html = serializeHtml(doc(align, caption: caption));
        final back = parseHtml(html);
        expect(back.blocks.whereType<ImageBlock>().single.align, align);
        expect(serializeHtml(back), html);
      });
    }
  }

  test('a figure that floats floats its picture; later ones do not', () {
    final back = parseHtml(
      '<figure style="float: left"><img src="a.png"></figure>'
      '<img src="b.png">',
    );
    final images = back.blocks.whereType<ImageBlock>().toList();
    expect(images[0].align, ImageAlign.floatLeft);
    expect(images[1].align, ImageAlign.left);
  });

  test('the caption of a floating picture lines up with its side', () {
    final e = Editor(document: doc(ImageAlign.floatRight));
    e.editCaption('i');
    expect(e.captionOf('i')!.format.alignment, BlockAlignment.right);
  });
}
