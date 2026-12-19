import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

late PureEditorController controller;

Future<void> pump(
  WidgetTester tester, {
  List<Block>? blocks,
  bool slashMenu = true,
  List<PureEditorSlashCommand> slashCommands = const [],
  bool toolbar = false,
}) async {
  controller = PureEditorController(
    document: Document(blocks ?? [ParagraphBlock(id: 'a', text: 'hello')]),
  );
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            if (toolbar)
              PureEditorToolbar(controller: controller, collapsible: false),
            Expanded(
              child: PureEditor(
                controller: controller,
                autofocus: true,
                imageProvider: (_) => null,
                slashMenu: slashMenu,
                slashCommands: slashCommands,
              ),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pump();
}

Future<void> caretAt(WidgetTester tester, String id, int offset) async {
  controller.editor.setSelection(
    DocSelection.collapsed(DocPosition(id, offset)),
  );
  await tester.pump();
}

Future<void> type(WidgetTester tester, String text) async {
  for (final ch in text.split('')) {
    controller.editor.insertText(ch);
    await tester.pump();
  }
  await tester.pump();
}

Finder get menu => find.byKey(const ValueKey('slash-menu'));

ParagraphBlock block(String id) => controller.document.paragraph(id);

void main() {
  testWidgets('"/" on an empty line opens the menu; typing filters; Enter '
      'runs the command', (tester) async {
    await pump(tester, blocks: [ParagraphBlock(id: 'a')]);
    await caretAt(tester, 'a', 0);
    await type(tester, '/');
    expect(menu, findsOneWidget);
    expect(find.text('Heading 1'), findsOneWidget);
    await type(tester, 'h2');
    expect(find.text('Heading 2'), findsOneWidget);
    expect(find.text('Heading 1'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(menu, findsNothing);
    expect(block('a').type, BlockType.heading2);
    expect(block('a').text, '');
    expect(controller.document.length, 1);
  });

  testWidgets('after a space too, not inside a word', (tester) async {
    await pump(tester);
    await caretAt(tester, 'a', 5);
    await type(tester, '/');
    expect(menu, findsNothing); // "hello/"
    await type(tester, ' /');
    expect(menu, findsOneWidget);
    await type(tester, 'quo');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(block('a').type, BlockType.quote);
    expect(block('a').text, 'hello/ ');
  });

  testWidgets('arrows move the choice; Escape closes and keeps the text', (
    tester,
  ) async {
    await pump(tester, blocks: [ParagraphBlock(id: 'a')]);
    await caretAt(tester, 'a', 0);
    await type(tester, '/');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(block('a').type, BlockType.heading1); // second item
    await type(tester, '/');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(menu, findsNothing);
    expect(block('a').text, '/');
    // Enter then makes a new line as usual.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(controller.document.length, 2);
  });

  testWidgets('a click picks a command; a line and a table', (tester) async {
    await pump(tester, blocks: [ParagraphBlock(id: 'a')]);
    await caretAt(tester, 'a', 0);
    await type(tester, '/line');
    await tester.tap(find.text('Horizontal line'));
    await tester.pump();
    expect(controller.document.blocks.whereType<DividerBlock>(), hasLength(1));
    expect(
      controller.document.blocks.whereType<ParagraphBlock>().first.text,
      '',
    );
    final last = controller.document.blocks.last.id;
    await caretAt(tester, last, 0);
    await type(tester, '/table');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    final table = controller.document.blocks.whereType<TableBlock>().single;
    expect((table.rowCount, table.columnCount), (3, 3));
  });

  testWidgets('no matches: "No results", and a space then closes it', (
    tester,
  ) async {
    await pump(tester, blocks: [ParagraphBlock(id: 'a')]);
    await caretAt(tester, 'a', 0);
    await type(tester, '/zzz');
    expect(find.text('No results'), findsOneWidget);
    await type(tester, ' ');
    expect(menu, findsNothing);
    expect(find.text('No results'), findsNothing);
    // Enter isn't taken while nothing matches.
    await type(tester, '/qq');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(controller.document.length, 2);
  });

  testWidgets('moving the caret away or deleting the "/" closes it', (
    tester,
  ) async {
    await pump(tester, blocks: [ParagraphBlock(id: 'a')]);
    await caretAt(tester, 'a', 0);
    await type(tester, '/');
    expect(menu, findsOneWidget);
    controller.editor.deleteBackward();
    await tester.pump();
    expect(menu, findsNothing);
    await type(tester, '/he');
    await caretAt(tester, 'a', 0);
    expect(menu, findsNothing);
  });

  testWidgets('app commands; the menu can be turned off', (tester) async {
    var ran = 0;
    await pump(
      tester,
      blocks: [ParagraphBlock(id: 'a')],
      slashCommands: [
        PureEditorSlashCommand(
          label: 'Signature',
          icon: const Icon(Icons.draw),
          keywords: const ['sign'],
          onSelected: (c) {
            ran++;
            c.editor.insertText('Regards');
          },
        ),
      ],
    );
    await caretAt(tester, 'a', 0);
    await type(tester, '/sig');
    expect(find.text('Signature'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(ran, 1);
    expect(block('a').text, 'Regards');

    await pump(tester, blocks: [ParagraphBlock(id: 'b')], slashMenu: false);
    await caretAt(tester, 'b', 0);
    await type(tester, '/');
    expect(menu, findsNothing);
  });

  testWidgets('superscript and subscript: the text typed next', (tester) async {
    await pump(
      tester,
      blocks: [ParagraphBlock(id: 'a', text: 'x')],
    );
    await caretAt(tester, 'a', 1);
    await type(tester, ' /sup');
    expect(find.text('Superscript'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await type(tester, '2');
    expect(controller.toHtml(), contains('x <sup>2</sup>'));
    // From superscript straight to subscript.
    await type(tester, ' /sub');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await type(tester, 'n');
    expect(controller.toHtml(), contains('<sup>2 </sup><sub>n</sub>'));
  });

  testWidgets('not in a code block', (tester) async {
    await pump(
      tester,
      blocks: [
        ParagraphBlock(
          id: 'a',
          text: '',
          format: const BlockFormat(BlockType.codeBlock),
        ),
      ],
    );
    await caretAt(tester, 'a', 0);
    await type(tester, '/');
    expect(menu, findsNothing);
  });

  group('superscript and subscript', () {
    testWidgets('toolbar buttons and shortcuts', (tester) async {
      await pump(tester, toolbar: true);
      controller.editor.setSelection(
        const DocSelection(
          base: DocPosition('a', 1),
          extent: DocPosition('a', 3),
        ),
      );
      await tester.pump();
      await tester.tap(find.byIcon(Icons.superscript));
      await tester.pump();
      expect(controller.editor.isMarkActive(MarkType.superscript), isTrue);
      final primary =
          defaultTargetPlatform == TargetPlatform.macOS ||
              defaultTargetPlatform == TargetPlatform.iOS
          ? LogicalKeyboardKey.meta
          : LogicalKeyboardKey.control;
      await tester.sendKeyDownEvent(primary);
      await tester.sendKeyEvent(LogicalKeyboardKey.comma);
      await tester.sendKeyUpEvent(primary);
      await tester.pump();
      expect(controller.editor.isMarkActive(MarkType.subscript), isTrue);
      expect(controller.editor.isMarkActive(MarkType.superscript), isFalse);
      expect(controller.toHtml(), contains('h<sub>el</sub>lo'));
    });

    test('script runs: smaller, and raised or lowered', () {
      const styles = PureEditorStyles();
      const base = TextStyle(fontSize: 20, color: Color(0xFF000000));
      final content = parseHtml('<p>x<sup>2</sup>H<sub>2</sub></p>').paragraph(
        parseHtml('<p>x<sup>2</sup>H<sub>2</sub></p>').blocks.first.id,
      );
      final runs = styles.scriptRuns(content.content, base);
      expect(runs, hasLength(2));
      expect((runs[0].start, runs[0].end), (1, 2));
      expect(runs[0].style.fontSize, 15);
      expect(runs[0].style.color, const Color(0xFF000000));
      expect(runs[0].shift, lessThan(0));
      expect(runs[1].shift, greaterThan(0));
      // Laid out smaller and invisible: painted by the paragraph.
      final span = styles.buildSpan(content.content, base);
      final sup = span.children![1] as TextSpan;
      expect(sup.style!.fontSize, 15);
      expect(sup.style!.color!.a, 0);
    });
  });
}
