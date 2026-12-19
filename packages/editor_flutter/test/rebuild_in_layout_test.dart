import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:editor_flutter/src/blocks/float_group.dart';
import 'package:flutter_test/flutter_test.dart';

/// Apps often build the editor inside a LayoutBuilder (the demo does), so
/// the list's items are built during layout. Pictures, whose image bar is
/// an overlay, must not have their views moved then.
void main() {
  late PureEditorController controller;

  Future<void> pumpEditor(WidgetTester tester) async {
    controller = PureEditorController(
      document: Document([
        ParagraphBlock(id: 'a', text: 'First'),
        ParagraphBlock(id: 'b', text: 'Second'),
        const ImageBlock(id: 'i', src: 'https://x.test/a.png', width: 120),
        ParagraphBlock(id: 'c', text: 'Beside the picture'),
        ParagraphBlock(id: 'd', text: 'More beside it'),
        TableBlock(
          id: 't',
          rows: [
            [
              TableBlockCell(
                id: 'cell-1',
                blocks: [ParagraphBlock(id: 'x', text: 'Cell')],
              ),
              TableBlockCell(
                id: 'cell-2',
                blocks: [
                  const ImageBlock(
                    id: 'ci',
                    src: 'https://x.test/b.png',
                    width: 60,
                  ),
                ],
              ),
            ],
          ],
        ),
        ParagraphBlock(id: 'e', text: 'Last'),
      ]),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LayoutBuilder(
            builder: (context, constraints) =>
                PureEditor(controller: controller, imageProvider: (_) => null),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Finder imageView(String id) => find.byWidgetPredicate(
    (w) => w is ImageBlockView && w.key.toString().endsWith(' $id]'),
  );

  Future<void> selectPicture(WidgetTester tester) async {
    await tester.tapAt(
      tester.getCenter(imageView('i')),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('wrapping and unwrapping a selected picture', (tester) async {
    await pumpEditor(tester);
    await selectPicture(tester);
    await tester.tap(find.byTooltip('Wrap text, picture left'));
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(FloatGroup), findsOneWidget);
    expect(find.byTooltip('Stop wrapping text'), findsOneWidget);
    await tester.tap(find.byTooltip('Stop wrapping text'));
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(FloatGroup), findsNothing);
    controller.editor.undo();
    await tester.pump();
    controller.editor.undo();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('blocks removed and put back above pictures', (tester) async {
    await pumpEditor(tester);
    controller.editor.setSelection(
      const DocSelection(
        base: DocPosition('a', 0),
        extent: DocPosition('b', 6),
      ),
    );
    controller.editor.deleteSelection();
    await tester.pump();
    controller.editor.undo();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(controller.document.blocks.length, 7);
  });

  testWidgets('dragging a selected picture elsewhere', (tester) async {
    await pumpEditor(tester);
    await selectPicture(tester);
    final box = tester.renderObject<RenderParagraphBlock>(
      find.byWidgetPredicate(
        (w) => w is ParagraphBlockView && w.key.toString().endsWith(' a]'),
      ),
    );
    final target = box.localToGlobal(box.caretRect(0).center);
    final gesture = await tester.startGesture(
      tester.getCenter(imageView('i')),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await gesture.moveTo(target + const Offset(0, 6));
    await tester.pump();
    await gesture.moveTo(target);
    await tester.pump();
    await gesture.up();
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(controller.document.blocks.first, isA<ImageBlock>());
  });
}
