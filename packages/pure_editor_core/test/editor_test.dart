import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

/// A controllable clock for undo-grouping tests.
class FakeClock {
  DateTime now = DateTime(2026);
  void advance(Duration d) => now = now.add(d);
}

DocPosition at(String blockId, int offset) => DocPosition(blockId, offset);
DocSelection caret(String blockId, int offset) =>
    DocSelection.collapsed(at(blockId, offset));

Editor editorWith(
  List<String> lines, {
  DocSelection? selection,
  FakeClock? clock,
}) {
  final c = clock ?? FakeClock();
  return Editor(
    document: Document([
      for (var i = 0; i < lines.length; i++)
        ParagraphBlock(id: 'p$i', text: lines[i]),
    ]),
    selection: selection,
    clock: () => c.now,
  );
}

void type(Editor e, String text) {
  for (final ch in text.split('')) {
    e.insertText(ch);
  }
}

void main() {
  group('typing', () {
    test('inserts at the caret and moves it', () {
      final e = editorWith(['ac'], selection: caret('p0', 1));
      e.insertText('b');
      expect(e.document.toPlainText(), 'abc');
      expect(e.selection, caret('p0', 2));
    });

    test('replaces a selection', () {
      final e = editorWith([
        'hello world',
      ], selection: DocSelection(base: at('p0', 6), extent: at('p0', 11)));
      e.insertText('there');
      expect(e.document.toPlainText(), 'hello there');
      expect(e.selection, caret('p0', 11));
    });

    test('text with line breaks splits paragraphs', () {
      final e = editorWith(['ab'], selection: caret('p0', 1));
      e.insertText('1\n2\n3');
      expect(e.document.toPlainText(), 'a1\n2\n3b');
      expect(e.document.length, 3);
      expect(e.selection.extent.offset, 1);
      expect(e.selection.extent.blockId, e.document.blocks[2].id);
    });

    test('notifies listeners', () {
      final e = editorWith(['']);
      var calls = 0;
      e.addListener(() => calls++);
      e.insertText('x');
      expect(calls, 1);
    });
  });

  group('newline', () {
    test('splits at the caret, caret moves to the new block', () {
      final e = editorWith(['abcd'], selection: caret('p0', 2));
      e.insertNewline();
      expect(e.document.toPlainText(), 'ab\ncd');
      final newId = e.document.blocks[1].id;
      expect(e.selection, caret(newId, 0));
    });

    test('at the end creates an empty paragraph', () {
      final e = editorWith(['ab'], selection: caret('p0', 2));
      e.insertNewline();
      expect(e.document.toPlainText(), 'ab\n');
    });

    test('generated ids never collide with existing ones', () {
      final e = Editor(
        document: Document([
          ParagraphBlock(id: 'b1', text: 'x'),
          ParagraphBlock(id: 'b2', text: 'y'),
        ]),
      );
      e.insertNewline();
      final ids = e.document.blocks.map((b) => b.id).toSet();
      expect(ids.length, 3);
    });
  });

  group('deleteBackward', () {
    test('deletes the previous character', () {
      final e = editorWith(['abc'], selection: caret('p0', 2));
      e.deleteBackward();
      expect(e.document.toPlainText(), 'ac');
      expect(e.selection, caret('p0', 1));
    });

    test('at block start merges into the previous block', () {
      final e = editorWith(['ab', 'cd'], selection: caret('p1', 0));
      e.deleteBackward();
      expect(e.document.toPlainText(), 'abcd');
      expect(e.selection, caret('p0', 2));
    });

    test('at document start does nothing', () {
      final e = editorWith(['ab'], selection: caret('p0', 0));
      e.deleteBackward();
      expect(e.document.toPlainText(), 'ab');
      expect(e.canUndo, isFalse);
    });

    test('deletes a whole emoji (surrogate pair)', () {
      final e = editorWith(['a😀b'], selection: caret('p0', 3));
      e.deleteBackward();
      expect(e.document.toPlainText(), 'ab');
      expect(e.selection, caret('p0', 1));
    });
  });

  group('deleteForward', () {
    test('deletes the next character', () {
      final e = editorWith(['abc'], selection: caret('p0', 1));
      e.deleteForward();
      expect(e.document.toPlainText(), 'ac');
      expect(e.selection, caret('p0', 1));
    });

    test('at block end merges the next block in', () {
      final e = editorWith(['ab', 'cd'], selection: caret('p0', 2));
      e.deleteForward();
      expect(e.document.toPlainText(), 'abcd');
      expect(e.selection, caret('p0', 2));
    });

    test('at document end does nothing', () {
      final e = editorWith(['ab'], selection: caret('p0', 2));
      e.deleteForward();
      expect(e.canUndo, isFalse);
    });
  });

  group('deleteSelection across blocks', () {
    test('joins the remaining parts of first and last block', () {
      final e = editorWith([
        'hello',
        'middle',
        'more',
        'world',
      ], selection: DocSelection(base: at('p3', 2), extent: at('p0', 2)));
      e.deleteSelection();
      expect(e.document.toPlainText(), 'herld');
      expect(e.document.length, 1);
      expect(e.selection, caret('p0', 2));
    });

    test('select all + type replaces everything', () {
      final e = editorWith(['one', 'two', 'three']);
      e.selectAll();
      e.insertText('x');
      expect(e.document.toPlainText(), 'x');
    });

    test('backspace with selection deletes only the selection', () {
      final e = editorWith([
        'abc',
        'def',
      ], selection: DocSelection(base: at('p0', 1), extent: at('p1', 1)));
      e.deleteBackward();
      expect(e.document.toPlainText(), 'aef');
    });
  });

  group('caret movement', () {
    test('moveLeft/Right cross block boundaries', () {
      final e = editorWith(['ab', 'cd'], selection: caret('p1', 0));
      e.moveLeft();
      expect(e.selection, caret('p0', 2));
      e.moveRight();
      expect(e.selection, caret('p1', 0));
    });

    test('stops at document edges', () {
      final e = editorWith(['ab'], selection: caret('p0', 0));
      e.moveLeft();
      expect(e.selection, caret('p0', 0));
    });

    test('extend grows a selection; plain move collapses it', () {
      final e = editorWith(['abcd'], selection: caret('p0', 1));
      e.moveRight(extend: true);
      e.moveRight(extend: true);
      expect(e.selection, DocSelection(base: at('p0', 1), extent: at('p0', 3)));
      e.moveLeft();
      expect(e.selection, caret('p0', 1));
    });

    test('moves over emoji as one character', () {
      final e = editorWith(['😀'], selection: caret('p0', 0));
      e.moveRight();
      expect(e.selection, caret('p0', 2));
    });

    test('moveToPreviousBlock clamps the offset', () {
      final e = editorWith(['ab', 'cdefg'], selection: caret('p1', 4));
      e.moveToPreviousBlock();
      expect(e.selection, caret('p0', 2));
    });

    test('invalid selection is rejected', () {
      final e = editorWith(['ab']);
      expect(() => e.setSelection(caret('p0', 5)), throwsArgumentError);
      expect(() => e.setSelection(caret('nope', 0)), throwsArgumentError);
    });
  });

  group('undo / redo', () {
    test('undo restores document and caret; redo reapplies', () {
      final e = editorWith(['ab'], selection: caret('p0', 2));
      e.insertNewline();
      final afterSplit = e.document;
      expect(e.undo(), isTrue);
      expect(e.document.toPlainText(), 'ab');
      expect(e.selection, caret('p0', 2));
      expect(e.redo(), isTrue);
      expect(e.document, afterSplit);
    });

    test('quick typing of one word is one undo step', () {
      final e = editorWith(['']);
      type(e, 'hello');
      e.undo();
      expect(e.document.toPlainText(), '');
      expect(e.canUndo, isFalse);
    });

    test('each word is its own undo step', () {
      final e = editorWith(['']);
      type(e, 'hello world');
      e.undo();
      expect(e.document.toPlainText(), 'hello');
      e.undo();
      expect(e.document.toPlainText(), '');
    });

    test('a pause starts a new undo step', () {
      final clock = FakeClock();
      final e = editorWith([''], clock: clock);
      type(e, 'ab');
      clock.advance(const Duration(seconds: 2));
      type(e, 'cd');
      e.undo();
      expect(e.document.toPlainText(), 'ab');
    });

    test('moving the caret starts a new undo step', () {
      final e = editorWith(['']);
      type(e, 'ab');
      e.moveLeft();
      type(e, 'X');
      e.undo();
      expect(e.document.toPlainText(), 'ab');
    });

    test('typing then deleting are separate steps', () {
      final e = editorWith(['']);
      type(e, 'abc');
      e.deleteBackward();
      e.deleteBackward();
      expect(e.document.toPlainText(), 'a');
      e.undo();
      expect(e.document.toPlainText(), 'abc');
      e.undo();
      expect(e.document.toPlainText(), '');
    });

    test('a new edit clears redo', () {
      final e = editorWith(['']);
      type(e, 'a');
      e.undo();
      type(e, 'b');
      expect(e.canRedo, isFalse);
      expect(e.redo(), isFalse);
    });

    test('undo of a multi-block delete restores every block', () {
      final e = editorWith([
        'hello',
        'middle',
        'world',
      ], selection: DocSelection(base: at('p0', 2), extent: at('p2', 3)));
      final before = e.document;
      e.deleteSelection();
      e.undo();
      expect(e.document, before);
      expect(e.selection, DocSelection(base: at('p0', 2), extent: at('p2', 3)));
    });

    test('long random-ish session undoes back to the start', () {
      final e = editorWith(['start']);
      final initial = e.document;
      e.setSelection(caret('p0', 5));
      type(e, ' one');
      e.insertNewline();
      type(e, 'two');
      e.moveLeft();
      e.deleteBackward();
      e.insertNewline();
      e.selectAll();
      e.insertText('replaced\nall');
      e.deleteBackward();
      while (e.undo()) {}
      expect(e.document, initial);
      while (e.redo()) {}
      expect(e.document.toPlainText(), 'replaced\nal');
    });
  });

  group('replaceText (IME)', () {
    test('replaces a range within a block', () {
      final e = editorWith(['teh cat'], selection: caret('p0', 3));
      e.replaceText('p0', 0, 3, 'the');
      expect(e.document.toPlainText(), 'the cat');
      expect(e.selection, caret('p0', 3));
    });
  });
}
