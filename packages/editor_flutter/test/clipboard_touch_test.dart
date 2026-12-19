import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget app(PureEditorController controller) => MaterialApp(
  home: Scaffold(
    body: DefaultTextStyle(
      style: const TextStyle(fontSize: 16, color: Color(0xFF000000)),
      child: PureEditor(controller: controller, autofocus: true),
    ),
  ),
);

/// A fake system clipboard.
String? clipboard;

void fakeClipboard(WidgetTester tester) {
  clipboard = null;
  // No native HTML clipboard (as on Windows or Linux): RichClipboard falls
  // back to Flutter's plain-text clipboard below. (A channel nobody
  // answers would wait forever in a widget test.)
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('editor_flutter/clipboard'),
    (call) async => throw MissingPluginException(),
  );
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      switch (call.method) {
        case 'Clipboard.setData':
          clipboard = (call.arguments as Map)['text'] as String?;
          return null;
        case 'Clipboard.getData':
          return clipboard == null ? null : {'text': clipboard};
        case 'Clipboard.hasStrings':
          return {'value': clipboard != null};
      }
      return null;
    },
  );
}

DocSelection sel(String a, int ao, [String? b, int? bo]) => DocSelection(
  base: DocPosition(a, ao),
  extent: DocPosition(b ?? a, bo ?? ao),
);

Future<void> pressShortcut(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool meta = false,
  bool alt = false,
  bool shift = false,
}) async {
  if (meta) await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
  if (alt) await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(key);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  if (alt) await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
  if (meta) await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
  // Clipboard work is asynchronous (the plugin, then the fallback).
  await tester.pumpAndSettle();
}

void main() {
  group('clipboard', () {
    testWidgets('Cmd+C and Cmd+V keep formatting and pictures', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      fakeClipboard(tester);
      final controller = PureEditorController.fromHtml(
        '<h1>Title</h1><p>some <b>bold</b></p><p>end</p>',
      );
      await tester.pumpWidget(app(controller));
      await tester.pump();
      final ids = controller.document.blocks.map((b) => b.id).toList();

      controller.editor.setSelection(sel(ids[0], 0, ids[1], 9));
      await pressShortcut(tester, LogicalKeyboardKey.keyC, meta: true);
      expect(clipboard, 'Title\nsome bold');

      controller.editor.setSelection(sel(ids[2], 3));
      await pressShortcut(tester, LogicalKeyboardKey.keyV, meta: true);
      await tester.pumpAndSettle();
      expect(
        controller.toHtml(),
        // The first pasted paragraph joins the one the caret is in.
        endsWith('<p>endTitle</p>\n<p>some <strong>bold</strong></p>\n'),
      );
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('pasting other text inserts it as lines', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      fakeClipboard(tester);
      final controller = PureEditorController.fromPlainText('ab');
      await tester.pumpWidget(app(controller));
      await tester.pump();
      clipboard = 'x\r\ny';
      controller.editor.setSelection(sel('p0', 1));
      await pressShortcut(tester, LogicalKeyboardKey.keyV, meta: true);
      await tester.pumpAndSettle();
      expect(controller.document.toPlainText(), 'ax\nyb');
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('Cmd+X cuts', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      fakeClipboard(tester);
      final controller = PureEditorController.fromPlainText('hello world');
      await tester.pumpWidget(app(controller));
      await tester.pump();
      controller.editor.setSelection(sel('p0', 5, 'p0', 11));
      await pressShortcut(tester, LogicalKeyboardKey.keyX, meta: true);
      expect(clipboard, ' world');
      expect(controller.document.toPlainText(), 'hello');
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('right-click shows the menu; Copy copies', (tester) async {
      fakeClipboard(tester);
      final controller = PureEditorController.fromPlainText('hello world');
      await tester.pumpWidget(app(controller));
      await tester.pump();
      controller.editor.setSelection(sel('p0', 0, 'p0', 5));
      await tester.pump();
      final center = tester.getTopLeft(find.byType(ParagraphBlockView));
      await tester.tapAt(
        center + const Offset(10, 8),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      // The click was inside the selection, which stays.
      expect(controller.selection, sel('p0', 0, 'p0', 5));
      expect(find.text('Copy'), findsOneWidget);
      expect(find.text('Cut'), findsOneWidget);
      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();
      expect(clipboard, 'hello');
      expect(find.text('Copy'), findsNothing);
    });
  });

  group('word, line and document keys', () {
    testWidgets('macOS: Alt by word, Cmd by line and document', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      final controller = PureEditorController.fromPlainText('one two\nthree');
      await tester.pumpWidget(app(controller));
      await tester.pump();
      controller.editor.setSelection(sel('p0', 0));

      await pressShortcut(tester, LogicalKeyboardKey.arrowRight, alt: true);
      expect(controller.selection, sel('p0', 3));
      await pressShortcut(tester, LogicalKeyboardKey.arrowRight, meta: true);
      expect(controller.selection, sel('p0', 7));
      await pressShortcut(tester, LogicalKeyboardKey.arrowLeft, meta: true);
      expect(controller.selection, sel('p0', 0));
      await pressShortcut(
        tester,
        LogicalKeyboardKey.arrowDown,
        meta: true,
        shift: true,
      );
      expect(controller.selection, sel('p0', 0, 'p1', 5));
      await pressShortcut(tester, LogicalKeyboardKey.arrowUp, meta: true);
      expect(controller.selection, sel('p0', 0));

      controller.editor.setSelection(sel('p0', 7));
      await pressShortcut(tester, LogicalKeyboardKey.backspace, alt: true);
      expect(controller.document.toPlainText(), 'one \nthree');
      await pressShortcut(tester, LogicalKeyboardKey.backspace, meta: true);
      expect(controller.document.toPlainText(), '\nthree');
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('Windows: Ctrl by word, Home/End, Ctrl+End', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final controller = PureEditorController.fromPlainText('one two\nthree');
      await tester.pumpWidget(app(controller));
      await tester.pump();
      controller.editor.setSelection(sel('p0', 7));

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(controller.selection, sel('p0', 4));
      await pressShortcut(tester, LogicalKeyboardKey.home);
      expect(controller.selection, sel('p0', 0));
      await pressShortcut(tester, LogicalKeyboardKey.end, shift: true);
      expect(controller.selection, sel('p0', 0, 'p0', 7));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(controller.selection, sel('p1', 5));
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('End stops at the end of a wrapped line', (tester) async {
      final controller = PureEditorController.fromPlainText(
        List.filled(40, 'word').join(' '),
      );
      await tester.pumpWidget(app(controller));
      await tester.pump();
      controller.editor.setSelection(sel('p0', 0));
      await pressShortcut(tester, LogicalKeyboardKey.end);
      final end = controller.selection.extent.offset;
      expect(end, greaterThan(0));
      expect(end, lessThan(40 * 5 - 1));
      // Just before the space it wraps at.
      expect(controller.document.paragraph('p0').text[end], ' ');
    });
  });

  group('touch', () {
    testWidgets('long press selects a word, with handles and a toolbar', (
      tester,
    ) async {
      fakeClipboard(tester);
      final controller = PureEditorController.fromPlainText(
        'hello world again',
      );
      await tester.pumpWidget(app(controller));
      await tester.pump();
      final box = tester.getRect(find.byType(ParagraphBlockView));

      final gesture = await tester.startGesture(
        box.topLeft + const Offset(16 * 8 + 4, 8),
        kind: PointerDeviceKind.touch,
      );
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(controller.selection, sel('p0', 6, 'p0', 11));
      expect(find.byKey(const ValueKey('selection-handle-start')), findsOne);
      expect(find.byKey(const ValueKey('selection-handle-end')), findsOne);
      expect(find.text('Copy'), findsOneWidget);

      // Dragging the end handle extends the selection to the end.
      final handle = tester.getCenter(
        find.byKey(const ValueKey('selection-handle-end')),
      );
      final drag = await tester.startGesture(
        handle,
        kind: PointerDeviceKind.touch,
      );
      await drag.moveBy(const Offset(400, 0));
      await tester.pump();
      await drag.up();
      await tester.pumpAndSettle();
      expect(controller.selection, sel('p0', 6, 'p0', 17));
      expect(find.text('Copy'), findsOneWidget);

      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();
      expect(clipboard, 'world again');
    });

    testWidgets('touching outside the bar (a toolbar button) closes it', (
      tester,
    ) async {
      final controller = PureEditorController.fromPlainText('hello world');
      var pressed = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                TextButton(
                  onPressed: () => pressed++,
                  child: const Text('Font'),
                ),
                Expanded(
                  child: DefaultTextStyle(
                    style: const TextStyle(
                      fontSize: 16,
                      color: Color(0xFF000000),
                    ),
                    child: PureEditor(controller: controller, autofocus: true),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      final box = tester.getRect(find.byType(ParagraphBlockView));
      final gesture = await tester.startGesture(
        box.topLeft + const Offset(10, 8),
        kind: PointerDeviceKind.touch,
      );
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('Copy'), findsOneWidget);

      await tester.tap(find.text('Font'), kind: PointerDeviceKind.touch);
      await tester.pumpAndSettle();
      expect(pressed, 1);
      expect(find.text('Copy'), findsNothing);
      // The selection stays, for the toolbar to format it.
      expect(controller.selection.isCollapsed, isFalse);
    });

    testWidgets('a tap collapses the selection and hides the handles', (
      tester,
    ) async {
      final controller = PureEditorController.fromPlainText('hello world');
      await tester.pumpWidget(app(controller));
      await tester.pump();
      final box = tester.getRect(find.byType(ParagraphBlockView));
      final gesture = await tester.startGesture(
        box.topLeft + const Offset(10, 8),
        kind: PointerDeviceKind.touch,
      );
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('selection-handle-end')), findsOne);

      await tester.tapAt(
        box.topLeft + const Offset(150, 8),
        kind: PointerDeviceKind.touch,
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(controller.selection.isCollapsed, isTrue);
      expect(find.byKey(const ValueKey('selection-handle-end')), findsNothing);
      expect(find.text('Copy'), findsNothing);
    });
  });

  group('soft keyboard', () {
    DeltaTextInputClient client(WidgetTester tester) =>
        tester.state(find.byType(PureEditor)) as DeltaTextInputClient;

    testWidgets('Backspace at a paragraph start joins it to the one before', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final controller = PureEditorController.fromPlainText('one\ntwo');
      await tester.pumpWidget(app(controller));
      await tester.pump();
      controller.editor.setSelection(sel('p1', 0));
      await tester.pump();

      final ime = client(tester);
      // The IME sees an invisible character before the text.
      expect(ime.currentTextEditingValue!.text, '\u200Btwo');
      expect(ime.currentTextEditingValue!.selection.baseOffset, 1);

      // Typing still lands in the right place.
      ime.updateEditingValueWithDeltas([
        const TextEditingDeltaInsertion(
          oldText: '\u200Btwo',
          textInserted: 'x',
          insertionOffset: 1,
          selection: TextSelection.collapsed(offset: 2),
          composing: TextRange.empty,
        ),
      ]);
      expect(controller.document.toPlainText(), 'one\nxtwo');
      expect(controller.selection, sel('p1', 1));
      ime.updateEditingValueWithDeltas([
        const TextEditingDeltaDeletion(
          oldText: '\u200Bxtwo',
          deletedRange: TextRange(start: 1, end: 2),
          selection: TextSelection.collapsed(offset: 1),
          composing: TextRange.empty,
        ),
      ]);
      expect(controller.document.toPlainText(), 'one\ntwo');

      // Backspace with the caret at the start deletes the prefix.
      ime.updateEditingValueWithDeltas([
        const TextEditingDeltaDeletion(
          oldText: '\u200Btwo',
          deletedRange: TextRange(start: 0, end: 1),
          selection: TextSelection.collapsed(offset: 0),
          composing: TextRange.empty,
        ),
      ]);
      expect(controller.document.toPlainText(), 'onetwo');
      expect(controller.selection, sel('p0', 3));
      expect(ime.currentTextEditingValue!.text, '\u200Bonetwo');
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('desktop IMEs see the text as it is', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      final controller = PureEditorController.fromPlainText('one');
      await tester.pumpWidget(app(controller));
      await tester.pump();
      expect(client(tester).currentTextEditingValue!.text, 'one');
      debugDefaultTargetPlatformOverride = null;
    });
  });

  group('HTML clipboard (native)', () {
    const channel = MethodChannel('editor_flutter/clipboard');
    late Map<String, String?> systemClipboard;

    void fakePlugin(WidgetTester tester) {
      systemClipboard = {};
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        switch (call.method) {
          case 'write':
            final args = (call.arguments as Map).cast<String, String?>();
            systemClipboard = Map.of(args);
            return null;
          case 'read':
            return systemClipboard;
        }
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
    }

    testWidgets('copy puts HTML on the clipboard for other apps', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      fakePlugin(tester);
      final controller = PureEditorController.fromHtml(
        '<h2>Plan</h2><p>step <b>one</b></p>',
      );
      await tester.pumpWidget(app(controller));
      await tester.pump();
      final ids = controller.document.blocks.map((b) => b.id).toList();
      controller.editor.setSelection(sel(ids[0], 0, ids[1], 8));
      await pressShortcut(tester, LogicalKeyboardKey.keyC, meta: true);
      expect(systemClipboard['text'], 'Plan\nstep one');
      expect(
        systemClipboard['html'],
        '<h2>Plan</h2>\n<p>step <strong>one</strong></p>\n',
      );
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('paste of HTML from another app keeps its formatting', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      fakePlugin(tester);
      final controller = PureEditorController.fromPlainText('');
      await tester.pumpWidget(app(controller));
      await tester.pump();
      systemClipboard = {
        'text': 'Title\nA bold word',
        'html':
            '<meta charset="utf-8"><h1>Title</h1>'
            '<p>A <span style="font-weight:700">bold</span> word</p>',
      };
      await pressShortcut(tester, LogicalKeyboardKey.keyV, meta: true);
      await tester.pumpAndSettle();
      expect(
        controller.toHtml(),
        '<h1>Title</h1>\n<p>A <strong>bold</strong> word</p>\n',
      );
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('HTML with nothing usable falls back to the plain text', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      fakePlugin(tester);
      final controller = PureEditorController.fromPlainText('');
      await tester.pumpWidget(app(controller));
      await tester.pump();
      systemClipboard = {
        'text': 'plain',
        'html': '<img src="javascript:alert(1)">',
      };
      await pressShortcut(tester, LogicalKeyboardKey.keyV, meta: true);
      await tester.pumpAndSettle();
      expect(controller.document.toPlainText(), 'plain');
      debugDefaultTargetPlatformOverride = null;
    });
  });
}
