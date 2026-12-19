/// User-perceived characters (extended grapheme clusters, Unicode UAX #29),
/// so that a flag, an emoji with a skin tone or ZWJ sequence (👩‍💻), a
/// letter with combining accents (e + ◌́), a Hangul syllable built from
/// jamo or CR LF is one character to the caret, Backspace and Delete.
///
/// Offsets are UTF-16 code units, as everywhere in the editor.
///
/// Not handled (they break into smaller pieces, as before): Indic conjunct
/// sequences joined by a virama (rule GB9c). Extended_Pictographic is
/// approximated by ranges.
library;

part 'grapheme_data.dart';

// Property codes, as in grapheme_data.dart.
const _other = 0;
const _cr = 1;
const _lf = 2;
const _control = 3;
const _extend = 4;
const _zwj = 5;
const _regional = 6;
const _prepend = 7;
const _spacingMark = 8;
const _l = 9;
const _v = 10;
const _t = 11;
const _lv = 12;
const _lvt = 13;
const _pictographic = 14;

/// The grapheme break property of code point [cp].
int _property(int cp) {
  if (cp < 0x20) {
    return cp == 0x0D
        ? _cr
        : cp == 0x0A
        ? _lf
        : _control;
  }
  if (cp < 0x7F) return _other; // Printable ASCII, the common case.
  var low = 0;
  var high = _graphemeRanges.length ~/ 3 - 1;
  while (low <= high) {
    final mid = (low + high) >> 1;
    final i = mid * 3;
    if (cp < _graphemeRanges[i]) {
      high = mid - 1;
    } else if (cp > _graphemeRanges[i + 1]) {
      low = mid + 1;
    } else {
      return _graphemeRanges[i + 2];
    }
  }
  return _other;
}

/// The code point starting at code unit [i] and its length (1 or 2).
(int, int) _codePointAt(String text, int i) {
  final c = text.codeUnitAt(i);
  if (c >= 0xD800 && c <= 0xDBFF && i + 1 < text.length) {
    final d = text.codeUnitAt(i + 1);
    if (d >= 0xDC00 && d <= 0xDFFF) {
      return (0x10000 + ((c - 0xD800) << 10) + (d - 0xDC00), 2);
    }
  }
  return (c, 1);
}

/// The end of the character that starts at [start] (which must be the
/// start of one).
int _clusterEnd(String text, int start) {
  if (start >= text.length) return text.length;
  var (cp, size) = _codePointAt(text, start);
  var previous = _property(cp);
  var i = start + size;
  // For flags: how many regional indicators in a row so far.
  var regionalCount = previous == _regional ? 1 : 0;
  // For emoji ZWJ sequences: a pictograph, then extenders, then ZWJ.
  var pictographSeen = previous == _pictographic;
  while (i < text.length) {
    (cp, size) = _codePointAt(text, i);
    final next = _property(cp);
    if (!_joins(previous, next, regionalCount, pictographSeen)) break;
    if (next == _regional) regionalCount++;
    if (next == _pictographic) {
      pictographSeen = true;
    } else if (next != _extend && next != _zwj) {
      pictographSeen = false;
    }
    previous = next;
    i += size;
  }
  return i;
}

/// Whether there is no break between a code point with property [a] and
/// the next one with [b].
bool _joins(int a, int b, int regionalCount, bool pictographSeen) {
  if (a == _cr && b == _lf) return true; // GB3
  if (a == _cr || a == _lf || a == _control) return false; // GB4
  if (b == _cr || b == _lf || b == _control) return false; // GB5
  if (a == _l && (b == _l || b == _v || b == _lv || b == _lvt)) {
    return true; // GB6
  }
  if ((a == _lv || a == _v) && (b == _v || b == _t)) return true; // GB7
  if ((a == _lvt || a == _t) && b == _t) return true; // GB8
  if (b == _extend || b == _zwj) return true; // GB9
  if (b == _spacingMark) return true; // GB9a
  if (a == _prepend) return true; // GB9b
  if (a == _zwj && b == _pictographic && pictographSeen) return true; // GB11
  if (a == _regional && b == _regional) return regionalCount.isOdd; // GB12/13
  return false; // GB999
}

/// Whether [offset] lies between two characters (or at either end).
bool isCharBoundary(String text, int offset) {
  if (offset <= 0 || offset >= text.length) return true;
  return snapToCharBoundary(text, offset) == offset;
}

/// The start of the character before [offset] (0 at the start).
int previousCharBoundary(String text, int offset) {
  if (offset <= 0) return 0;
  final end = offset > text.length ? text.length : offset;
  return _clusterStartBefore(text, end);
}

/// The end of the character after [offset] (the text's length at the end).
/// [offset] inside a character counts from that character's start.
int nextCharBoundary(String text, int offset) {
  if (offset >= text.length) return text.length;
  final start = offset <= 0 ? 0 : snapToCharBoundary(text, offset);
  final end = _clusterEnd(text, start);
  return end > offset ? end : _clusterEnd(text, end);
}

/// Moves [offset] to the start of the character it is inside of, if any.
int snapToCharBoundary(String text, int offset) {
  if (offset <= 0) return 0;
  if (offset >= text.length) return text.length;
  // The start of the character holding the code unit at [offset].
  return _clusterStartBefore(text, offset + 1);
}

/// The start of the character that holds the code unit just before [end].
int _clusterStartBefore(String text, int end) {
  // Back up to a place that is surely the start of a character, then walk
  // forward. Breaks are certain before a code point that can't join what
  // comes before it, unless a run of flags or a ZWJ sequence reaches back.
  var start = end - 1;
  while (start > 0) {
    final (cp, _) = _codePointAt(text, start);
    final c = text.codeUnitAt(start);
    final isTrail = c >= 0xDC00 && c <= 0xDFFF;
    if (!isTrail && _startsSafely(_property(cp))) {
      final (before, _) = _codePointBefore(text, start);
      if (!_canBeJoinedFrom(_property(before))) break;
    }
    start--;
  }
  var boundary = start;
  while (true) {
    final next = _clusterEnd(text, boundary);
    if (next >= end) return boundary;
    boundary = next;
  }
}

/// A code point whose property never joins the one before it on its own
/// (only CR LF and Hangul do, and [_canBeJoinedFrom] rules those out).
bool _startsSafely(int p) =>
    p == _other ||
    p == _control ||
    p == _cr ||
    p == _prepend ||
    p == _l ||
    p == _lv ||
    p == _lvt;

/// Whether a code point with property [p] can be joined to the next one by
/// a rule that doesn't depend on that next one being an extender.
bool _canBeJoinedFrom(int p) => p == _prepend || p == _l || p == _cr;

(int, int) _codePointBefore(String text, int i) {
  final c = text.codeUnitAt(i - 1);
  if (c >= 0xDC00 && c <= 0xDFFF && i >= 2) {
    final h = text.codeUnitAt(i - 2);
    if (h >= 0xD800 && h <= 0xDBFF) {
      return (0x10000 + ((h - 0xD800) << 10) + (c - 0xDC00), 2);
    }
  }
  return (c, 1);
}
