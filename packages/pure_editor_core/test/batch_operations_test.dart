import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

/// Paragraphs p0..p[n-1], with a 2x2 table (cells c00..c11, paragraphs
/// t00..t11) after p1.
Document sample([int n = 4]) => Document([
  for (var i = 0; i < n; i++) ...[
    ParagraphBlock(id: 'p$i', text: 'para $i'),
    if (i == 1)
      TableBlock(
        id: 't',
        rows: [
          for (var r = 0; r < 2; r++)
            [
              for (var c = 0; c < 2; c++)
                TableBlockCell(
                  id: 'c$r$c',
                  blocks: [ParagraphBlock(id: 't$r$c', text: 'cell $r$c')],
                ),
            ],
        ],
      ),
  ],
]);

void main() {
  test('applyOperations gives what applying one by one gives', () {
    final doc = sample();
    final ops = <Operation>[
      const InsertText('p0', 0, InlineText.empty),
      InsertText('p0', 4, InlineText.plain('!')),
      InsertText('t01', 0, InlineText.plain('>')),
      DeleteText('p0', 0, InlineText.plain('p')),
      SetBlockFormat(
        'p3',
        BlockFormat.paragraph,
        const BlockFormat(BlockType.heading2),
      ),
      InsertText('t10', 4, InlineText.plain('X', {Mark.bold})),
      // A structural step in between.
      SplitBlock('p2', 2, 'p2b', BlockFormat.paragraph),
      InsertText('p2b', 0, InlineText.plain('<')),
    ];
    final batched = applyOperations(doc, ops);
    final oneByOne = ops.fold(doc, (d, op) => op.apply(d));
    expect(batched.blocks, oneByOne.blocks);
    expect(batched.blockById('t01'), oneByOne.blockById('t01'));
    expect(batched.leaves.map((b) => b.id), oneByOne.leaves.map((b) => b.id));
    expect(serializeHtml(batched), serializeHtml(oneByOne));
  });

  test('after batched edits, lookups find the new blocks', () {
    final doc = sample();
    final after = applyOperations(doc, [
      InsertText('p0', 0, InlineText.plain('A')),
      InsertText('t11', 0, InlineText.plain('B')),
    ]);
    expect(after.paragraph('p0').text, 'Apara 0');
    expect(after.paragraph('t11').text, 'Bcell 11');
    expect(
      after.leaves.firstWhere((b) => b.id == 't11'),
      after.blockById('t11'),
    );
    expect(after.leafIndexOf('t11'), doc.leafIndexOf('t11'));
    expect(after.cellOf('t11')!.id, 'c11');
    expect(after.indexOf('t11'), 2);
    // The original is untouched.
    expect(doc.paragraph('p0').text, 'para 0');
  });

  test('a wrong step still fails, naming it', () {
    expect(
      () => applyOperations(sample(), [
        DeleteText('p0', 0, InlineText.plain('nope')),
      ]),
      throwsStateError,
    );
  });

  test('bold over a long document is one undo step, in cells too', () {
    final doc = sample(300);
    final e = Editor(document: doc);
    e.selectAll();
    e.toggleMark(Mark.bold);
    final bold = e.document;
    expect(bold.paragraph('p299').content.runs.single.marks, {Mark.bold});
    expect(bold.paragraph('t10').content.runs.single.marks, {Mark.bold});
    e.undo();
    expect(e.document.blocks, doc.blocks);
    e.redo();
    expect(e.document.blocks, bold.blocks);
  });

  test('replace all across paragraphs and cells, then undo', () {
    final doc = sample(50);
    final e = Editor(document: doc);
    final matches = findText(e.document, 'a');
    e.replaceAllMatches(matches, 'AA');
    expect(e.document.paragraph('p7').text, 'pAArAA 7');
    expect(e.document.paragraph('t00').text, 'cell 00');
    e.undo();
    expect(e.document.blocks, doc.blocks);
  });
}
