/// Word-boundary helpers. Character boundaries (whole emoji, flags,
/// accented letters) are in `grapheme.dart`.
library;

import 'grapheme.dart';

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

/// Whether the character just before [offset] is part of a word (a
/// letter, digit, mark or `_`).
bool isWordCharBefore(String text, int offset) =>
    offset > 0 && offset <= text.length && _isWordAt(text, offset - 1);

/// Whether the character at [offset] is part of a word.
bool isWordCharAfter(String text, int offset) =>
    offset >= 0 && offset < text.length && _isWordAt(text, offset);

bool _isHighSurrogate(int c) => c >= 0xD800 && c <= 0xDBFF;
bool _isLowSurrogate(int c) => c >= 0xDC00 && c <= 0xDFFF;
