import 'dart:async';
import 'dart:ui' as ui;

import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A picture that loads when the test says so, as pictures from the
/// network (or decoded in a browser) do after the first layout.
class _LaterImage extends ImageProvider<_LaterImage> {
  final _image = Completer<ImageInfo>();

  void load(ui.Image image) => _image.complete(ImageInfo(image: image));

  @override
  Future<_LaterImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _LaterImage key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(_image.future);
}

TableBlockCell _cell(String id, Block block) =>
    TableBlockCell(id: 'cell-$id', blocks: [block]);

void main() {
  testWidgets('a row grows when a picture in it loads', (tester) async {
    final controller = PureEditorController(
      document: Document([
        TableBlock(
          id: 't',
          rows: [
            [
              _cell('a', const ImageBlock(id: 'i', src: 'later.png')),
              // Taller than the picture's placeholder: the picture's cell
              // is stretched to this row's height before the picture
              // loads.
              _cell(
                'b',
                ParagraphBlock(
                  id: 'b',
                  text: List.filled(12, 'line').join('\n'),
                ),
              ),
            ],
            [
              _cell('c', ParagraphBlock(id: 'c', text: 'below')),
              _cell('d', ParagraphBlock(id: 'd', text: 'd')),
            ],
          ],
        ),
      ]),
    );
    addTearDown(controller.dispose);
    final later = _LaterImage();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PureEditor(controller: controller, imageProvider: (_) => later),
        ),
      ),
    );
    await tester.pump();
    final before = tester.getRect(find.byType(ImageBlockView)).height;
    expect(before, lessThan(200));

    final image = await tester.runAsync(
      () => createTestImage(width: 80, height: 300),
    );
    later.load(image!);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    await tester.pump();

    final picture = tester.getRect(find.byType(ImageBlockView));
    expect(picture.height, closeTo(300, 1));
    Rect paragraph(String id) => tester.getRect(
      find.byWidgetPredicate(
        (w) => w is ParagraphBlockView && w.key.toString().endsWith(' $id]'),
      ),
    );
    // The text in the next row starts below the picture, not behind it.
    expect(paragraph('c').top, greaterThanOrEqualTo(picture.bottom));
    expect(paragraph('d').top, greaterThanOrEqualTo(picture.bottom));
  });
}
