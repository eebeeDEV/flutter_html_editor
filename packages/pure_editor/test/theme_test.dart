import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pure_editor/pure_editor.dart';

const light = TextStyle(color: Color(0xFF1D1B20), fontSize: 16);
const dark = TextStyle(color: Color(0xFFE6E0E9), fontSize: 16);
const styles = PureEditorStyles();

void main() {
  test('links are lighter on a dark background', () {
    expect(
      styles.styleFor({const Mark.link('x')}, light).color,
      const Color(0xFF1A73E8),
    );
    expect(
      styles.styleFor({const Mark.link('x')}, dark).color,
      const Color(0xFF8AB4F8),
    );
    const own = PureEditorStyles(linkColor: Color(0xFF00FF00));
    expect(
      own.styleFor({const Mark.link('x')}, dark).color,
      const Color(0xFF00FF00),
    );
  });

  test('highlighted text stays readable', () {
    const yellow = Mark.highlight(0xFFF59D);
    // Dark theme: light text on yellow becomes black.
    expect(styles.styleFor({yellow}, dark).color, const Color(0xFF000000));
    // Light theme: the text colour already reads.
    expect(styles.styleFor({yellow}, light).color, isNull);
    // A chosen text colour is kept.
    expect(
      styles.styleFor({yellow, const Mark.textColor(0xFF0000)}, dark).color,
      const Color(0xFFFF0000),
    );
    // Inline code keeps the text colour.
    expect(styles.styleFor({Mark.code}, light).color, isNull);
  });

  test('quotes, captions and ticked items fade the text colour', () {
    for (final base in [light, dark]) {
      for (final type in [BlockType.quote, BlockType.caption]) {
        final color = styles.blockStyle(type, base).color!;
        expect(color.toARGB32() & 0xFFFFFF, base.color!.toARGB32() & 0xFFFFFF);
        expect(color.a, lessThan(1));
      }
      final checked = styles.checkedStyleOn(base);
      expect(checked.decoration, TextDecoration.lineThrough);
      expect(checked.color!.a, lessThan(1));
    }
    expect(styles.checkedColorOn(dark), const Color(0xFF8AB4F8));
    const own = PureEditorStyles(quoteTextColor: Color(0xFF123456));
    expect(
      own.blockStyle(BlockType.quote, dark).color,
      const Color(0xFF123456),
    );
  });
}
