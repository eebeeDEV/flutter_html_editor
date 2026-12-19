import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'editor_view_test.dart' show host, sendDelta;

void main() {
  testWidgets('a composed word is one undo step', (tester) async {
    final controller = PureEditorController.fromPlainText('a');
    await tester.pumpWidget(host(controller));
    await tester.pump();
    controller.editor.setSelection(
      const DocSelection.collapsed(DocPosition('p0', 1)),
    );
    await tester.pump();

    // Japanese: k → か → かん → 漢 (committed), with pauses between.
    await sendDelta(
      tester,
      oldText: 'a',
      start: 1,
      end: 1,
      text: 'k',
      caret: 2,
      composing: const TextRange(start: 1, end: 2),
    );
    await tester.pump(const Duration(seconds: 2));
    await sendDelta(
      tester,
      oldText: 'ak',
      start: 1,
      end: 2,
      text: 'か',
      caret: 2,
      composing: const TextRange(start: 1, end: 2),
    );
    await sendDelta(
      tester,
      oldText: 'aか',
      start: 2,
      end: 2,
      text: 'ん',
      caret: 3,
      composing: const TextRange(start: 1, end: 3),
    );
    await tester.pump(const Duration(seconds: 2));
    await sendDelta(
      tester,
      oldText: 'aかん',
      start: 1,
      end: 3,
      text: '漢',
      caret: 2,
    );
    expect(controller.document.toPlainText(), 'a漢');

    // Then a plain letter: its own step.
    await sendDelta(
      tester,
      oldText: 'a漢',
      start: 2,
      end: 2,
      text: 'b',
      caret: 3,
    );
    expect(controller.document.toPlainText(), 'a漢b');

    controller.editor.undo();
    expect(controller.document.toPlainText(), 'a漢');
    controller.editor.undo();
    expect(controller.document.toPlainText(), 'a');
    expect(
      controller.selection,
      const DocSelection.collapsed(DocPosition('p0', 1)),
    );
    controller.editor.redo();
    expect(controller.document.toPlainText(), 'a漢');
  });

  testWidgets('two composed words are two undo steps', (tester) async {
    final controller = PureEditorController.fromPlainText('');
    await tester.pumpWidget(host(controller));
    await tester.pump();

    Future<void> compose(String before, String pinyin, String word) async {
      await sendDelta(
        tester,
        oldText: before,
        start: before.length,
        end: before.length,
        text: pinyin,
        caret: before.length + pinyin.length,
        composing: TextRange(
          start: before.length,
          end: before.length + pinyin.length,
        ),
      );
      await sendDelta(
        tester,
        oldText: before + pinyin,
        start: before.length,
        end: before.length + pinyin.length,
        text: word,
        caret: before.length + word.length,
      );
    }

    await compose('', 'ni', '你');
    await compose('你', 'hao', '好');
    expect(controller.document.toPlainText(), '你好');
    controller.editor.undo();
    expect(controller.document.toPlainText(), '你');
    controller.editor.undo();
    expect(controller.document.toPlainText(), '');
  });

  testWidgets('Backspace deletes a whole emoji sequence', (tester) async {
    const family = '\u{1F468}\u200D\u{1F469}\u200D\u{1F467}';
    final controller = PureEditorController.fromPlainText('a${family}b');
    await tester.pumpWidget(host(controller));
    await tester.pump();
    controller.editor.setSelection(
      const DocSelection.collapsed(DocPosition('p0', 1 + family.length)),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pump();
    expect(controller.document.toPlainText(), 'ab');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(controller.selection.extent.offset, 0);
  });
}
