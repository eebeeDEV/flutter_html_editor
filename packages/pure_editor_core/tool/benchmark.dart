// Timings for long documents: `dart run tool/benchmark.dart` in
// packages/pure_editor_core.
import 'package:pure_editor_core/pure_editor_core.dart';

/// A document of [paragraphs] paragraphs (about 40 words each, some bold
/// and linked), with a 5x4 table every 100 paragraphs.
Document longDocument(int paragraphs) {
  var id = 0;
  String next() => 'n${id++}';
  const sentence =
      'The quick brown fox jumps over the lazy dog while the editor keeps '
      'every paragraph, mark and table in its own immutable block. ';
  return Document([
    for (var i = 0; i < paragraphs; i++) ...[
      ParagraphBlock(
        id: next(),
        content: InlineText([
          TextRun(sentence * 2),
          TextRun('bold words', {Mark.bold}),
          TextRun(' and a '),
          TextRun('link', {const Mark.link('https://example.com')}),
        ]),
      ),
      if (i % 100 == 99)
        TableBlock(
          id: next(),
          rows: [
            for (var r = 0; r < 5; r++)
              [
                for (var c = 0; c < 4; c++)
                  TableBlockCell.text(next(), next(), InlineText.plain('cell')),
              ],
          ],
        ),
    ],
  ]);
}

/// Microseconds per run of [body], over [runs] runs.
double time(int runs, void Function() body) {
  body(); // Warm up.
  final watch = Stopwatch()..start();
  for (var i = 0; i < runs; i++) {
    body();
  }
  return watch.elapsedMicroseconds / runs;
}

String ms(double micros) => '${(micros / 1000).toStringAsFixed(2)} ms';

void main() {
  for (final size in [500, 2000, 10000]) {
    final document = longDocument(size);
    final html = serializeHtml(document);
    print(
      '--- $size paragraphs, ${document.length} blocks, '
      '${(html.length / 1024).round()} KB of HTML',
    );

    // Typing in the middle: one character per keystroke.
    final middle = document.blocks[document.length ~/ 2];
    final editor = Editor(
      document: document,
      selection: DocSelection.collapsed(DocPosition(middle.id, 10)),
    );
    print('type a character   ${ms(time(200, () => editor.insertText('x')))}');
    print('Enter              ${ms(time(50, editor.insertNewline))}');
    print('Backspace          ${ms(time(200, editor.deleteBackward))}');
    print('move right         ${ms(time(200, editor.moveRight))}');
    print('undo               ${ms(time(50, editor.undo))}');
    print('select all         ${ms(time(20, editor.selectAll))}');
    print(
      'bold over all      ${ms(time(5, () => editor.toggleMark(Mark.bold)))}',
    );
    print(
      'undo the bold      ${ms(time(5, () {
            editor.undo();
            editor.redo();
          }) / 2)}',
    );
    final foxes = findText(editor.document, 'fox');
    print(
      'replace all ${foxes.length} "fox" '
      '${ms(time(3, () {
            editor.replaceAllMatches(foxes, 'cat');
            editor.undo();
          }) / 2)}',
    );
    print('parse HTML         ${ms(time(3, () => parseHtml(html)))}');
    print(
      'write HTML         ${ms(time(3, () => serializeHtml(editor.document)))}',
    );
    print(
      'plain text         ${ms(time(3, () => editor.document.toPlainText()))}',
    );
    print(
      'find "fox"         '
      '${ms(time(3, () => findText(editor.document, 'fox')))}',
    );
  }
}
