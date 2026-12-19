import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _long =
    'Text that flows around the picture: it starts in the room beside it '
    'and, once below the picture, goes on across the whole width of the '
    'editor, line after line, until the paragraph is done and the next '
    'block starts under it, as in a newspaper or a printed book.';

void main() {
  late PureEditorController controller;

  /// Two short lines, a 200 px wide picture (shown as its fallback box: no network in
  /// tests), aligned [align], then a long paragraph, a short one and
  /// [after].
  Future<void> pumpEditor(
    WidgetTester tester, {
    ImageAlign align = ImageAlign.floatLeft,
    bool caption = false,
    List<Block> after = const [],
  }) async {
    controller = PureEditorController(
      document: Document([
        // Room above the picture for its bar.
        ParagraphBlock(id: 'a', text: 'Intro.'),
        ParagraphBlock(id: 'b', text: 'Intro.'),
        ImageBlock(
          id: 'i',
          src: 'https://x.test/a.png',
          alt: 'A cat',
          width: 200,
          align: align,
        ),
        if (caption)
          ParagraphBlock(
            id: 'c',
            text: 'The cat',
            format: const BlockFormat(BlockType.caption),
          ),
        ParagraphBlock(id: 'p', text: _long),
        ParagraphBlock(id: 'q', text: 'Short.'),
        ...after,
      ]),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 600,
            child: PureEditor(
              // A new one each time, without an earlier one's clicks.
              key: UniqueKey(),
              controller: controller,
              autofocus: true,
              padding: EdgeInsets.zero,
              imageProvider: (_) => null,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Finder blockView(String id) => find.byWidgetPredicate(
    (w) =>
        (w is ParagraphBlockView || w is ImageBlockView) &&
        w.key.toString().endsWith(' $id]'),
  );

  RenderParagraphBlock paragraph(WidgetTester tester, String id) =>
      tester.renderObject<RenderParagraphBlock>(blockView(id));

  Rect picture(WidgetTester tester) => tester.getRect(blockView('i'));

  /// The caret at [offset] of paragraph [id], in global coordinates.
  Rect caret(WidgetTester tester, String id, int offset) {
    final box = paragraph(tester, id);
    return box.caretRect(offset).shift(box.localToGlobal(Offset.zero));
  }

  testWidgets('beside a picture on the left, then full width below it', (
    tester,
  ) async {
    await pumpEditor(tester);
    final image = picture(tester);
    final first = caret(tester, 'p', 0);
    // Beside it, past its right edge (and the gap).
    expect(first.left, greaterThanOrEqualTo(image.right + 16));
    expect(first.top, lessThan(image.bottom));
    // The end of the text is below it and starts at the left edge again.
    final box = paragraph(tester, 'p');
    final lastLine = box.lineAt(_long.length);
    final lineStart = caret(tester, 'p', lastLine.start);
    expect(lineStart.top, greaterThanOrEqualTo(image.bottom));
    expect(lineStart.left, lessThan(image.left + 1));
    // Every character is drawn where the paragraph says.
    for (var offset = 0; offset < _long.length; offset += 17) {
      final at = caret(tester, 'p', offset);
      expect(
        box.offsetAt(box.globalToLocal(at.center)),
        offset,
        reason: 'offset $offset',
      );
    }
  });

  testWidgets('on the right: the lines end before it', (tester) async {
    await pumpEditor(tester, align: ImageAlign.floatRight);
    final image = picture(tester);
    expect(image.right, closeTo(600, 0.5));
    final box = paragraph(tester, 'p');
    final firstLine = box.lineAt(0);
    expect(caret(tester, 'p', firstLine.end).left, lessThan(image.left - 15));
    expect(caret(tester, 'p', 0).left, lessThan(1));
  });

  testWidgets('a caption goes under the picture, as wide as it', (
    tester,
  ) async {
    await pumpEditor(tester, caption: true);
    final image = picture(tester);
    final caption = tester.getRect(blockView('c'));
    expect(caption.top, greaterThan(image.bottom));
    expect(caption.width, closeTo(image.width, 0.5));
    // The text stays clear of the caption too.
    final box = paragraph(tester, 'p');
    final besideCaption = box.offsetAt(
      box.globalToLocal(Offset(image.right + 100, caption.center.dy)),
    );
    expect(
      caret(tester, 'p', besideCaption).left,
      greaterThanOrEqualTo(image.right + 16),
    );
  });

  testWidgets('a table after it goes below the picture', (tester) async {
    await pumpEditor(
      tester,
      after: [
        TableBlock(
          id: 't',
          rows: [
            [TableBlockCell.text('tc', 'tp', InlineText.plain('cell'))],
          ],
        ),
      ],
    );
    // Make the text short, so the table would come up beside the picture.
    controller.editor.setSelection(
      DocSelection(
        base: const DocPosition('p', 4),
        extent: DocPosition('p', _long.length),
      ),
    );
    controller.editor.deleteSelection();
    await tester.pump();
    final table = tester.getRect(find.byType(TableBlockView));
    expect(table.top, greaterThanOrEqualTo(picture(tester).bottom));
  });

  testWidgets('clicks: beside the picture into the text, on it selects it', (
    tester,
  ) async {
    await pumpEditor(tester);
    final image = picture(tester);
    await tester.tapAt(
      Offset(image.right + 60, image.top + 8),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(controller.selection.extent.blockId, 'p');
    expect(controller.selection.isCollapsed, isTrue);

    await tester.tapAt(image.center, kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 600));
    expect(controller.editor.selectedImage?.id, 'i');
  });

  for (final align in [ImageAlign.floatLeft, ImageAlign.floatRight]) {
    testWidgets('with a caption, clicks beside it go into the text ($align)', (
      tester,
    ) async {
      // Each in a new editor: one after the other they'd be a double and
      // triple click.
      for (final spot in [0, 1, 2]) {
        await pumpEditor(tester, align: align, caption: true);
        final image = picture(tester);
        final besideX = align == ImageAlign.floatLeft
            ? image.right + 60
            : image.left - 60;
        // At the top, the middle, and beside the caption.
        final y = [image.top + 8, image.center.dy, image.bottom + 4][spot];
        await tester.tapAt(Offset(besideX, y), kind: PointerDeviceKind.mouse);
        await tester.pump(const Duration(milliseconds: 600));
        expect(controller.selection.extent.blockId, 'p', reason: 'at y $y');
        // Where the click was, not elsewhere in the text.
        final at = caret(tester, 'p', controller.selection.extent.offset);
        expect((at.center.dy - y).abs(), lessThan(at.height), reason: '$y');
      }
    });
  }

  testWidgets('image bar: wrap buttons, and back to no wrapping', (
    tester,
  ) async {
    await pumpEditor(tester, align: ImageAlign.left);
    final image = picture(tester);
    // Not wrapped: the text starts below the picture.
    expect(caret(tester, 'p', 0).top, greaterThanOrEqualTo(image.bottom));

    controller.editor.selectImage('i');
    await tester.pump();
    await tester.tap(find.byTooltip('Wrap text, picture right'));
    // A picture that starts or stops wrapping gets a new view, whose bar
    // shows a frame later.
    await tester.pump();
    await tester.pump();
    expect(controller.document.image('i').align, ImageAlign.floatRight);
    expect(caret(tester, 'p', 0).top, lessThan(picture(tester).bottom));

    await tester.tap(find.byTooltip('Wrap text, picture left'));
    await tester.pump();
    expect(controller.document.image('i').align, ImageAlign.floatLeft);

    // Pressed again, the wrap button turns wrapping off: the picture
    // stays at the left, the text goes below it.
    expect(find.byTooltip('Wrap text, picture left'), findsNothing);
    await tester.tap(find.byTooltip('Stop wrapping text'));
    await tester.pump();
    await tester.pump();
    expect(controller.document.image('i').align, ImageAlign.left);
    expect(
      caret(tester, 'p', 0).top,
      greaterThanOrEqualTo(picture(tester).bottom),
    );
    expect(find.byTooltip('Stop wrapping text'), findsNothing);

    await tester.tap(find.byTooltip('Wrap text, picture left'));
    await tester.pump();
    await tester.pump();
    expect(controller.document.image('i').align, ImageAlign.floatLeft);
    await tester.tap(find.byTooltip('Center'));
    await tester.pump();
    // Out of the picture's group: full width again, below it.
    expect(caret(tester, 'p', 0).left, lessThan(1));
    expect(
      caret(tester, 'p', 0).top,
      greaterThanOrEqualTo(picture(tester).bottom),
    );
  });

  testWidgets('typing beside the picture keeps the text flowing', (
    tester,
  ) async {
    await pumpEditor(tester);
    controller.editor.setSelection(
      const DocSelection.collapsed(DocPosition('p', 0)),
    );
    controller.editor.insertText('More words at the start. ' * 6);
    await tester.pump();
    final image = picture(tester);
    expect(caret(tester, 'p', 0).left, greaterThanOrEqualTo(image.right + 16));
    final box = paragraph(tester, 'p');
    final end = caret(tester, 'p', controller.document.paragraph('p').length);
    expect(end.top, greaterThan(image.bottom));
    expect(box.size.height, greaterThan(image.height));
  });
}
