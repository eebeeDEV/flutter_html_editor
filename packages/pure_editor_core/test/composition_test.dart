import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

void main() {
  late DateTime now;
  late Editor e;

  setUp(() {
    now = DateTime(2026);
    e = Editor(
      document: Document([ParagraphBlock(id: 'p', text: 'x')]),
      selection: const DocSelection.collapsed(DocPosition('p', 1)),
      clock: () => now,
    );
  });

  String text() => e.document.paragraph('p').text;
  DocSelection at(int offset) =>
      DocSelection.collapsed(DocPosition('p', offset));

  test('composition steps are one undo step, however slow', () {
    e.replaceText('p', 1, 1, 'n', selectionAfter: at(2), composing: true);
    now = now.add(const Duration(seconds: 10));
    e.replaceText('p', 1, 2, 'に', selectionAfter: at(2), composing: true);
    // The IME moves its caret inside the composition.
    e.setSelection(at(1));
    now = now.add(const Duration(seconds: 10));
    e.replaceText('p', 1, 2, '日', selectionAfter: at(2), composing: true);
    e.endComposition();
    e.insertText('!');
    expect(text(), 'x日!');
    e.undo();
    expect(text(), 'x日');
    e.undo();
    expect(text(), 'x');
    expect(e.selection, at(1));
  });

  test('after endComposition the next composition is a new step', () {
    e.replaceText('p', 1, 1, 'a', selectionAfter: at(2), composing: true);
    e.endComposition();
    e.replaceText('p', 2, 2, 'b', selectionAfter: at(3), composing: true);
    e.endComposition();
    e.undo();
    expect(text(), 'xa');
  });

  test('undo in the middle of a composition starts afresh', () {
    e.replaceText('p', 1, 1, 'a', selectionAfter: at(2), composing: true);
    e.undo();
    e.replaceText('p', 1, 1, 'b', selectionAfter: at(2), composing: true);
    e.replaceText('p', 1, 2, 'c', selectionAfter: at(2), composing: true);
    e.undo();
    expect(text(), 'x');
    expect(e.canUndo, isFalse);
  });
}
