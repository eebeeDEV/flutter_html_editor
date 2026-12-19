import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

InlineText t(String s) => InlineText.plain(s);

Document doc(List<String> lines) => Document([
  for (var i = 0; i < lines.length; i++)
    ParagraphBlock(id: 'p$i', text: lines[i]),
]);

void main() {
  group('operations apply', () {
    test('InsertText', () {
      final d = InsertText('p0', 2, t('XY')).apply(doc(['abcd']));
      expect(d.toPlainText(), 'abXYcd');
    });

    test('DeleteText', () {
      final d = DeleteText('p0', 1, t('bc')).apply(doc(['abcd']));
      expect(d.toPlainText(), 'ad');
    });

    test('DeleteText refuses to delete text that is not there', () {
      expect(
        () => DeleteText('p0', 1, t('zz')).apply(doc(['abcd'])),
        throwsStateError,
      );
    });

    test('SplitBlock', () {
      final d = SplitBlock(
        'p0',
        2,
        'new',
        BlockFormat.paragraph,
      ).apply(doc(['abcd', 'next']));
      expect(d.blocks.map((b) => b.id), ['p0', 'new', 'p1']);
      expect(d.toPlainText(), 'ab\ncd\nnext');
    });

    test('MergeBlocks', () {
      final d = MergeBlocks(
        'p0',
        'p1',
        2,
        BlockFormat.paragraph,
      ).apply(doc(['ab', 'cd', 'ef']));
      expect(d.blocks.map((b) => b.id), ['p0', 'p2']);
      expect(d.toPlainText(), 'abcd\nef');
    });

    test('MergeBlocks checks the recorded source format', () {
      expect(
        () => MergeBlocks(
          'p0',
          'p1',
          2,
          const BlockFormat(BlockType.quote),
        ).apply(doc(['ab', 'cd'])),
        throwsStateError,
      );
    });

    test('SetBlockFormat and its inverse', () {
      const h1 = BlockFormat(BlockType.heading1);
      final op = SetBlockFormat('p0', BlockFormat.paragraph, h1);
      final d = op.apply(doc(['a']));
      expect(d.paragraph('p0').format, h1);
      expect(op.inverse.apply(d), doc(['a']));
      expect(() => op.apply(d), throwsStateError);
    });

    test('MergeBlocks requires adjacent blocks', () {
      expect(
        () => MergeBlocks(
          'p0',
          'p2',
          2,
          BlockFormat.paragraph,
        ).apply(doc(['ab', 'cd', 'ef'])),
        throwsStateError,
      );
    });

    test('InsertBlock and RemoveBlock', () {
      final block = ParagraphBlock(id: 'x', text: 'mid');
      final d = InsertBlock(1, block).apply(doc(['a', 'b']));
      expect(d.toPlainText(), 'a\nmid\nb');
      expect(RemoveBlock(1, block).apply(d), doc(['a', 'b']));
    });

    test('offsets outside the block throw', () {
      expect(
        () => InsertText('p0', 9, t('x')).apply(doc(['ab'])),
        throwsStateError,
      );
      expect(
        () =>
            SplitBlock('p0', -1, 'n', BlockFormat.paragraph).apply(doc(['ab'])),
        throwsStateError,
      );
    });
  });

  group('inverse restores the original document', () {
    final original = doc(['hello', 'world', '']);
    final cases = <Operation>[
      InsertText('p0', 5, t(' there')),
      DeleteText('p1', 0, t('wor')),
      SplitBlock('p0', 2, 'n1', BlockFormat.paragraph),
      SplitBlock('p2', 0, 'n2', BlockFormat.paragraph),
      MergeBlocks('p0', 'p1', 5, BlockFormat.paragraph),
      InsertBlock(3, ParagraphBlock(id: 'z', text: 'end')),
      RemoveBlock(1, ParagraphBlock(id: 'p1', text: 'world')),
    ];
    for (final op in cases) {
      test('$op', () {
        final changed = op.apply(original);
        expect(changed, isNot(original));
        expect(op.inverse.apply(changed), original);
        expect(op.inverse.inverse.toString(), op.toString());
      });
    }
  });
}
