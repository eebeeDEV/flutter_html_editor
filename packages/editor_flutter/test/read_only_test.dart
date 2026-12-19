import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A fake system clipboard (plain text; no native HTML clipboard).
String? clipboard;

void fakeClipboard(WidgetTester tester) {
  clipboard = null;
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

late List<String> linksOpened;

Future<PureEditorController> pumpEditor(
  WidgetTester tester, {
  Document? document,
  bool readOnly = true,
  bool toolbar = false,
  String? placeholder,
}) async {
  linksOpened = [];
  final controller = PureEditorController(
    document: document ?? Document([ParagraphBlock(id: 'p', text: 'hello')]),
    readOnly: readOnly,
  );
  addTearDown(controller.dispose);
  final editor = DefaultTextStyle(
    style: const TextStyle(fontSize: 16, color: Color(0xFF000000)),
    child: PureEditor(
      controller: controller,
      autofocus: true,
      onLinkTap: linksOpened.add,
      imageProvider: (_) => null,
      placeholder: placeholder,
    ),
  );
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: toolbar
            ? Column(
                children: [
                  PureEditorToolbar(controller: controller),
                  Expanded(child: editor),
                ],
              )
            : editor,
      ),
    ),
  );
  await tester.pump();
  return controller;
}

/// ⌘ on Apple platforms, Ctrl elsewhere (tests run as Android).
LogicalKeyboardKey get primary => defaultTargetPlatform == TargetPlatform.macOS
    ? LogicalKeyboardKey.meta
    : LogicalKeyboardKey.control;

Future<void> pressWith(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(primary);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(primary);
  await tester.pumpAndSettle();
}

Future<void> click(WidgetTester tester, Offset at) async {
  final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await gesture.down(at);
  await gesture.up();
  await tester.pump(kDoubleTapTimeout);
}

DocSelection caret(String id, int offset) =>
    DocSelection.collapsed(DocPosition(id, offset));

ParagraphBlockView paragraphView(WidgetTester tester, String id) =>
    tester.widget<ParagraphBlockView>(
      find.byWidgetPredicate(
        (w) => w is ParagraphBlockView && w.key.toString().endsWith(' $id]'),
      ),
    );

void main() {
  group('read-only', () {
    testWidgets('keys that edit do nothing; moving and selecting work', (
      tester,
    ) async {
      final c = await pumpEditor(tester);
      final before = c.document;
      c.editor.setSelection(caret('p', 2));
      await tester.pump();

      for (final key in [
        LogicalKeyboardKey.backspace,
        LogicalKeyboardKey.delete,
        LogicalKeyboardKey.enter,
      ]) {
        await tester.sendKeyEvent(key);
      }
      await pressWith(tester, LogicalKeyboardKey.keyB);
      await pressWith(tester, LogicalKeyboardKey.keyX);
      await pressWith(tester, LogicalKeyboardKey.keyV);
      await pressWith(tester, LogicalKeyboardKey.keyZ);
      expect(identical(c.document, before), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(c.selection, caret('p', 3));
      await pressWith(tester, LogicalKeyboardKey.keyA);
      expect(c.editor.selectedText, 'hello');
    });

    testWidgets('no keyboard or input method; no caret', (tester) async {
      final c = await pumpEditor(tester);
      final line = tester.getRect(find.byType(ParagraphBlockView));
      await click(tester, line.center);
      expect(tester.testTextInput.hasAnyClients, isFalse);
      expect(paragraphView(tester, 'p').showCaret, isFalse);

      // Editable again: the input method comes back while focused.
      c.readOnly = false;
      await tester.pump();
      expect(tester.testTextInput.hasAnyClients, isTrue);
      c.readOnly = true;
      await tester.pump();
      expect(tester.testTextInput.hasAnyClients, isFalse);
    });

    testWidgets('copy still works', (tester) async {
      fakeClipboard(tester);
      final c = await pumpEditor(tester);
      c.editor.setSelection(
        const DocSelection(
          base: DocPosition('p', 1),
          extent: DocPosition('p', 4),
        ),
      );
      await tester.pump();
      await pressWith(tester, LogicalKeyboardKey.keyC);
      expect(clipboard, 'ell');
    });

    testWidgets('a plain click opens a link', (tester) async {
      final c = await pumpEditor(
        tester,
        document: Document([
          ParagraphBlock(
            id: 'p',
            content: InlineText([
              TextRun('see ', const {}),
              TextRun('docs', {const Mark.link('https://flutter.dev')}),
            ]),
          ),
        ]),
      );
      final line = tester.getRect(find.byType(ParagraphBlockView));
      await click(tester, line.topLeft + const Offset(16 * 5 + 4, 8));
      expect(linksOpened, ['https://flutter.dev']);

      // Editable: a plain click only places the caret.
      c.readOnly = false;
      await tester.pump();
      await click(tester, line.topLeft + const Offset(16 * 5 + 4, 8));
      expect(linksOpened, hasLength(1));
      expect(c.selection, caret('p', 5));
    });

    testWidgets('a tap on a link opens it', (tester) async {
      await pumpEditor(
        tester,
        document: Document([
          ParagraphBlock(
            id: 'p',
            content: InlineText([
              TextRun('docs', {const Mark.link('https://flutter.dev')}),
            ]),
          ),
        ]),
      );
      final line = tester.getRect(find.byType(ParagraphBlockView));
      await tester.tapAt(
        line.topLeft + const Offset(24, 8),
        kind: PointerDeviceKind.touch,
      );
      await tester.pump(kDoubleTapTimeout);
      expect(linksOpened, ['https://flutter.dev']);
      expect(find.byKey(const ValueKey('caret-handle')), findsNothing);
    });

    testWidgets('the menu has Copy and Select all only', (tester) async {
      final c = await pumpEditor(tester);
      c.editor.setSelection(
        const DocSelection(
          base: DocPosition('p', 0),
          extent: DocPosition('p', 5),
        ),
      );
      await tester.pump();
      final line = tester.getRect(find.byType(ParagraphBlockView));
      final gesture = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryButton,
      );
      await gesture.down(line.topLeft + const Offset(24, 8));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('Copy'), findsOneWidget);
      expect(find.text('Select all'), findsOneWidget);
      expect(find.text('Cut'), findsNothing);
      expect(find.text('Paste'), findsNothing);
    });

    testWidgets('pictures and table columns cannot be resized', (tester) async {
      final c = await pumpEditor(
        tester,
        document: Document([
          ImageBlock(id: 'i', src: 'cat.png', alt: 'A cat', width: 200),
          TableBlock(
            id: 't',
            rows: [
              [
                TableBlockCell(
                  id: 'c1',
                  blocks: [ParagraphBlock(id: 'a', text: 'a')],
                ),
                TableBlockCell(
                  id: 'c2',
                  blocks: [ParagraphBlock(id: 'b', text: 'b')],
                ),
              ],
            ],
          ),
        ]),
      );
      c.editor.selectImage('i');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('image-resize-handle')), findsNothing);
      expect(find.byKey(const ValueKey('table-border-0')), findsNothing);

      c.readOnly = false;
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('image-resize-handle')), findsOne);
      expect(find.byKey(const ValueKey('table-border-0')), findsOne);
    });

    testWidgets('find works, replace does not', (tester) async {
      final c = await pumpEditor(tester, toolbar: true);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('find-field')), findsOneWidget);
      expect(find.byKey(const ValueKey('replace-field')), findsNothing);
      expect(find.byKey(const ValueKey('find-toggle-replace')), findsNothing);
      await tester.enterText(find.byKey(const ValueKey('find-field')), 'll');
      await tester.pumpAndSettle();
      expect(
        c.selection,
        const DocSelection(
          base: DocPosition('p', 2),
          extent: DocPosition('p', 4),
        ),
      );
    });

    testWidgets("the toolbar's editing buttons take no clicks", (tester) async {
      final c = await pumpEditor(tester, toolbar: true);
      c.editor.selectAll();
      await tester.pump();
      await tester.tap(find.byTooltip('Bold (Ctrl+B)'), warnIfMissed: false);
      await tester.pump();
      expect(c.editor.isMarkActive(MarkType.bold), isFalse);
      // Find still works.
      await tester.tap(find.byKey(const ValueKey('toolbar-find')));
      await tester.pumpAndSettle();
      expect(c.find.isOpen, isTrue);

      c.readOnly = false;
      await tester.pump();
      c.editor.selectAll();
      await tester.tap(find.byTooltip('Bold (Ctrl+B)'));
      await tester.pump();
      expect(c.editor.isMarkActive(MarkType.bold), isTrue);
    });
  });

  group('placeholder', () {
    testWidgets('shown while the document is empty', (tester) async {
      final c = await pumpEditor(
        tester,
        readOnly: false,
        document: Document([ParagraphBlock(id: 'p')]),
        placeholder: 'Write something…',
      );
      expect(paragraphView(tester, 'p').placeholder?.text, 'Write something…');
      // Drawn lighter than the text.
      final color = paragraphView(tester, 'p').placeholder!.style!.color!;
      expect(color.a, closeTo(0.4, 0.01));

      c.editor.insertText('x');
      await tester.pump();
      expect(paragraphView(tester, 'p').placeholder, isNull);
      c.editor.deleteBackward();
      await tester.pump();
      expect(paragraphView(tester, 'p').placeholder, isNotNull);

      // An empty line among others is not an empty document.
      c.editor.insertNewline();
      await tester.pump();
      expect(
        find.byWidgetPredicate(
          (w) => w is ParagraphBlockView && w.placeholder != null,
        ),
        findsNothing,
      );
    });

    testWidgets('a long placeholder wraps and the line grows', (tester) async {
      tester.view.physicalSize = const Size(300, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpEditor(
        tester,
        readOnly: false,
        document: Document([ParagraphBlock(id: 'p')]),
        placeholder: 'A placeholder long enough to need two lines here',
      );
      // 16 a line, and the hint needs more than one at this width.
      expect(
        tester.getSize(find.byType(ParagraphBlockView)).height,
        greaterThan(16),
      );
    });
  });
}
