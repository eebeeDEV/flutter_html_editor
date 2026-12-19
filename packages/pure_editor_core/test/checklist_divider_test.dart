import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

DocSelection caret(String id, int offset) =>
    DocSelection.collapsed(DocPosition(id, offset));

ParagraphBlock item(String id, String text, {bool checked = false}) =>
    ParagraphBlock(
      id: id,
      text: text,
      format: BlockFormat(
        BlockType.checkList,
        0,
        BlockAlignment.start,
        checked,
      ),
    );

Editor editorWith(List<Block> blocks, DocSelection selection) =>
    Editor(document: Document(blocks), selection: selection);

void type(Editor e, String text) {
  for (final ch in text.split('')) {
    e.insertText(ch);
  }
}

/// Text blocks as their text ("[x] " / "[ ] " before checklist items),
/// lines as "---".
String shape(Editor e) => e.document.blocks
    .map(
      (b) => switch (b) {
        ParagraphBlock(type: BlockType.checkList) =>
          '${b.checked ? '[x]' : '[ ]'} ${b.text}',
        ParagraphBlock() => b.text,
        DividerBlock() => '---',
        ImageBlock() => '[img]',
        TableBlock() => '<table>',
      },
    )
    .join(' | ');

void main() {
  group('checklist format', () {
    test('only checklist items can be ticked', () {
      const ticked = BlockFormat(
        BlockType.checkList,
        1,
        BlockAlignment.start,
        true,
      );
      expect(ticked.copyWith(type: BlockType.bulletList).checked, isFalse);
      expect(ticked.copyWith(indent: 2).checked, isTrue);
      expect(BlockType.checkList.isList, isTrue);
      expect(ticked, isNot(ticked.copyWith(checked: false)));
    });

    test('setBlockType makes and unmakes a checklist, keeping nesting', () {
      final e = editorWith([
        ParagraphBlock(
          id: 'a',
          text: 'one',
          format: const BlockFormat(BlockType.bulletList, 1),
        ),
      ], caret('a', 0));
      e.setBlockType(BlockType.checkList);
      final block = e.document.paragraph('a');
      expect(
        (block.type, block.indent, block.checked),
        (BlockType.checkList, 1, false),
      );
      e.toggleChecked();
      e.setBlockType(BlockType.checkList);
      expect(e.document.paragraph('a').format, BlockFormat.paragraph);
    });
  });

  group('editing checklists', () {
    test('Enter after a ticked item starts an unticked one', () {
      final e = editorWith([item('a', 'done', checked: true)], caret('a', 4));
      e.insertNewline();
      type(e, 'next');
      expect(shape(e), '[x] done | [ ] next');
    });

    test('Enter in an empty item leaves the list', () {
      final e = editorWith([item('a', 'one'), item('b', '')], caret('b', 0));
      e.insertNewline();
      expect(e.document.paragraph('b').format, BlockFormat.paragraph);
    });

    test('toggleChecked ticks one item, or all selected ones', () {
      final e = editorWith([
        item('a', 'one'),
        item('b', 'two', checked: true),
        ParagraphBlock(id: 'c', text: 'plain'),
      ], caret('a', 0));
      expect(e.toggleChecked('a'), isTrue);
      expect(shape(e), '[x] one | [x] two | plain');
      // Both ticked: unticks both.
      e.setSelection(
        DocSelection(
          base: const DocPosition('a', 0),
          extent: const DocPosition('c', 2),
        ),
      );
      e.toggleChecked();
      expect(shape(e), '[ ] one | [ ] two | plain');
      // Mixed: ticks the rest.
      e.toggleChecked('b');
      e.toggleChecked();
      expect(shape(e), '[x] one | [x] two | plain');
      e.undo();
      expect(shape(e), '[ ] one | [x] two | plain');
      // Nothing to tick.
      e.setSelection(caret('c', 0));
      expect(e.toggleChecked(), isFalse);
    });

    test('typing "[] ", "[x] " or "- [ ] " starts an item', () {
      for (final (typed, expected) in [
        ('[] task', '[ ] task'),
        ('[ ] task', '[ ] task'),
        ('[x] task', '[x] task'),
        ('- [ ] task', '[ ] task'),
      ]) {
        final e = editorWith([ParagraphBlock(id: 'a')], caret('a', 0));
        type(e, typed);
        expect(shape(e), expected, reason: typed);
      }
      // Undo brings the typed text back.
      final e = editorWith([ParagraphBlock(id: 'a')], caret('a', 0));
      type(e, '[] ');
      e.undo();
      expect(shape(e), '[] ');
    });
  });

  group('horizontal lines', () {
    test('insertDivider splits the text; the caret goes after it', () {
      final e = editorWith([
        ParagraphBlock(id: 'a', text: 'onetwo'),
      ], caret('a', 3));
      e.insertDivider();
      expect(shape(e), 'one | --- | two');
      expect(e.selection.extent.offset, 0);
      expect(
        e.document.blockById(e.selection.extent.blockId),
        isA<ParagraphBlock>(),
      );
    });

    test('"---" then Enter makes a line; undo restores the text', () {
      final e = editorWith([
        ParagraphBlock(id: 'a', text: 'above'),
        ParagraphBlock(id: 'b'),
      ], caret('b', 0));
      type(e, '---');
      expect(e.document.blocks.whereType<DividerBlock>(), isEmpty);
      e.insertNewline();
      expect(e.document.blocks[1], isA<DividerBlock>());
      expect(shape(e), 'above | --- | ');
      expect(e.selection, caret('b', 0));
      type(e, 'below');
      expect(shape(e), 'above | --- | below');
      e.undo();
      e.undo();
      expect(shape(e), 'above | ---');
      expect(e.document.blocks.whereType<DividerBlock>(), isEmpty);
      // Not after other text, nor with the caret elsewhere in the line.
      final f = editorWith([ParagraphBlock(id: 'a', text: 'x')], caret('a', 1));
      type(f, '---');
      f.insertNewline();
      expect(shape(f), 'x--- | ');
      final g = editorWith([
        ParagraphBlock(id: 'a', text: '---'),
      ], caret('a', 1));
      g.insertNewline();
      expect(g.document.blocks.whereType<DividerBlock>(), isEmpty);
    });

    test('the caret steps over a line; Backspace selects then removes it', () {
      final e = editorWith([
        ParagraphBlock(id: 'a', text: 'ab'),
        const DividerBlock(id: 'hr'),
        ParagraphBlock(id: 'b', text: 'cd'),
      ], caret('b', 0));
      e.moveLeft();
      expect(e.selection, caret('hr', 1));
      e.moveLeft();
      expect(e.selection, caret('hr', 0));
      e.moveLeft();
      expect(e.selection, caret('a', 2));
      e.setSelection(caret('b', 0));
      e.deleteBackward();
      expect(e.selection.isCollapsed, isFalse);
      e.deleteBackward();
      // As with a picture: the line becomes an empty line, then goes.
      expect(shape(e), 'ab |  | cd');
      e.deleteBackward();
      expect(shape(e), 'ab | cd');
    });

    test('copying and pasting a line keeps it', () {
      final e = editorWith([
        ParagraphBlock(id: 'a', text: 'x'),
        const DividerBlock(id: 'hr'),
        ParagraphBlock(id: 'b', text: 'y'),
      ], caret('b', 1));
      e.insertContent(parseHtml('<p>1</p><hr><p>2</p>').blocks);
      expect(shape(e), 'x | --- | y1 | --- | 2');
    });
  });

  group('HTML', () {
    test('writes checklists and lines, and reads them back', () {
      final doc = Document([
        item('a', 'done', checked: true),
        ParagraphBlock(
          id: 'b',
          text: 'nested',
          format: const BlockFormat(BlockType.checkList, 1),
        ),
        const DividerBlock(id: 'hr'),
      ]);
      final html = serializeHtml(doc);
      expect(
        html,
        '<ul data-type="taskList" style="list-style-type: none">'
        '<li data-type="taskItem" data-checked="true">'
        '<input type="checkbox" disabled checked> done'
        '<ul data-type="taskList" style="list-style-type: none">'
        '<li data-type="taskItem" data-checked="false">'
        '<input type="checkbox" disabled> nested</li></ul></li></ul>\n'
        '<hr>\n',
      );
      expect(serializeHtml(parseHtml(html)), html);
    });

    test('reads TipTap, GitHub and Quill checklists', () {
      String read(String html) => parseHtml(html).blocks
          .map(
            (b) => b is ParagraphBlock
                ? '${b.type.name}${b.checked ? '+' : ''} ${b.text}'
                : '$b',
          )
          .join(' | ');
      expect(
        read(
          '<ul data-type="taskList"><li data-type="taskItem" '
          'data-checked="true"><label><input type="checkbox" checked>'
          '</label><div><p>a</p></div></li></ul>',
        ),
        'checkList+ a',
      );
      expect(
        read(
          '<ul class="contains-task-list"><li class="task-list-item">'
          '<input type="checkbox" disabled> b</li></ul>',
        ),
        'checkList b',
      );
      expect(read('<ul data-checked="true"><li>c</li></ul>'), 'checkList+ c');
      expect(
        read('<ul><li><input type="checkbox"> d</li><li>e</li></ul>'),
        'checkList d | bulletList e',
      );
      // A checkbox after text doesn't count.
      expect(
        read('<ul><li>f <input type="checkbox" checked></li></ul>'),
        'bulletList f',
      );
    });
  });

  group('Markdown', () {
    test('reads and writes task lists and lines', () {
      const md = '- [ ] todo\n- [x] done\n  - [x] nested\n\nText\n\n---\n';
      final doc = parseMarkdown(md);
      expect(doc.blocks.whereType<DividerBlock>(), hasLength(1));
      final items = doc.blocks.whereType<ParagraphBlock>().toList();
      expect(
        [for (final b in items) (b.type, b.indent, b.checked)],
        [
          (BlockType.checkList, 0, false),
          (BlockType.checkList, 0, true),
          (BlockType.checkList, 1, true),
          (BlockType.paragraph, 0, false),
        ],
      );
      expect(serializeMarkdown(doc), md);
    });

    test('"[ ]" in a bullet item is escaped, not a task', () {
      final doc = Document([
        ParagraphBlock(
          id: 'a',
          text: '[ ] not a task',
          format: const BlockFormat(BlockType.bulletList),
        ),
      ]);
      final md = serializeMarkdown(doc);
      expect(md, '- \\[ \\] not a task\n');
      expect(parseMarkdown(md).blocks.single, isA<ParagraphBlock>());
      expect(
        (parseMarkdown(md).blocks.single as ParagraphBlock).type,
        BlockType.bulletList,
      );
    });

    test('an empty task item stays', () {
      final doc = parseMarkdown('- [ ]\n- [x] b\n');
      expect(doc.blocks, hasLength(2));
      expect((doc.blocks.first as ParagraphBlock).type, BlockType.checkList);
    });
  });
}
