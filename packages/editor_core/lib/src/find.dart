/// Finding text in a document.
library;

import 'block.dart';
import 'document.dart';
import 'grapheme.dart';
import 'position.dart';
import 'text_boundaries.dart';

/// A place where a search matched: [start] to [end] in the text of the
/// paragraph [blockId] (at the top level or in a table cell). A match
/// never crosses from one paragraph to another.
final class TextMatch {
  const TextMatch(this.blockId, this.start, this.end);

  final String blockId;
  final int start;
  final int end;

  /// The match as a selection, from its start to its end.
  DocSelection get selection => DocSelection(
    base: DocPosition(blockId, start),
    extent: DocPosition(blockId, end),
  );

  @override
  bool operator ==(Object other) =>
      other is TextMatch &&
      other.blockId == blockId &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(blockId, start, end);

  @override
  String toString() => 'TextMatch($blockId:$start-$end)';
}

/// Every place [query] appears in [document], in document order (table
/// cells row by row). Matches don't overlap: after one, the search goes on
/// from its end.
///
/// Without [matchCase], upper and lower case are the same. With
/// [wholeWord], a match must not have a letter, digit or `_` right before
/// or after it. A match never starts or ends inside a character (an emoji
/// sequence, a letter with an accent). An empty query matches nothing.
List<TextMatch> findText(
  Document document,
  String query, {
  bool matchCase = false,
  bool wholeWord = false,
}) {
  if (query.isEmpty) return const [];
  final needle = matchCase ? query : foldCase(query);
  final matches = <TextMatch>[];
  for (final block in document.leaves) {
    if (block is! ParagraphBlock) continue;
    final text = block.content.text;
    final haystack = matchCase ? text : foldCase(text);
    var from = 0;
    while (true) {
      final start = haystack.indexOf(needle, from);
      if (start < 0) break;
      final end = start + needle.length;
      if (isCharBoundary(text, start) &&
          isCharBoundary(text, end) &&
          (!wholeWord || _isWholeWord(text, start, end))) {
        matches.add(TextMatch(block.id, start, end));
        from = end;
      } else {
        from = start + 1;
      }
    }
  }
  return matches;
}

/// [text] in lower case, keeping its length so that offsets in it are
/// offsets in [text]: a character whose lower case is longer or shorter
/// (such as "İ") stays as it is.
String foldCase(String text) {
  final out = StringBuffer();
  for (final rune in text.runes) {
    final char = String.fromCharCode(rune);
    final lower = char.toLowerCase();
    out.write(lower.length == char.length ? lower : char);
  }
  return out.toString();
}

bool _isWholeWord(String text, int start, int end) =>
    (start == 0 || !isWordCharBefore(text, start)) &&
    (end == text.length || !isWordCharAfter(text, end));
