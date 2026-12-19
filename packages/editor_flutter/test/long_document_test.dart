import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// [count] paragraphs, p0.., each a few lines long.
Document longDocument(int count) => Document([
  for (var i = 0; i < count; i++)
    ParagraphBlock(
      id: 'p$i',
      text: 'Paragraph $i. ${'Some words to fill a line or two. ' * 3}',
    ),
]);

void main() {
  late PureEditorController controller;

  Future<void> pumpEditor(WidgetTester tester, {int count = 400}) async {
    controller = PureEditorController(document: longDocument(count));
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PureEditor(controller: controller, autofocus: true),
        ),
      ),
    );
    await tester.pump();
  }

  Finder paragraph(String id) => find.byWidgetPredicate(
    (w) => w is ParagraphBlockView && w.key.toString().endsWith(' $id]'),
  );

  /// Whether paragraph [id] is laid out and inside the editor's view.
  bool onScreen(WidgetTester tester, String id) {
    final found = paragraph(id);
    if (found.evaluate().isEmpty) return false;
    final view = tester.getRect(find.byType(PureEditor));
    final rect = tester.getRect(found);
    return rect.bottom > view.top && rect.top < view.bottom;
  }

  /// Frames until things settle (scrolling towards a far block takes a
  /// few).
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump();
    }
  }

  Future<void> key(
    WidgetTester tester,
    LogicalKeyboardKey key, {
    bool control = false,
    bool shift = false,
  }) async {
    if (control) await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyEvent(key);
    if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
    if (control) await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await settle(tester);
  }

  Future<void> clickIn(WidgetTester tester, String id) async {
    await tester.tapAt(
      tester.getTopLeft(paragraph(id)) + const Offset(20, 5),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(milliseconds: 600));
  }

  testWidgets('Ctrl+End and Ctrl+Home scroll to the far end', (tester) async {
    await pumpEditor(tester);
    await clickIn(tester, 'p0');
    await key(tester, LogicalKeyboardKey.end, control: true);
    expect(controller.selection.extent.blockId, 'p399');
    expect(onScreen(tester, 'p399'), isTrue);
    expect(onScreen(tester, 'p0'), isFalse);

    await key(tester, LogicalKeyboardKey.home, control: true);
    expect(controller.selection.extent, const DocPosition('p0', 0));
    expect(onScreen(tester, 'p0'), isTrue);
  });

  testWidgets('a caret set far off is scrolled to', (tester) async {
    await pumpEditor(tester);
    controller.editor.setSelection(
      const DocSelection.collapsed(DocPosition('p250', 3)),
    );
    await settle(tester);
    expect(onScreen(tester, 'p250'), isTrue);
  });

  testWidgets('Page Down moves the caret by about a screen, Page Up back', (
    tester,
  ) async {
    await pumpEditor(tester);
    await clickIn(tester, 'p0');
    final screen = tester.getSize(find.byType(PureEditor)).height;
    double caretY() {
      final id = controller.selection.extent.blockId;
      return tester.getTopLeft(paragraph(id)).dy;
    }

    final before = controller.document.indexOf('p0');
    await key(tester, LogicalKeyboardKey.pageDown);
    final down = controller.selection.extent;
    expect(controller.document.indexOf(down.blockId), greaterThan(before));
    expect(onScreen(tester, down.blockId), isTrue);
    // The caret stays near where it was on the screen.
    expect(caretY(), lessThan(screen * 0.5));

    await key(tester, LogicalKeyboardKey.pageUp);
    expect(controller.selection.extent.blockId, 'p0');
  });

  testWidgets('Shift+Page Down selects; at the end, to the very end', (
    tester,
  ) async {
    await pumpEditor(tester, count: 40);
    await clickIn(tester, 'p0');
    final start = controller.selection.extent;
    await key(tester, LogicalKeyboardKey.pageDown, shift: true);
    expect(controller.selection.base, start);
    expect(controller.selection.isCollapsed, isFalse);
    for (var i = 0; i < 12; i++) {
      await key(tester, LogicalKeyboardKey.pageDown);
    }
    expect(controller.selection.extent, controller.document.end);
  });

  testWidgets('an arrow after scrolling away goes back to the caret', (
    tester,
  ) async {
    await pumpEditor(tester);
    await clickIn(tester, 'p0');
    // Scroll far down with the mouse wheel: the caret stays at p0.
    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
    scrollable.position.jumpTo(20000);
    await settle(tester);
    expect(onScreen(tester, 'p0'), isFalse);

    await key(tester, LogicalKeyboardKey.arrowDown);
    expect(onScreen(tester, 'p0'), isTrue);
    // It moved one line down from where it was, not to the next block.
    expect(controller.selection.extent.blockId, 'p0');
    expect(controller.selection.extent.offset, greaterThan(0));
  });
}
