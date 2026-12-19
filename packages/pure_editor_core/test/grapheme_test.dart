import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

/// The text cut into characters by walking [nextCharBoundary] forward.
List<String> forward(String text) {
  final out = <String>[];
  var i = 0;
  while (i < text.length) {
    final next = nextCharBoundary(text, i);
    out.add(text.substring(i, next));
    i = next;
  }
  return out;
}

/// The same, walking [previousCharBoundary] back from the end.
List<String> backward(String text) {
  final out = <String>[];
  var i = text.length;
  while (i > 0) {
    final previous = previousCharBoundary(text, i);
    out.insert(0, text.substring(previous, i));
    i = previous;
  }
  return out;
}

void expectChars(String text, List<String> chars) {
  expect(forward(text), chars, reason: 'forward');
  expect(backward(text), chars, reason: 'backward');
  expect(chars.join(), text);
}

const flagNl = '\u{1F1F3}\u{1F1F1}';
const flagBe = '\u{1F1E7}\u{1F1EA}';
const thumbsMedium = '\u{1F44D}\u{1F3FD}';
const womanTechnologist = '\u{1F469}\u200D\u{1F4BB}';
const family = '\u{1F468}\u200D\u{1F469}\u200D\u{1F467}\u200D\u{1F466}';
const rainbowFlag = '\u{1F3F3}\uFE0F\u200D\u{1F308}';
const keycapOne = '1\uFE0F\u20E3';
const eAcute = 'e\u0301';
const scotland =
    '\u{1F3F4}\u{E0067}\u{E0062}\u{E0073}\u{E0063}\u{E0074}\u{E007F}';

void main() {
  group('characters', () {
    test('plain text and surrogate pairs', () {
      expectChars('ab', ['a', 'b']);
      expectChars('a😀b', ['a', '😀', 'b']);
      expectChars('', []);
    });

    test('flags are pairs of regional indicators', () {
      expectChars(flagNl, [flagNl]);
      expectChars('$flagNl$flagBe', [flagNl, flagBe]);
      // An odd one out stands alone.
      expectChars('$flagNl\u{1F1EA}', [flagNl, '\u{1F1EA}']);
      expectChars('x$flagBe${flagNl}y', ['x', flagBe, flagNl, 'y']);
    });

    test('emoji with skin tones, ZWJ sequences, keycaps and tags', () {
      expectChars('a${thumbsMedium}b', ['a', thumbsMedium, 'b']);
      expectChars(womanTechnologist, [womanTechnologist]);
      expectChars('$family!', [family, '!']);
      expectChars(rainbowFlag, [rainbowFlag]);
      expectChars('$keycapOne#', [keycapOne, '#']);
      expectChars(scotland, [scotland]);
      expectChars('\u2764\uFE0F', ['\u2764\uFE0F']); // ❤️
    });

    test('a ZWJ only joins two pictographs', () {
      expectChars('a\u200Db', ['a\u200D', 'b']);
    });

    test('combining accents stay with their letter', () {
      expectChars('${eAcute}t$eAcute', [eAcute, 't', eAcute]);
      expectChars('a\u0308\u0304', ['a\u0308\u0304']);
      // Hindi: क + ि (a spacing vowel sign).
      expectChars('\u0915\u093F', ['\u0915\u093F']);
      // Thai: กำ (SARA AM is a spacing mark).
      expectChars('\u0E01\u0E33', ['\u0E01\u0E33']);
    });

    test('Hangul jamo make one syllable', () {
      // ᄒ ᅡ ᆫ (han), then the precomposed 글.
      expectChars('\u1112\u1161\u11AB\uAE00', ['\u1112\u1161\u11AB', '\uAE00']);
      // 한 (LV syllable 하 + T jamo ᆫ).
      expectChars('\uD558\u11AB', ['\uD558\u11AB']);
    });

    test('CR LF is one; other controls stand alone', () {
      expectChars('a\r\nb', ['a', '\r\n', 'b']);
      expectChars('\n\u0301', ['\n', '\u0301']);
      expectChars('\t\t', ['\t', '\t']);
    });

    test('snapping and boundaries inside a character', () {
      final text = 'x$family';
      expect(snapToCharBoundary(text, 4), 1);
      expect(isCharBoundary(text, 4), isFalse);
      expect(isCharBoundary(text, 1), isTrue);
      expect(nextCharBoundary(text, 4), text.length);
      expect(previousCharBoundary(text, 4), 1);
      expect(snapToCharBoundary(text, 99), text.length);
    });

    test('a long run of flags pairs from its start', () {
      final flags = List.filled(40, flagNl).join();
      final text = 'a$flags';
      expect(previousCharBoundary(text, text.length), text.length - 4);
      expect(backward(text).length, 41);
    });
  });

  group('editing', () {
    Editor editorWith(String text, int offset) => Editor(
      document: Document([ParagraphBlock(id: 'p', text: text)]),
      selection: DocSelection.collapsed(DocPosition('p', offset)),
    );
    String text(Editor e) => e.document.paragraph('p').text;
    int caret(Editor e) => e.selection.extent.offset;

    test('Backspace deletes a whole flag, family or accented letter', () {
      for (final char in [flagNl, family, thumbsMedium, eAcute, keycapOne]) {
        final e = editorWith('a${char}b', 1 + char.length);
        e.deleteBackward();
        expect(text(e), 'ab', reason: char);
        expect(caret(e), 1);
      }
    });

    test('Delete deletes a whole character', () {
      final e = editorWith('a${womanTechnologist}b', 1);
      e.deleteForward();
      expect(text(e), 'ab');
    });

    test('the arrow keys step over whole characters', () {
      final e = editorWith('a$flagNl${flagBe}b', 1);
      e.moveRight();
      expect(caret(e), 5);
      e.moveRight();
      expect(caret(e), 9);
      e.moveLeft(extend: true);
      expect(e.selection.base.offset, 9);
      expect(caret(e), 5);
    });

    test('a caret set inside a character moves to its start', () {
      final e = editorWith('a${family}b', 1);
      e.setSelection(DocSelection.collapsed(const DocPosition('p', 4)));
      expect(caret(e), 1);
    });
  });
}
