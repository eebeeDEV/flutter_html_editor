import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

ParagraphBlock p(String id, String text) => ParagraphBlock(id: id, text: text);

TableBlockCell cell(String id, String text) =>
    TableBlockCell(id: 'cell-$id', blocks: [p(id, text)]);

void main() {
  group('findText', () {
    test('finds every match in document order, cells row by row', () {
      final doc = Document([
        p('a', 'cat and Cat'),
        TableBlock(
          id: 't',
          rows: [
            [cell('c1', 'cat'), cell('c2', 'no')],
            [cell('c3', 'concatenate'), cell('c4', 'CAT')],
          ],
        ),
        p('z', 'the cat'),
      ]);
      expect(findText(doc, 'cat'), const [
        TextMatch('a', 0, 3),
        TextMatch('a', 8, 11),
        TextMatch('c1', 0, 3),
        TextMatch('c3', 3, 6),
        TextMatch('c4', 0, 3),
        TextMatch('z', 4, 7),
      ]);
    });

    test('match case', () {
      final doc = Document([p('a', 'Cat cat CAT')]);
      expect(findText(doc, 'Cat', matchCase: true), const [
        TextMatch('a', 0, 3),
      ]);
      expect(findText(doc, 'cAt'), hasLength(3));
    });

    test('whole words', () {
      final doc = Document([p('a', 'cat cats bobcat cat_x cat. (cat)')]);
      expect(findText(doc, 'cat', wholeWord: true), const [
        TextMatch('a', 0, 3),
        TextMatch('a', 22, 25),
        TextMatch('a', 28, 31),
      ]);
    });

    test('matches do not overlap', () {
      final doc = Document([p('a', 'aaaa')]);
      expect(findText(doc, 'aa'), const [
        TextMatch('a', 0, 2),
        TextMatch('a', 2, 4),
      ]);
    });

    test('never inside a character', () {
      // "é" as e + combining accent; a thumbs up with a skin tone.
      final doc = Document([p('a', 'cafe\u0301 cafe 👍🏽 👍')]);
      expect(findText(doc, 'cafe'), const [TextMatch('a', 6, 10)]);
      expect(findText(doc, '👍'), const [TextMatch('a', 16, 18)]);
    });

    test('case folding keeps offsets', () {
      // However a platform lower-cases "İ", offsets stay those of the text.
      final doc = Document([p('a', 'İstanbul Ankara')]);
      expect(findText(doc, 'ankara'), const [TextMatch('a', 9, 15)]);
      expect(foldCase('İA').length, 2);
    });

    test('an empty query or no paragraphs match nothing', () {
      final doc = Document([p('a', 'text')]);
      expect(findText(doc, ''), isEmpty);
      expect(findText(doc, 'q'), isEmpty);
    });

    test('a match is within one paragraph', () {
      final doc = Document([p('a', 'end of'), p('b', 'line')]);
      expect(findText(doc, 'of\nline'), isEmpty);
      expect(findText(doc, 'ofline'), isEmpty);
    });
  });

  group('replace', () {
    late Editor e;

    setUp(() {
      e = Editor(
        document: Document([
          ParagraphBlock(
            id: 'a',
            content: InlineText([
              TextRun('a ', {}),
              TextRun('cat', {Mark.bold}),
              TextRun(' and a cat', {}),
            ]),
          ),
          TableBlock(
            id: 't',
            rows: [
              [cell('c1', 'cat cat'), cell('c2', 'dog')],
            ],
          ),
          p('z', 'last'),
        ]),
        selection: const DocSelection.collapsed(DocPosition('z', 4)),
      );
    });

    test('one match: replaced, selected, formatting kept', () {
      final matches = findText(e.document, 'cat');
      e.replaceMatch(matches.first, 'lion');
      final a = e.document.paragraph('a');
      expect(a.text, 'a lion and a cat');
      expect(a.content.marksOfChar(2), {Mark.bold});
      expect(a.content.marksOfChar(5), {Mark.bold});
      expect(
        e.selection,
        const DocSelection(
          base: DocPosition('a', 2),
          extent: DocPosition('a', 6),
        ),
      );
      expect(e.undo(), isTrue);
      expect(e.document.paragraph('a').text, 'a cat and a cat');
    });

    test('all matches: one undo step; caret after the last', () {
      e.replaceAllMatches(findText(e.document, 'cat'), 'lion');
      expect(e.document.paragraph('a').text, 'a lion and a lion');
      expect(e.document.paragraph('c1').text, 'lion lion');
      expect(e.document.paragraph('c2').text, 'dog');
      expect(e.selection, const DocSelection.collapsed(DocPosition('c1', 9)));
      expect(e.document.paragraph('a').content.marksOfChar(3), {Mark.bold});

      e.undo();
      expect(e.document.paragraph('a').text, 'a cat and a cat');
      expect(e.document.paragraph('c1').text, 'cat cat');
      expect(e.selection, const DocSelection.collapsed(DocPosition('z', 4)));
      e.redo();
      expect(e.document.paragraph('c1').text, 'lion lion');
    });

    test('replacing with nothing deletes the matches', () {
      e.replaceAllMatches(findText(e.document, 'cat '), '');
      expect(e.document.paragraph('c1').text, 'cat');
      expect(e.selection, const DocSelection.collapsed(DocPosition('c1', 0)));
    });

    test('a shorter replacement before the last match in its block', () {
      e.replaceAllMatches(findText(e.document, 'a'), 'AA');
      expect(e.document.paragraph('a').text, 'AA cAAt AAnd AA cAAt');
      expect(e.document.paragraph('c1').text, 'cAAt cAAt');
      // The last "a" is the one in "last".
      expect(e.document.paragraph('z').text, 'lAAst');
      expect(e.selection, const DocSelection.collapsed(DocPosition('z', 3)));
    });

    test('nothing to replace: no change, no undo step', () {
      e.replaceAllMatches(const [], 'x');
      expect(e.canUndo, isFalse);
    });
  });
}
