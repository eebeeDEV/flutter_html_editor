import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'editor_view_test.dart' show sendDelta;

void main() {
  late PureEditorController controller;
  late FocusNode focus;
  var imageRequests = 0;

  /// "before" / image (shows its 240px fallback box) / "after".
  Future<void> pumpEditor(
    WidgetTester tester, {
    ImageAlign align = ImageAlign.left,
    bool toolbar = false,
    VoidCallback? onImageRequested,
  }) async {
    controller = PureEditorController(
      document: Document([
        ParagraphBlock(id: 'a', text: 'before'),
        ImageBlock(
          id: 'i',
          src: 'https://x.test/a.png',
          alt: 'A cat',
          align: align,
        ),
        ParagraphBlock(id: 'b', text: 'after'),
      ]),
    );
    focus = FocusNode();
    addTearDown(focus.dispose);
    imageRequests = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              if (toolbar)
                PureEditorToolbar(
                  controller: controller,
                  editorFocusNode: focus,
                ),
              Expanded(
                child: PureEditor(
                  controller: controller,
                  focusNode: focus,
                  autofocus: true,
                  // No network in tests: every image shows its fallback.
                  imageProvider: (_) => null,
                  onImageRequested: onImageRequested ?? () => imageRequests++,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
  }

  RenderImageBlock imageBox(WidgetTester tester) =>
      tester.renderObject<RenderImageBlock>(find.byType(ImageBlockView));

  Rect imageRect(WidgetTester tester) {
    final box = imageBox(tester);
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> click(WidgetTester tester, Offset at, {Duration? time}) async {
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.down(at, timeStamp: time ?? Duration.zero);
    await gesture.up(timeStamp: time ?? Duration.zero);
    await tester.pump();
  }

  const selected = DocSelection(
    base: DocPosition('i', 0),
    extent: DocPosition('i', 1),
  );

  testWidgets('shows the description when the picture is unavailable', (
    tester,
  ) async {
    await pumpEditor(tester);
    expect(find.text('A cat'), findsOneWidget);
    expect(imageRect(tester).width, 240);
  });

  testWidgets('clicking the image selects it and shows its controls', (
    tester,
  ) async {
    await pumpEditor(tester);
    expect(find.byKey(const ValueKey('image-resize-handle')), findsNothing);
    await click(tester, imageRect(tester).center);
    expect(controller.selection, selected);
    expect(find.byKey(const ValueKey('image-resize-handle')), findsOneWidget);
    expect(find.byTooltip('Center'), findsOneWidget);
  });

  testWidgets('clicking beside the image puts the caret before/after it', (
    tester,
  ) async {
    await pumpEditor(tester, align: ImageAlign.center);
    final rect = imageRect(tester);
    await click(tester, rect.centerLeft - const Offset(20, 0));
    expect(
      controller.selection,
      const DocSelection.collapsed(DocPosition('i', 0)),
    );
    await click(
      tester,
      rect.centerRight + const Offset(20, 0),
      time: const Duration(seconds: 1),
    );
    expect(
      controller.selection,
      const DocSelection.collapsed(DocPosition('i', 1)),
    );
  });

  testWidgets('double-click asks the app to edit the image', (tester) async {
    await pumpEditor(tester);
    final center = imageRect(tester).center;
    await click(tester, center);
    await click(tester, center, time: const Duration(milliseconds: 100));
    expect(imageRequests, 1);
    expect(controller.selection, selected);
  });

  testWidgets('typing after the image starts a new line below it', (
    tester,
  ) async {
    await pumpEditor(tester);
    controller.editor.setSelection(
      const DocSelection.collapsed(DocPosition('i', 1)),
    );
    await tester.pump();
    // The IME sees an empty line next to an image.
    var text = '';
    for (final ch in 'hi'.split('')) {
      await sendDelta(
        tester,
        oldText: text,
        start: text.length,
        end: text.length,
        text: ch,
        caret: text.length + 1,
      );
      text += ch;
    }
    final blocks = controller.document.blocks;
    expect(blocks.length, 4);
    expect(blocks[1].id, 'i');
    expect((blocks[2] as ParagraphBlock).text, 'hi');
  });

  testWidgets('arrow keys and Backspace around the image', (tester) async {
    await pumpEditor(tester);
    controller.editor.setSelection(
      const DocSelection.collapsed(DocPosition('b', 0)),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    expect(controller.selection, selected); // first Backspace selects
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    expect(controller.document.blocks.whereType<ImageBlock>(), isEmpty);
  });

  testWidgets('dragging the handle resizes; one undo step', (tester) async {
    await pumpEditor(tester);
    controller.editor.selectImage('i');
    await tester.pump();
    final handle = find.byKey(const ValueKey('image-resize-handle'));
    final drag = await tester.startGesture(
      tester.getCenter(handle),
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveBy(const Offset(-40, 0));
    await tester.pump();
    expect(imageRect(tester).width, 200); // live preview
    expect(controller.document.image('i').width, isNull); // not yet saved
    await drag.up();
    await tester.pump();
    expect(controller.document.image('i').width, 200);
    expect(controller.selection, selected); // still selected
    // The handle moved with the image's corner.
    expect(tester.getCenter(handle), imageRect(tester).bottomRight);
    controller.editor.undo();
    expect(controller.document.image('i').width, isNull);
  });

  testWidgets('a centered image grows on both sides', (tester) async {
    await pumpEditor(tester, align: ImageAlign.center);
    controller.editor.selectImage('i');
    await tester.pump();
    final handle = find.byKey(const ValueKey('image-resize-handle'));
    final drag = await tester.startGesture(
      tester.getCenter(handle),
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveBy(const Offset(30, 0));
    await drag.up();
    await tester.pump();
    expect(controller.document.image('i').width, 300);
  });

  testWidgets('image bar: align and delete', (tester) async {
    await pumpEditor(tester);
    controller.editor.selectImage('i');
    await tester.pump();
    await tester.tap(find.byTooltip('Align right'));
    await tester.pump();
    expect(controller.document.image('i').align, ImageAlign.right);
    expect(controller.selection, selected);

    await tester.tap(find.byTooltip('Edit image'));
    expect(imageRequests, 1);

    await tester.tap(find.byTooltip('Delete image'));
    await tester.pump();
    expect(controller.document.blocks.whereType<ImageBlock>(), isEmpty);
    expect(find.byKey(const ValueKey('image-resize-handle')), findsNothing);
  });

  testWidgets('image bar: Caption adds one under the image, styled', (
    tester,
  ) async {
    await pumpEditor(tester, align: ImageAlign.center, toolbar: true);
    controller.editor.selectImage('i');
    await tester.pump();
    await tester.tap(find.byTooltip('Caption'));
    await tester.pump();
    final caption = controller.editor.captionOf('i')!;
    expect(
      controller.selection,
      DocSelection.collapsed(DocPosition(caption.id, 0)),
    );
    expect(caption.format.alignment, BlockAlignment.center);
    expect(focus.hasFocus, isTrue);
    // The toolbar names it.
    expect(find.text('Caption'), findsOneWidget);

    controller.editor.insertText('A cat on a mat');
    await tester.pump();
    final view = tester.widget<ParagraphBlockView>(
      find.byWidgetPredicate(
        (w) =>
            w is ParagraphBlockView &&
            w.key.toString().endsWith(' ${caption.id}]'),
      ),
    );
    const styles = PureEditorStyles();
    expect(view.style.color, styles.captionTextColor);
    expect(view.style.fontSize, lessThan(16));

    // Pressed again with the caption there: back to its end, no new one.
    controller.editor.selectImage('i');
    await tester.pump();
    await tester.tap(find.byTooltip('Caption'));
    await tester.pump();
    expect(controller.document.blocks.length, 4);
    expect(
      controller.selection,
      DocSelection.collapsed(DocPosition(caption.id, 14)),
    );
  });

  testWidgets('image bar: stays over the picture when scrolling, tooltips', (
    tester,
  ) async {
    controller = PureEditorController(
      document: Document([
        for (var i = 0; i < 12; i++) ParagraphBlock(id: 'p$i', text: 'Line $i'),
        const ImageBlock(id: 'i', src: 'https://x.test/a.png', width: 200),
        for (var i = 12; i < 40; i++)
          ParagraphBlock(id: 'p$i', text: 'Line $i'),
      ]),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PureEditor(controller: controller, imageProvider: (_) => null),
        ),
      ),
    );
    controller.editor.selectImage('i');
    await tester.pump();
    await tester.pump();
    double gap() =>
        tester.getTopLeft(find.byType(ImageBlockView)).dy -
        tester.getBottomLeft(find.byTooltip('Center')).dy;
    final before = gap();
    expect(before, greaterThan(0));
    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
    scrollable.position.jumpTo(60);
    await tester.pump();
    expect(gap(), closeTo(before, 0.5));
    expect(
      tester.getTopLeft(find.byTooltip('Align left')).dx,
      closeTo(tester.getTopLeft(find.byType(ImageBlockView)).dx + 4, 4),
    );

    // A mouse resting on a button shows its tooltip.
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(
      location: tester.getCenter(find.byTooltip('Center')),
    );
    addTearDown(mouse.removePointer);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Center'), findsOneWidget);
  });

  testWidgets('toolbar: insert an image from an address', (tester) async {
    await pumpEditor(tester, toolbar: true);
    controller.editor.setSelection(
      const DocSelection.collapsed(DocPosition('a', 6)),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Insert image'));
    await tester.pumpAndSettle();

    // A forbidden address is refused.
    await tester.enterText(find.byType(TextField).first, 'javascript:alert(1)');
    await tester.tap(find.text('Insert'));
    await tester.pump();
    expect(find.text('This kind of address is not allowed'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'x.test/dog.png');
    await tester.enterText(find.byType(TextField).last, 'A dog');
    await tester.tap(find.text('Insert'));
    await tester.pumpAndSettle();

    final images = controller.document.blocks.whereType<ImageBlock>().toList();
    expect(images.length, 2);
    expect(images.first.src, 'https://x.test/dog.png');
    expect(images.first.alt, 'A dog');
    expect(controller.document.blocks[1], images.first); // after "before"
  });

  testWidgets('toolbar button edits the selected image', (tester) async {
    await pumpEditor(tester, toolbar: true);
    controller.editor.selectImage('i');
    await tester.pump();
    await tester.tap(find.byTooltip('Edit image').first);
    await tester.pumpAndSettle();
    expect(find.text('https://x.test/a.png'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'A big cat');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(controller.document.image('i').alt, 'A big cat');
    expect(controller.document.blocks.whereType<ImageBlock>().length, 1);
  });

  testWidgets(
    'resize cursor over the handle, also just beside the small square',
    (tester) async {
      await pumpEditor(tester);
      controller.editor.selectImage('i');
      await tester.pump();
      final handle = find.byKey(const ValueKey('image-resize-handle'));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(handle) + const Offset(10, 10));
      await tester.pump();
      final cursor = RendererBinding.instance.mouseTracker
          .debugDeviceActiveCursor(1);
      expect(cursor, SystemMouseCursors.resizeLeftRight);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.macOS,
      TargetPlatform.windows,
    }),
  );

  testWidgets('a picked file replaces the old picture and its description', (
    tester,
  ) async {
    late BuildContext pageContext;
    await pumpEditor(
      tester,
      onImageRequested: () => showImageDialog(
        pageContext,
        controller,
        pickImage: () async =>
            (src: 'data:image/png;base64,iVBORw0KGgo=', name: 'dog.png'),
      ),
    );
    pageContext = tester.element(find.byType(PureEditor));
    controller.editor.selectImage('i');
    await tester.pump();
    await tester.tap(find.byTooltip('Edit image'));
    await tester.pumpAndSettle();
    expect(find.text('A cat'), findsWidgets);
    await tester.tap(find.text('Choose file…'));
    await tester.pumpAndSettle();
    expect(find.text('dog.png'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final image = controller.document.image('i');
    expect(image.src, 'data:image/png;base64,iVBORw0KGgo=');
    expect(image.alt, 'dog');
  });

  testWidgets('arrow pointer over the image, I-beam over text', (tester) async {
    await pumpEditor(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    MouseCursor? cursor() =>
        RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1);

    await mouse.moveTo(imageRect(tester).center);
    await tester.pump();
    expect(cursor(), SystemMouseCursors.basic);

    // The first line, "before".
    await mouse.moveTo(
      tester.getTopLeft(find.byType(PureEditor)) + const Offset(12, 10),
    );
    await tester.pump();
    expect(cursor(), SystemMouseCursors.text);
  });

  testWidgets('the resize pointer stays while dragging, even off the handle', (
    tester,
  ) async {
    await pumpEditor(tester);
    controller.editor.selectImage('i');
    await tester.pump();
    MouseCursor? cursor() =>
        RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1);
    final handle = find.byKey(const ValueKey('image-resize-handle'));
    final drag = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await drag.addPointer(location: tester.getCenter(handle));
    await drag.down(tester.getCenter(handle));
    await tester.pump();
    // Far ahead of the handle, over the text below the image.
    await drag.moveBy(const Offset(-150, 60));
    await tester.pump();
    expect(cursor(), SystemMouseCursors.resizeLeftRight);
    await drag.up();
    await tester.pump();
    expect(controller.document.image('i').width, 90);
    // After the drag the pointer follows what is under the mouse again.
    await drag.moveBy(const Offset(0, 1));
    await tester.pump();
    expect(cursor(), isNot(SystemMouseCursors.resizeLeftRight));
    await drag.removePointer();
  });

  testWidgets(
    'the text input box is only the caret, so it never hides the pointer',
    (tester) async {
      await pumpEditor(tester);
      tester.testTextInput.log.clear();
      controller.editor.setSelection(
        const DocSelection.collapsed(DocPosition('b', 2)),
      );
      await tester.pump();
      await tester.pump();
      final call = tester.testTextInput.log.lastWhere(
        (c) => c.method == 'TextInput.setEditableSizeAndTransform',
      );
      final args = call.arguments as Map;
      expect(args['width'], 1);
      expect(args['height'], 1);
    },
  );
}
