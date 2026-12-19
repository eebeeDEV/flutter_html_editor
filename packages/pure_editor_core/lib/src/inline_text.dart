import 'dart:math' as math;

/// The kinds of inline formatting. A run of text carries at most one mark of
/// each type.
enum MarkType {
  bold,
  italic,
  underline,
  strikethrough,

  /// Raised, smaller text (x²). A run is never both superscript and
  /// subscript.
  superscript,

  /// Lowered, smaller text (H₂O).
  subscript,
  code,
  link,
  fontFamily,
  fontSize,
  textColor,
  highlight,
}

/// Inline formatting applied to a run of text.
///
/// Most marks are on/off ([bold], [italic], ...). [Mark.link],
/// [Mark.fontFamily], [Mark.fontSize], [Mark.textColor] and [Mark.highlight]
/// carry a value; a run can have only one of each type, so applying another
/// font or colour replaces the previous one.
final class Mark {
  const Mark._(this.type) : value = null;

  /// A hyperlink. [href] should already be sanitized (see `sanitizeHref`).
  const Mark.link(String href) : type = MarkType.link, value = href;

  /// A font family name, e.g. "Georgia". Should be sanitized (see
  /// `sanitizeFontFamily`).
  const Mark.fontFamily(String family)
    : type = MarkType.fontFamily,
      value = family;

  /// Font size in logical pixels (CSS `px`).
  const Mark.fontSize(double size) : type = MarkType.fontSize, value = size;

  /// Text colour as 0xRRGGBB (always opaque).
  const Mark.textColor(int rgb)
    : type = MarkType.textColor,
      value = rgb & 0xFFFFFF;

  /// Background (highlight) colour behind the text as 0xRRGGBB.
  const Mark.highlight(int rgb)
    : type = MarkType.highlight,
      value = rgb & 0xFFFFFF;

  static const bold = Mark._(MarkType.bold);
  static const italic = Mark._(MarkType.italic);
  static const underline = Mark._(MarkType.underline);
  static const strikethrough = Mark._(MarkType.strikethrough);
  static const code = Mark._(MarkType.code);
  static const superscript = Mark._(MarkType.superscript);
  static const subscript = Mark._(MarkType.subscript);

  final MarkType type;

  /// The link target, font family, font size or colour; null for on/off
  /// marks.
  final Object? value;

  /// Link target, only for [MarkType.link].
  String? get href => type == MarkType.link ? value as String : null;

  /// Only for [MarkType.fontFamily].
  String? get fontFamily =>
      type == MarkType.fontFamily ? value as String : null;

  /// Only for [MarkType.fontSize].
  double? get fontSize => type == MarkType.fontSize ? value as double : null;

  /// The colour as 0xRRGGBB, only for [MarkType.textColor] and
  /// [MarkType.highlight].
  int? get rgb => type == MarkType.textColor || type == MarkType.highlight
      ? value as int
      : null;

  @override
  bool operator ==(Object other) =>
      other is Mark && other.type == type && other.value == value;

  @override
  int get hashCode => Object.hash(type, value);

  @override
  String toString() => value == null ? type.name : '${type.name}($value)';
}

/// A piece of text with one set of marks.
final class TextRun {
  TextRun(this.text, [Set<Mark> marks = const {}])
    : marks = Set.unmodifiable(marks);

  final String text;
  final Set<Mark> marks;

  @override
  bool operator ==(Object other) =>
      other is TextRun && other.text == text && marksEqual(other.marks, marks);

  @override
  int get hashCode => Object.hash(text, Object.hashAllUnordered(marks));

  @override
  String toString() => marks.isEmpty ? '"$text"' : '"$text"${marks.toList()}';
}

/// Immutable formatted text: a list of [TextRun]s.
///
/// Always normalized: no empty runs, and neighbouring runs never have the
/// same marks (they are merged). So two [InlineText]s with the same text and
/// formatting are always `==`. Offsets are UTF-16 code units, like [String].
final class InlineText {
  const InlineText._(this.runs, this.text);

  static const empty = InlineText._([], '');

  factory InlineText(Iterable<TextRun> runs) {
    final out = <TextRun>[];
    for (final run in runs) {
      if (run.text.isEmpty) continue;
      if (out.isNotEmpty && marksEqual(out.last.marks, run.marks)) {
        out[out.length - 1] = TextRun(out.last.text + run.text, run.marks);
      } else {
        out.add(run);
      }
    }
    if (out.isEmpty) return empty;
    return InlineText._(List.unmodifiable(out), out.map((r) => r.text).join());
  }

  factory InlineText.plain(String text, [Set<Mark> marks = const {}]) =>
      InlineText([TextRun(text, marks)]);

  final List<TextRun> runs;

  /// The text without formatting.
  final String text;

  int get length => text.length;
  bool get isEmpty => text.isEmpty;
  bool get isNotEmpty => text.isNotEmpty;

  /// The part between [start] and [end], formatting included.
  InlineText slice(int start, [int? end]) {
    end ??= length;
    RangeError.checkValidRange(start, end, length);
    if (start == 0 && end == length) return this;
    final out = <TextRun>[];
    var pos = 0;
    for (final run in runs) {
      final runStart = pos;
      final runEnd = pos + run.text.length;
      pos = runEnd;
      final s = math.max(start, runStart);
      final e = math.min(end, runEnd);
      if (s < e) {
        out.add(
          TextRun(run.text.substring(s - runStart, e - runStart), run.marks),
        );
      }
      if (runEnd >= end) break;
    }
    return InlineText(out);
  }

  InlineText operator +(InlineText other) =>
      InlineText([...runs, ...other.runs]);

  InlineText replaceRange(int start, int end, InlineText replacement) =>
      slice(0, start) + replacement + slice(end);

  /// Marks of the character at [index] (`0 <= index < length`).
  Set<Mark> marksOfChar(int index) {
    RangeError.checkValueInInterval(index, 0, length - 1, 'index');
    var pos = 0;
    for (final run in runs) {
      pos += run.text.length;
      if (index < pos) return run.marks;
    }
    throw StateError('unreachable');
  }

  /// Marks that text typed at [offset] continues: those of the character
  /// before it, or of the first character at offset 0.
  Set<Mark> marksAt(int offset) {
    if (isEmpty) return const {};
    return marksOfChar(math.min(math.max(offset - 1, 0), length - 1));
  }

  /// Applies [change] to the marks of every run between [start] and [end].
  InlineText mapMarks(
    int start,
    int end,
    Set<Mark> Function(Set<Mark> marks) change,
  ) => replaceRange(
    start,
    end,
    InlineText([
      for (final run in slice(start, end).runs)
        TextRun(run.text, change(run.marks)),
    ]),
  );

  /// Adds [mark], replacing any mark of the same type (e.g. another link).
  InlineText addMark(int start, int end, Mark mark) => mapMarks(
    start,
    end,
    (marks) => {...marks.where((m) => m.type != mark.type), mark},
  );

  InlineText removeMark(int start, int end, MarkType type) => mapMarks(
    start,
    end,
    (marks) => marks.where((m) => m.type != type).toSet(),
  );

  @override
  bool operator ==(Object other) {
    if (other is! InlineText || other.runs.length != runs.length) return false;
    for (var i = 0; i < runs.length; i++) {
      if (other.runs[i] != runs[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(runs);

  @override
  String toString() => runs.join(' + ');
}

bool marksEqual(Set<Mark> a, Set<Mark> b) =>
    a.length == b.length && a.containsAll(b);
