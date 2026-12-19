import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

const h1 = BlockFormat(BlockType.heading1);
const bullet = BlockFormat(BlockType.bulletList);
const numbered = BlockFormat(BlockType.numberedList);
const quote = BlockFormat(BlockType.quote);
const code = BlockFormat(BlockType.codeBlock);
BlockFormat bulletAt(int i) => BlockFormat(BlockType.bulletList, i);

DocSelection caret(String id, int offset) =>
    DocSelection.collapsed(DocPosition(id, offset));

/// Lines like `'h1:Title'`, `'bulletList[1]:item'` or `'plain text'`.
Editor editorWith(List<String> lines, {DocSelection? selection}) => Editor(
  document: Document([
    for (var i = 0; i < lines.length; i++) _block('p$i', lines[i]),
  ]),
  selection: selection,
);

ParagraphBlock _block(String id, String line) {
  final match = RegExp(r'^(\w+)(?:\[(\d)\])?:(.*)$').firstMatch(line);
  if (match == null) return ParagraphBlock(id: id, text: line);
  final type = BlockType.values.byName(
    match[1] == 'h1' ? 'heading1' : match[1]!,
  );
  return ParagraphBlock(
    id: id,
    text: match[3],
    format: BlockFormat(type, int.parse(match[2] ?? '0')),
  );
}

List<BlockFormat> formats(Editor e) => [
  for (final b in e.document.blocks) (b as ParagraphBlock).format,
];

String html(Editor e) => serializeHtml(e.document).trim();

void main() {
  group('setBlockType', () {
    test('applies to every selected block, and toggles off', () {
      final e = editorWith(
        ['a', 'b', 'c'],
        selection: const DocSelection(
          base: DocPosition('p0', 0),
          extent: DocPosition('p1', 1),
        ),
      );
      e.setBlockType(BlockType.bulletList);
      expect(formats(e), [bullet, bullet, BlockFormat.paragraph]);
      expect(e.isBlockTypeActive(BlockType.bulletList), isTrue);
      e.setBlockType(BlockType.bulletList);
      expect(formats(e), everyElement(BlockFormat.paragraph));
    });

    test('switching list type keeps nesting; leaving a list resets it', () {
      final e = editorWith(['bulletList[2]:x'], selection: caret('p0', 0));
      e.setBlockType(BlockType.numberedList);
      expect(formats(e), [const BlockFormat(BlockType.numberedList, 2)]);
      e.setBlockType(BlockType.quote);
      expect(formats(e), [quote]);
    });

    test('is one undo step', () {
      final e = editorWith(['a', 'b']);
      e.selectAll();
      e.setBlockType(BlockType.heading1);
      e.undo();
      expect(formats(e), everyElement(BlockFormat.paragraph));
    });
  });

  group('indent / outdent', () {
    test('changes list nesting within bounds', () {
      final e = editorWith(['bulletList:a'], selection: caret('p0', 0));
      expect(e.indent(), isTrue);
      expect(formats(e), [bulletAt(1)]);
      expect(e.outdent(), isTrue);
      expect(e.outdent(), isTrue); // already 0: still a list, nothing to do
      expect(formats(e), [bullet]);
      for (var i = 0; i < 10; i++) {
        e.indent();
      }
      expect(formats(e), [bulletAt(BlockFormat.maxIndent)]);
    });

    test('returns false outside lists so Tab can do something else', () {
      final e = editorWith(['a']);
      expect(e.indent(), isFalse);
      expect(e.canUndo, isFalse);
    });
  });

  group('Enter', () {
    test('in a list item creates another item of the same kind', () {
      final e = editorWith(['bulletList[1]:ab'], selection: caret('p0', 1));
      e.insertNewline();
      expect(formats(e), [bulletAt(1), bulletAt(1)]);
      expect(e.document.toPlainText(), 'a\nb');
    });

    test('in an empty nested item outdents; at top level leaves the list', () {
      final e = editorWith(['bulletList[1]:'], selection: caret('p0', 0));
      e.insertNewline();
      expect(formats(e), [bullet]);
      e.insertNewline();
      expect(formats(e), [BlockFormat.paragraph]);
      expect(e.document.length, 1);
    });

    test('in an empty quote or code line leaves it', () {
      for (final line in ['quote:', 'codeBlock:']) {
        final e = editorWith([line], selection: caret('p0', 0));
        e.insertNewline();
        expect(formats(e), [BlockFormat.paragraph], reason: line);
      }
    });

    test('at the end of a heading continues with a paragraph', () {
      final e = editorWith(['h1:Title'], selection: caret('p0', 5));
      e.insertNewline();
      expect(formats(e), [h1, BlockFormat.paragraph]);
    });

    test('in the middle of a heading keeps both halves headings', () {
      final e = editorWith(['h1:Title'], selection: caret('p0', 2));
      e.insertNewline();
      expect(formats(e), [h1, h1]);
    });
  });

  group('Backspace at block start', () {
    test('outdents a nested item, then turns it into a paragraph', () {
      final e = editorWith(['a', 'bulletList[1]:b'], selection: caret('p1', 0));
      e.deleteBackward();
      expect(formats(e)[1], bullet);
      e.deleteBackward();
      expect(formats(e)[1], BlockFormat.paragraph);
      e.deleteBackward();
      expect(e.document.toPlainText(), 'ab');
    });

    test('a heading becomes a paragraph before merging', () {
      final e = editorWith(['a', 'h1:b'], selection: caret('p1', 0));
      e.deleteBackward();
      expect(formats(e), [BlockFormat.paragraph, BlockFormat.paragraph]);
      expect(e.document.length, 2);
    });

    test('merge keeps the previous block\'s format; undo restores both', () {
      final e = editorWith(['h1:Title', 'more'], selection: caret('p1', 0));
      final before = e.document;
      e.deleteBackward();
      expect(formats(e), [h1]);
      expect(e.document.toPlainText(), 'Titlemore');
      e.undo();
      expect(e.document, before);
    });
  });

  test('cross-block delete and undo restore formats exactly', () {
    final e = editorWith(
      ['h1:Title', 'bulletList:one', 'quote:q'],
      selection: const DocSelection(
        base: DocPosition('p0', 2),
        extent: DocPosition('p2', 1),
      ),
    );
    final before = e.document;
    e.deleteSelection();
    expect(formats(e), [h1]);
    e.undo();
    expect(e.document, before);
  });

  group('markdown shortcuts', () {
    final cases = {
      '# ': h1,
      '## ': const BlockFormat(BlockType.heading2),
      '### ': const BlockFormat(BlockType.heading3),
      '- ': bullet,
      '* ': bullet,
      '1. ': numbered,
      '> ': quote,
      '``` ': code,
    };
    for (final MapEntry(key: prefix, value: format) in cases.entries) {
      test('"$prefix" → $format', () {
        final e = editorWith(['']);
        for (final ch in prefix.split('')) {
          e.insertText(ch);
        }
        expect(formats(e), [format]);
        expect(e.document.toPlainText(), '');
        e.insertText('x');
        expect(e.document.toPlainText(), 'x');
      });
    }

    test('undo brings the typed prefix back', () {
      final e = editorWith(['']);
      e.insertText('#');
      e.insertText(' ');
      e.undo();
      expect(formats(e), [BlockFormat.paragraph]);
      expect(e.document.toPlainText(), '# ');
    });

    test('only at the start of a plain paragraph', () {
      final e = editorWith(['ab'], selection: caret('p0', 2));
      e.insertText('-');
      e.insertText(' ');
      expect(e.document.toPlainText(), 'ab- ');
      final q = editorWith(['quote:'], selection: caret('p0', 0));
      q.insertText('-');
      q.insertText(' ');
      expect(formats(q), [quote]);
    });

    test('can be turned off', () {
      final e = Editor(markdownShortcuts: false);
      e.insertText('#');
      e.insertText(' ');
      expect(e.document.toPlainText(), '# ');
    });
  });

  group('listOrdinals', () {
    test('counts per level, restarts after interruptions', () {
      final e = editorWith([
        'numberedList:a', // 1
        'numberedList[1]:a1', // 1
        'numberedList[1]:a2', // 2
        'numberedList:b', // 2 (nested items don't interrupt)
        'numberedList[1]:b1', // 1 (new sub-list)
        'bulletList:x',
        'numberedList:c', // 1 (bullet at same level restarts)
        'paragraph',
        'numberedList:d', // 1
      ]);
      expect(listOrdinals(e.document.blocks), [
        1, 1, 2, 2, 1, null, 1, null, 1, //
      ]);
    });
  });

  group('HTML', () {
    test('headings, quotes and code blocks', () {
      final e = editorWith([
        'h1:Title',
        'heading2:Sub',
        'quote:one',
        'quote:two',
        'codeBlock:a < b',
        'codeBlock:',
        'codeBlock:  c',
        'end',
      ]);
      expect(
        html(e),
        '<h1>Title</h1>\n'
        '<h2>Sub</h2>\n'
        '<blockquote><p>one</p><p>two</p></blockquote>\n'
        '<pre><code>a &lt; b\n\n  c</code></pre>\n'
        '<p>end</p>',
      );
      expect(serializeHtml(parseHtml(html(e))).trim(), html(e));
    });

    test('flat list items become properly nested lists', () {
      final e = editorWith([
        'bulletList:a',
        'bulletList[1]:a1',
        'numberedList[2]:deep',
        'bulletList:b',
        'numberedList:one',
        'after',
      ]);
      expect(
        html(e),
        '<ul><li>a<ul><li>a1<ol><li>deep</li></ol></li></ul></li>'
        '<li>b</li></ul>\n'
        '<ol><li>one</li></ol>\n'
        '<p>after</p>',
      );
      final parsed = parseHtml(html(e));
      expect([
        for (final b in parsed.blocks) (b as ParagraphBlock).format,
      ], formats(e));
    });

    test('skipped nesting levels still produce valid HTML', () {
      final e = editorWith(['bulletList[2]:deep']);
      expect(
        html(e),
        '<ul><li><ul><li><ul><li>deep</li></ul></li></ul></li></ul>',
      );
    });

    test('parses lists from other editors', () {
      final doc = parseHtml(
        '<h4>Small heading</h4>'
        '<ol><li><p>first</p></li><li>second<ul><li>nested</li></ul></li></ol>'
        '<blockquote><p>q1</p><p>q2</p></blockquote>',
      );
      expect(
        [
          for (final b in doc.blocks)
            '${(b as ParagraphBlock).format} ${b.text}',
        ],
        [
          'heading3 Small heading',
          'numberedList first',
          'numberedList second',
          'bulletList[1] nested',
          'quote q1',
          'quote q2',
        ],
      );
    });

    test('load HTML replaces the document, formats included', () {
      final e = editorWith(['old']);
      e.selectAll();
      e.insertContent(parseHtml('<h1>New</h1><ul><li>x</li></ul>').blocks);
      expect(html(e), '<h1>New</h1>\n<ul><li>x</li></ul>');
      e.undo();
      expect(html(e), '<p>old</p>');
    });
  });
}
