/// Character-boundary helpers that never split a surrogate pair, so emoji
/// and other characters outside the Basic Multilingual Plane are moved over
/// and deleted as a whole.
///
/// Grapheme clusters made of several code points (flags, emoji with skin
/// tones or ZWJ sequences, letters with combining accents) are not handled
/// here yet. The Flutter layer can later supply exact boundaries from the
/// text layout engine.
library;

int previousCharBoundary(String text, int offset) {
  if (offset <= 0) return 0;
  if (offset >= 2 &&
      _isLowSurrogate(text.codeUnitAt(offset - 1)) &&
      _isHighSurrogate(text.codeUnitAt(offset - 2))) {
    return offset - 2;
  }
  return offset - 1;
}

int nextCharBoundary(String text, int offset) {
  if (offset >= text.length) return text.length;
  if (offset + 1 < text.length &&
      _isHighSurrogate(text.codeUnitAt(offset)) &&
      _isLowSurrogate(text.codeUnitAt(offset + 1))) {
    return offset + 2;
  }
  return offset + 1;
}

/// Moves [offset] off the middle of a surrogate pair, toward the start.
int snapToCharBoundary(String text, int offset) {
  if (offset > 0 &&
      offset < text.length &&
      _isLowSurrogate(text.codeUnitAt(offset)) &&
      _isHighSurrogate(text.codeUnitAt(offset - 1))) {
    return offset - 1;
  }
  return offset;
}

final _wordChar = RegExp(r'[\p{L}\p{N}\p{M}_]', unicode: true);

/// Whether the character at code unit [i] (either half of a surrogate
/// pair counts as the whole character) is part of a word.
bool _isWordAt(String text, int i) {
  var start = i;
  if (_isLowSurrogate(text.codeUnitAt(i)) &&
      i > 0 &&
      _isHighSurrogate(text.codeUnitAt(i - 1))) {
    start = i - 1;
  }
  return _wordChar.hasMatch(
    text.substring(start, nextCharBoundary(text, start)),
  );
}

/// Where moving one word back from [offset] lands: past any spaces and
/// punctuation, then to the start of the word before them.
int previousWordBoundary(String text, int offset) {
  var i = offset.clamp(0, text.length);
  while (i > 0 && !_isWordAt(text, i - 1)) {
    i--;
  }
  while (i > 0 && _isWordAt(text, i - 1)) {
    i--;
  }
  return i;
}

/// Where moving one word forward from [offset] lands: past any spaces and
/// punctuation, then to the end of the word after them.
int nextWordBoundary(String text, int offset) {
  var i = offset.clamp(0, text.length);
  while (i < text.length && !_isWordAt(text, i)) {
    i++;
  }
  while (i < text.length && _isWordAt(text, i)) {
    i++;
  }
  return i;
}

bool _isHighSurrogate(int c) => c >= 0xD800 && c <= 0xDBFF;
bool _isLowSurrogate(int c) => c >= 0xDC00 && c <= 0xDFFF;
