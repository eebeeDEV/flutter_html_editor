import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart'
    show MaterialApp, Scaffold, IconButton, Icons;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget host(PureEditorController controller) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(),
    child: DefaultTextStyle(
      style: const TextStyle(fontSize: 16, color: Color(0xFF000000)),
      child: PureEditor(controller: controller, autofocus: true),
    ),
  ),
);

void main() {
  formattingTests();
  testWidgets('renders one render object per paragraph', (tester) async {
    final controller = PureEditorController.fromPlainText('one\ntwo\nthree');
    await tester.pumpWidget(host(controller));
    expect(find.byType(ParagraphBlockView), findsNWidgets(3));
  });

  testWidgets('keyboard: Enter splits, Backspace merges, arrows move', (
    tester,
  ) async {
    final controller = PureEditorController.fromPlainText('abcd');
    await tester.pumpWidget(host(controller));
    await tester.pump();

    controller.editor.setSelection(
      const DocSelection.collapsed(DocPosition('p0', 2)),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(controller.document.toPlainText(), 'ab\ncd');
    expect(find.byType(ParagraphBlockView), findsNWidgets(2));

    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pump();
    expect(controller.document.toPlainText(), 'abcd');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(controller.selection.extent.offset, 1);

    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    expect(controller.document.toPlainText(), 'acd');
  });

  testWidgets('arrow down/up move between paragraphs', (tester) async {
    final controller = PureEditorController.fromPlainText('first\nsecond');
    await tester.pumpWidget(host(controller));
    await tester.pump();

    controller.editor.setSelection(
      const DocSelection.collapsed(DocPosition('p0', 2)),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(controller.selection.extent.blockId, 'p1');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    expect(controller.selection.extent, const DocPosition('p0', 2));
  });

  testWidgets('tapping a paragraph places the caret there', (tester) async {
    final controller = PureEditorController.fromPlainText('first\nsecond');
    await tester.pumpWidget(host(controller));

    final second = find.byType(ParagraphBlockView).at(1);
    await tester.tapAt(tester.getTopRight(second) + const Offset(-1, 5));
    await tester.pump();
    expect(
      controller.selection,
      const DocSelection.collapsed(DocPosition('p1', 6)),
    );
  });

  group('IME deltas', () {
    testWidgets('typing inserts into the caret block', (tester) async {
      final controller = PureEditorController.fromPlainText('ab\ncd');
      await tester.pumpWidget(host(controller));
      await tester.pump();
      controller.editor.setSelection(
        const DocSelection.collapsed(DocPosition('p1', 1)),
      );
      await tester.pump();

      await sendDelta(
        tester,
        oldText: 'cd',
        start: 1,
        end: 1,
        text: 'X',
        caret: 2,
      );
      expect(controller.document.toPlainText(), 'ab\ncXd');
      expect(
        controller.selection,
        const DocSelection.collapsed(DocPosition('p1', 2)),
      );
    });

    testWidgets('typing "hello" into an empty paragraph (regression)', (
      tester,
    ) async {
      final controller = PureEditorController.fromPlainText('');
      await tester.pumpWidget(host(controller));
      await tester.pump();

      var text = '';
      for (final ch in 'hello'.split('')) {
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
      expect(controller.document.toPlainText(), 'hello');
      expect(
        controller.selection,
        const DocSelection.collapsed(DocPosition('p0', 5)),
      );
    });

    testWidgets('typing at the end of a paragraph keeps the caret after it', (
      tester,
    ) async {
      final controller = PureEditorController.fromPlainText('ab');
      await tester.pumpWidget(host(controller));
      await tester.pump();
      controller.editor.setSelection(
        const DocSelection.collapsed(DocPosition('p0', 2)),
      );
      await tester.pump();

      await sendDelta(
        tester,
        oldText: 'ab',
        start: 2,
        end: 2,
        text: 'c',
        caret: 3,
      );
      expect(
        controller.selection,
        const DocSelection.collapsed(DocPosition('p0', 3)),
      );
    });

    testWidgets('soft-keyboard newline splits the paragraph', (tester) async {
      final controller = PureEditorController.fromPlainText('abcd');
      await tester.pumpWidget(host(controller));
      await tester.pump();
      controller.editor.setSelection(
        const DocSelection.collapsed(DocPosition('p0', 2)),
      );
      await tester.pump();

      await sendDelta(
        tester,
        oldText: 'abcd',
        start: 2,
        end: 2,
        text: '\n',
        caret: 3,
      );
      expect(controller.document.toPlainText(), 'ab\ncd');
      expect(controller.document.length, 2);
    });

    testWidgets('composition is underlined, then committed', (tester) async {
      final controller = PureEditorController.fromPlainText('');
      await tester.pumpWidget(host(controller));
      await tester.pump();

      await sendDelta(
        tester,
        oldText: '',
        start: 0,
        end: 0,
        text: 'に',
        caret: 1,
        composing: const TextRange(start: 0, end: 1),
      );
      expect(controller.document.toPlainText(), 'に');
      final view = tester.widget<ParagraphBlockView>(
        find.byType(ParagraphBlockView),
      );
      expect(view.composing, const TextRange(start: 0, end: 1));

      // IME replaces the composing text with the chosen kanji.
      await sendDelta(
        tester,
        oldText: 'に',
        start: 0,
        end: 1,
        text: '二',
        caret: 1,
      );
      expect(controller.document.toPlainText(), '二');
      final after = tester.widget<ParagraphBlockView>(
        find.byType(ParagraphBlockView),
      );
      expect(after.composing, isNull);
    });
  });
}

void formattingTests() {
  group('formatting', () {
    testWidgets('Ctrl+B bolds the selection and renders it bold', (
      tester,
    ) async {
      final controller = PureEditorController.fromPlainText('hello world');
      await tester.pumpWidget(host(controller));
      await tester.pump();
      controller.editor.setSelection(
        const DocSelection(
          base: DocPosition('p0', 0),
          extent: DocPosition('p0', 5),
        ),
      );
      await tester.pump();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      expect(controller.toHtml().trim(), '<p><strong>hello</strong> world</p>');
      final render = tester.renderObject<RenderParagraphBlock>(
        find.byType(ParagraphBlockView),
      );
      final first = render.span.children!.first as TextSpan;
      expect(first.text, 'hello');
      expect(first.style?.fontWeight, FontWeight.w700);
    });

    testWidgets('Ctrl+K calls onLinkRequested', (tester) async {
      final controller = PureEditorController.fromPlainText('x');
      var requested = 0;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: PureEditor(
            controller: controller,
            autofocus: true,
            onLinkRequested: () => requested++,
          ),
        ),
      );
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(requested, 1);
    });

    testWidgets('toolbar toggles marks and shows active state', (tester) async {
      final controller = PureEditorController.fromHtml('<p>ab<em>cd</em></p>');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: PureEditorToolbar(controller: controller)),
        ),
      );
      IconButton button(IconData icon) =>
          tester.widget<IconButton>(find.widgetWithIcon(IconButton, icon));

      controller.editor.setSelection(
        const DocSelection(
          base: DocPosition('h0', 2),
          extent: DocPosition('h0', 4),
        ),
      );
      await tester.pump();
      expect(button(Icons.format_italic).isSelected, isTrue);
      expect(button(Icons.format_bold).isSelected, isFalse);

      await tester.tap(find.widgetWithIcon(IconButton, Icons.format_bold));
      await tester.pump();
      expect(
        controller.toHtml().trim(),
        '<p>ab<strong><em>cd</em></strong></p>',
      );
      expect(button(Icons.format_bold).isSelected, isTrue);
      expect(button(Icons.undo).onPressed, isNotNull);
    });
  });
}

/// Sends one text-editing delta through the platform channel, the way a
/// real keyboard/IME would.
Future<void> sendDelta(
  WidgetTester tester, {
  required String oldText,
  required int start,
  required int end,
  required String text,
  required int caret,
  TextRange composing = TextRange.empty,
}) async {
  // On phones the editor puts an invisible character before the text it
  // gives the IME (see PureEditor); offsets count it.
  final phone =
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
  if (phone) {
    oldText = '\u200B$oldText';
    start++;
    end++;
    caret++;
    if (composing.isValid) {
      composing = TextRange(start: composing.start + 1, end: composing.end + 1);
    }
  }
  final setClient = tester.testTextInput.log.lastWhere(
    (call) => call.method == 'TextInput.setClient',
  );
  final clientId = (setClient.arguments as List<dynamic>)[0] as int;
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.textInput.name,
    SystemChannels.textInput.codec.encodeMethodCall(
      MethodCall('TextInputClient.updateEditingStateWithDeltas', <dynamic>[
        clientId,
        <String, dynamic>{
          'deltas': <Map<String, dynamic>>[
            <String, dynamic>{
              'oldText': oldText,
              'deltaText': text,
              'deltaStart': start,
              'deltaEnd': end,
              'selectionBase': caret,
              'selectionExtent': caret,
              'selectionAffinity': 'TextAffinity.downstream',
              'selectionIsDirectional': false,
              'composingBase': composing.start,
              'composingExtent': composing.end,
            },
          ],
        },
      ]),
    ),
    (_) {},
  );
  await tester.pump();
}
