import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<PureEditorController> pumpEditor(
  WidgetTester tester,
  String text, {
  bool toolbar = false,
}) async {
  final controller = PureEditorController.fromPlainText(text);
  addTearDown(controller.dispose);
  final editor = DefaultTextStyle(
    style: const TextStyle(fontSize: 16, color: Color(0xFF000000)),
    child: PureEditor(controller: controller, autofocus: true),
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

Future<void> pressWith(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool shift = false,
}) async {
  await tester.sendKeyDownEvent(primary);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
  await tester.sendKeyEvent(key);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
  await tester.sendKeyUpEvent(primary);
  await tester.pumpAndSettle();
}

DocSelection range(String id, int start, int end) =>
    DocSelection(base: DocPosition(id, start), extent: DocPosition(id, end));

final findField = find.byKey(const ValueKey('find-field'));
final replaceField = find.byKey(const ValueKey('replace-field'));
final status = find.byKey(const ValueKey('find-status'));

String statusText(WidgetTester tester) => tester.widget<Text>(status).data!;

/// Every RenderParagraphBlock's matches, by its text.
List<TextRange> drawnMatches(WidgetTester tester, String blockId) => tester
    .widget<ParagraphBlockView>(
      find.byWidgetPredicate(
        (w) => w is ParagraphBlockView && w.key.toString().contains(blockId),
      ),
    )
    .findMatches;

void main() {
  testWidgets('Ctrl+F opens the bar; typing finds and selects', (tester) async {
    final c = await pumpEditor(tester, 'one cat\ntwo Cats\nthree');
    expect(findField, findsNothing);

    await pressWith(tester, LogicalKeyboardKey.keyF);
    expect(findField, findsOneWidget);
    await tester.enterText(findField, 'cat');
    await tester.pumpAndSettle();

    expect(c.find.matches, const [
      TextMatch('p0', 4, 7),
      TextMatch('p1', 4, 7),
    ]);
    expect(c.selection, range('p0', 4, 7));
    expect(statusText(tester), '1 of 2');
    expect(drawnMatches(tester, 'p0'), const [TextRange(start: 4, end: 7)]);
    expect(drawnMatches(tester, 'p2'), isEmpty);

    // Enter: the next one; past the last, back to the first.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(c.selection, range('p1', 4, 7));
    expect(statusText(tester), '2 of 2');
    await tester.tap(find.byKey(const ValueKey('find-next')));
    await tester.pumpAndSettle();
    expect(c.selection, range('p0', 4, 7));
    await tester.tap(find.byKey(const ValueKey('find-previous')));
    await tester.pumpAndSettle();
    expect(c.selection, range('p1', 4, 7));

    // Match case.
    await tester.tap(find.byKey(const ValueKey('find-match-case')));
    await tester.pumpAndSettle();
    expect(c.find.matches, const [TextMatch('p0', 4, 7)]);
    expect(statusText(tester), '1 of 1');
    await tester.enterText(findField, 'dog');
    await tester.pumpAndSettle();
    expect(statusText(tester), 'No results');

    // Escape closes it; the highlights go.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(findField, findsNothing);
    expect(c.find.isOpen, isFalse);
    expect(drawnMatches(tester, 'p0'), isEmpty);
  });

  testWidgets('the selected word becomes the search', (tester) async {
    final c = await pumpEditor(tester, 'red green red');
    c.editor.setSelection(range('p0', 4, 9));
    await tester.pump();
    await pressWith(tester, LogicalKeyboardKey.keyF);
    expect(tester.widget<TextField>(findField).controller!.text, 'green');
    expect(statusText(tester), '1 of 1');
  });

  testWidgets('Ctrl+G goes to the next match from the editor', (tester) async {
    final c = await pumpEditor(tester, 'a b a b a');
    c.find
      ..open()
      ..query = 'a';
    await tester.pumpAndSettle();
    expect(c.selection, range('p0', 0, 1));
    // Back in the editor.
    c.editor.setSelection(const DocSelection.collapsed(DocPosition('p0', 3)));
    await tester.tap(find.byType(PureEditor), warnIfMissed: false);
    await tester.pumpAndSettle();
    c.editor.setSelection(const DocSelection.collapsed(DocPosition('p0', 3)));
    await tester.pump();
    await pressWith(tester, LogicalKeyboardKey.keyG);
    expect(c.selection, range('p0', 4, 5));
    await pressWith(tester, LogicalKeyboardKey.keyG, shift: true);
    expect(c.selection, range('p0', 0, 1));
  });

  testWidgets('replace one, then all, each one undo step', (tester) async {
    final c = await pumpEditor(tester, 'cat cat\ncat');
    await pressWith(tester, LogicalKeyboardKey.keyH);
    expect(replaceField, findsOneWidget);
    await tester.enterText(findField, 'cat');
    await tester.enterText(replaceField, 'dog');
    await tester.pumpAndSettle();
    expect(c.selection, range('p0', 0, 3));

    await tester.tap(find.byKey(const ValueKey('replace-one')));
    await tester.pumpAndSettle();
    expect(c.document.paragraph('p0').text, 'dog cat');
    // On to the next one.
    expect(c.selection, range('p0', 4, 7));
    expect(statusText(tester), '1 of 2');

    await tester.tap(find.byKey(const ValueKey('replace-all')));
    await tester.pumpAndSettle();
    expect(c.document.toPlainText(), 'dog dog\ndog');
    expect(statusText(tester), 'Replaced 2');

    c.editor.undo();
    await tester.pumpAndSettle();
    expect(c.document.toPlainText(), 'dog cat\ncat');
    c.editor.undo();
    await tester.pumpAndSettle();
    expect(c.document.toPlainText(), 'cat cat\ncat');
    expect(statusText(tester), '1 of 3');
  });

  testWidgets('Enter in the replace field replaces', (tester) async {
    final c = await pumpEditor(tester, 'x x');
    c.find
      ..open(replace: true)
      ..query = 'x';
    await tester.pumpAndSettle();
    await tester.enterText(replaceField, 'yy');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(c.document.toPlainText(), 'yy x');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(c.document.toPlainText(), 'yy yy');
    expect(statusText(tester), 'No results');
  });

  testWidgets("a phone keyboard's search key goes to the next match", (
    tester,
  ) async {
    final c = await pumpEditor(tester, 'a a');
    await pressWith(tester, LogicalKeyboardKey.keyF);
    await tester.enterText(findField, 'a');
    await tester.pumpAndSettle();
    expect(c.selection, range('p0', 0, 1));
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(c.selection, range('p0', 2, 3));
    // The field keeps the focus for the next one.
    expect(tester.widget<TextField>(findField).focusNode!.hasFocus, isTrue);
  });

  testWidgets('a match far down is scrolled to', (tester) async {
    final c = await pumpEditor(
      tester,
      [for (var i = 0; i < 300; i++) 'line $i'].join('\n'),
    );
    c.find
      ..open()
      ..query = 'line 250';
    await tester.pumpAndSettle();
    expect(c.selection, range('p250', 0, 8));
    final view = tester.getRect(find.byType(PureEditor));
    final line = tester.getRect(
      find.byWidgetPredicate(
        (w) => w is ParagraphBlockView && w.key.toString().contains('p250]'),
      ),
    );
    expect(view.contains(line.center), isTrue);
  });

  testWidgets('the toolbar button opens and closes the bar', (tester) async {
    final c = await pumpEditor(tester, 'hello', toolbar: true);
    final button = find.byKey(const ValueKey('toolbar-find'));
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(c.find.isOpen, isTrue);
    expect(findField, findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(findField, findsNothing);
  });

  testWidgets('matches inside table cells are drawn', (tester) async {
    final c = PureEditorController(
      document: Document([
        ParagraphBlock(id: 'x', text: 'pear'),
        TableBlock(
          id: 't',
          rows: [
            [
              TableBlockCell(
                id: 'c1',
                blocks: [ParagraphBlock(id: 'a', text: 'apple pear')],
              ),
              TableBlockCell(
                id: 'c2',
                blocks: [ParagraphBlock(id: 'b', text: 'plum')],
              ),
            ],
          ],
        ),
      ]),
    );
    addTearDown(c.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PureEditor(controller: c)),
      ),
    );
    c.find
      ..open()
      ..query = 'pear';
    await tester.pumpAndSettle();
    expect(drawnMatches(tester, ' a]'), const [TextRange(start: 6, end: 10)]);
    expect(drawnMatches(tester, ' b]'), isEmpty);
  });
}
