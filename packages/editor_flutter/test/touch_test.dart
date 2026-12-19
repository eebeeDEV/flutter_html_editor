import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The editor in a phone-sized window (tests use a font where every
/// character is as wide as the font size: 16 here).
Future<void> pumpEditor(
  WidgetTester tester,
  PureEditorController controller, {
  Size size = const Size(400, 600),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: DefaultTextStyle(
          style: const TextStyle(fontSize: 16, color: Color(0xFF000000)),
          child: PureEditor(controller: controller, autofocus: true),
        ),
      ),
    ),
  );
  await tester.pump();
}

/// Waits past the double-tap timeout, so the next tap is a new one, and
/// one more frame for the handles (shown in an overlay after layout).
Future<void> settleTaps(WidgetTester tester) async {
  await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 50));
  await tester.pump();
}

DocSelection caret(String id, int offset) =>
    DocSelection.collapsed(DocPosition(id, offset));

void main() {
  group('caret handle', () {
    testWidgets('a tap shows it; dragging it moves the caret', (tester) async {
      final controller = PureEditorController.fromPlainText('hello world');
      await pumpEditor(tester, controller);
      final line = tester.getRect(find.byType(ParagraphBlockView));
      final handle = find.byKey(const ValueKey('caret-handle'));
      expect(handle, findsNothing);

      await tester.tapAt(
        line.topLeft + const Offset(16 * 2, 8),
        kind: PointerDeviceKind.touch,
      );
      await settleTaps(tester);
      expect(controller.selection, caret('p0', 2));
      expect(handle, findsOneWidget);
      // Under the caret.
      final knob = tester.getRect(handle);
      expect(knob.center.dx, closeTo(line.left + 32, 2));
      expect(knob.top, greaterThanOrEqualTo(line.top + 16));

      final drag = await tester.startGesture(
        knob.center,
        kind: PointerDeviceKind.touch,
      );
      await drag.moveBy(const Offset(16 * 4, 0));
      await tester.pump();
      await drag.moveBy(const Offset(16 * 2, 0));
      await tester.pump();
      await drag.up();
      await tester.pumpAndSettle();
      expect(controller.selection, caret('p0', 8));
      expect(handle, findsOneWidget);
      expect(tester.getRect(handle).center.dx, closeTo(line.left + 128, 2));
    });

    testWidgets('typing or a mouse click hides it', (tester) async {
      final controller = PureEditorController.fromPlainText('hello world');
      await pumpEditor(tester, controller);
      final line = tester.getRect(find.byType(ParagraphBlockView));
      final handle = find.byKey(const ValueKey('caret-handle'));

      await tester.tapAt(
        line.topLeft + const Offset(16 * 1, 8),
        kind: PointerDeviceKind.touch,
      );
      await settleTaps(tester);
      expect(handle, findsOneWidget);
      controller.editor.insertText('!');
      await tester.pump();
      expect(handle, findsNothing);

      // Far from the first tap: the editor's tap clock runs in real time,
      // so a nearby tap would count as a double tap.
      await tester.tapAt(
        line.topLeft + const Offset(16 * 9, 8),
        kind: PointerDeviceKind.touch,
      );
      await settleTaps(tester);
      expect(handle, findsOneWidget);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.down(line.topLeft + const Offset(16 * 3, 8));
      await mouse.up();
      await tester.pump();
      expect(handle, findsNothing);
    });

    testWidgets('a tap on the handle shows the menu', (tester) async {
      final controller = PureEditorController.fromPlainText('hello world');
      await pumpEditor(tester, controller);
      final line = tester.getRect(find.byType(ParagraphBlockView));
      await tester.tapAt(
        line.topLeft + const Offset(16 * 5, 8),
        kind: PointerDeviceKind.touch,
      );
      await settleTaps(tester);
      await tester.tap(
        find.byKey(const ValueKey('caret-handle')),
        kind: PointerDeviceKind.touch,
      );
      await tester.pumpAndSettle();
      expect(find.text('Paste'), findsOneWidget);
      expect(controller.selection, caret('p0', 5));
    });
  });

  group('scrolling while dragging', () {
    /// 60 numbered lines: far taller than the window.
    PureEditorController longText() => PureEditorController.fromPlainText(
      [for (var i = 0; i < 60; i++) 'line $i'].join('\n'),
    );

    double scrollOffset(WidgetTester tester) =>
        tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels;

    testWidgets('a selection handle held at the bottom scrolls down', (
      tester,
    ) async {
      final controller = longText();
      await pumpEditor(tester, controller);
      final first = tester.getRect(find.byType(ParagraphBlockView).first);

      // Long press selects "line"; then drag its end handle to the bottom.
      final press = await tester.startGesture(
        first.topLeft + const Offset(16, 8),
        kind: PointerDeviceKind.touch,
      );
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await press.up();
      await tester.pumpAndSettle();
      final handle = tester.getCenter(
        find.byKey(const ValueKey('selection-handle-end')),
      );
      final drag = await tester.startGesture(
        handle,
        kind: PointerDeviceKind.touch,
      );
      await drag.moveTo(const Offset(60, 590));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(scrollOffset(tester), greaterThan(200));
      // The selection followed: it now ends on a line that was off screen.
      final end = controller.selection.extent.blockId;
      expect(int.parse(end.substring(1)), greaterThan(30));
      expect(controller.selection.base, const DocPosition('p0', 0));

      // Back in the middle, scrolling stops.
      await drag.moveTo(const Offset(60, 300));
      await tester.pump(const Duration(milliseconds: 16));
      final stopped = scrollOffset(tester);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(scrollOffset(tester), stopped);
      await drag.up();
      await tester.pumpAndSettle();
    });

    testWidgets('a mouse drag past the top scrolls up', (tester) async {
      final controller = longText();
      await pumpEditor(tester, controller);
      final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
      scrollable.position.jumpTo(600);
      await tester.pump();

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.down(const Offset(60, 300));
      await tester.pump();
      final base = controller.selection.base;
      await mouse.moveTo(const Offset(60, 2));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(scrollOffset(tester), lessThan(450));
      expect(controller.selection.base, base);
      expect(
        controller.editor.document.compare(controller.selection.extent, base),
        lessThan(0),
      );
      await mouse.up();
      // Released: no more scrolling (after the caret is brought fully on
      // screen).
      await tester.pump();
      await tester.pump();
      final stopped = scrollOffset(tester);
      await tester.pump(const Duration(milliseconds: 200));
      expect(scrollOffset(tester), stopped);
    });
  });

  group('column borders with a finger', () {
    // Tests run as Android: the finger's grab area is 24 wide.
    Future<PureEditorController> pumpTable(WidgetTester tester) async {
      final controller = PureEditorController(
        document: Document([
          ParagraphBlock(id: 'x', text: 'before'),
          TableBlock(
            id: 't',
            columnWidths: const [150, 150],
            rows: [
              [
                TableBlockCell(
                  id: 'c1',
                  blocks: [ParagraphBlock(id: 'a', text: 'aaaaaaa')],
                ),
                TableBlockCell(
                  id: 'c2',
                  blocks: [ParagraphBlock(id: 'b', text: 'bb')],
                ),
              ],
            ],
          ),
          for (var i = 0; i < 40; i++) ParagraphBlock(id: 'p$i', text: 'p$i'),
        ]),
      );
      await pumpEditor(tester, controller);
      return controller;
    }

    double scrollOffset(WidgetTester tester) =>
        tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels;

    testWidgets('dragging near a border sideways resizes the columns', (
      tester,
    ) async {
      final controller = await pumpTable(tester);
      final border = tester.getRect(
        find.byKey(const ValueKey('table-border-touch-0')),
      );
      expect(border.width, 24);
      // 9 pixels left of the line: outside the mouse's area.
      final start = border.center - const Offset(9, 0);
      final drag = await tester.startGesture(
        start,
        kind: PointerDeviceKind.touch,
      );
      await drag.moveBy(const Offset(20, 6));
      await tester.pump();
      await drag.moveBy(const Offset(20, 6));
      await tester.pump();
      await drag.up();
      await tester.pumpAndSettle();
      expect(controller.editor.document.table('t').columnWidths, [190, 110]);
      expect(scrollOffset(tester), 0);
    });

    testWidgets('a tap near a border still places the caret', (tester) async {
      final controller = await pumpTable(tester);
      final border = tester.getRect(
        find.byKey(const ValueKey('table-border-touch-0')),
      );
      final cell = tester.getRect(
        find.byWidgetPredicate(
          (w) => w is ParagraphBlockView && w.key.toString().endsWith(' a]'),
        ),
      );
      await tester.tapAt(
        Offset(border.center.dx - 9, cell.center.dy),
        kind: PointerDeviceKind.touch,
      );
      await settleTaps(tester);
      expect(controller.selection.extent.blockId, 'a');
      expect(controller.editor.document.table('t').columnWidths, [150, 150]);
    });

    testWidgets('an up or down drag near a border scrolls', (tester) async {
      final controller = await pumpTable(tester);
      final border = tester.getRect(
        find.byKey(const ValueKey('table-border-touch-0')),
      );
      await tester.dragFrom(
        border.center,
        const Offset(0, -200),
        kind: PointerDeviceKind.touch,
      );
      await tester.pumpAndSettle();
      expect(scrollOffset(tester), greaterThan(100));
      expect(controller.editor.document.table('t').columnWidths, [150, 150]);
    });
  });
}
