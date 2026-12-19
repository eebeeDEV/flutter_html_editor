import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// How blocks and marks look on screen. Pass a custom instance to
/// `PureEditor` to change heading sizes, link colour, code font, etc.
@immutable
class PureEditorStyles {
  const PureEditorStyles({
    this.linkColor = const Color(0xFF1A73E8),
    this.codeBackground = const Color(0x1A808080),
    this.codeFontFamily = 'Menlo',
    this.codeFontFallback = const [
      'Consolas',
      'Roboto Mono',
      'Courier New',
      'monospace',
    ],
    this.headingScales = const [2.0, 1.6, 1.3],
    this.quoteBorderColor = const Color(0x66808080),
    this.quoteTextColor = const Color(0xFF5F6368),
    this.captionTextColor = const Color(0xFF5F6368),
    this.captionScale = 0.875,
    this.codeBlockBackground = const Color(0x14808080),
    this.listIndent = 24,
    this.listMarkerWidth = 28,
    this.tableBorderColor = const Color(0x55808080),
    this.tableHeaderBackground = const Color(0x14808080),
    this.tableCellPadding = const EdgeInsets.symmetric(
      horizontal: 8,
      vertical: 6,
    ),
    this.checkboxColor = const Color(0xFF80868B),
    this.checkedColor = const Color(0xFF1A73E8),
    this.checkedItemStyle = const TextStyle(
      color: Color(0xFF80868B),
      decoration: TextDecoration.lineThrough,
    ),
    this.dividerColor = const Color(0x55808080),
    this.dividerThickness = 1,
    this.scriptScale = 0.75,
    this.superscriptRise = 0.35,
    this.subscriptDrop = 0.2,
  });

  /// Font size multipliers for heading 1, 2, 3.
  final List<double> headingScales;
  final Color quoteBorderColor;
  final Color quoteTextColor;

  /// Image captions: their colour, and their size relative to body text.
  final Color captionTextColor;
  final double captionScale;
  final Color codeBlockBackground;

  /// Extra left inset per list nesting level.
  final double listIndent;

  /// Width of the bullet/number column.
  final double listMarkerWidth;

  /// Lines between table cells and around the table.
  final Color tableBorderColor;

  /// Behind a table's header row.
  final Color tableHeaderBackground;

  /// Space between a cell's border and its text.
  final EdgeInsets tableCellPadding;

  /// A checklist item's box: its border unticked, its fill ticked.
  final Color checkboxColor;
  final Color checkedColor;

  /// Added to a ticked checklist item's text (by default greyed and
  /// struck through); null to draw it like an unticked one.
  final TextStyle? checkedItemStyle;

  /// A horizontal line's colour and thickness.
  final Color dividerColor;
  final double dividerThickness;

  /// Superscript and subscript text: its size relative to the text around
  /// it, and how far it is raised or lowered, as a fraction of that
  /// text's size.
  final double scriptScale;
  final double superscriptRise;
  final double subscriptDrop;

  final Color linkColor;
  final Color codeBackground;
  final String codeFontFamily;
  final List<String> codeFontFallback;

  /// The style a run with [marks] adds on top of the paragraph's style.
  TextStyle styleFor(Set<Mark> marks) {
    FontWeight? weight;
    FontStyle? fontStyle;
    final decorations = <TextDecoration>[];
    Color? color;
    String? family;
    List<String>? fallback;
    Color? background;
    double? size;

    for (final mark in marks) {
      switch (mark.type) {
        case MarkType.bold:
          weight = FontWeight.w700;
        case MarkType.italic:
          fontStyle = FontStyle.italic;
        case MarkType.underline:
          decorations.add(TextDecoration.underline);
        case MarkType.strikethrough:
          decorations.add(TextDecoration.lineThrough);
        case MarkType.code:
          family = codeFontFamily;
          fallback = codeFontFallback;
          background = codeBackground;
        case MarkType.link:
          color = linkColor;
          decorations.add(TextDecoration.underline);
        case MarkType.fontFamily:
          // Inline code keeps its monospace font.
          if (!marks.contains(Mark.code)) family = mark.fontFamily;
        case MarkType.fontSize:
          size = mark.fontSize;
        case MarkType.textColor || MarkType.highlight:
          break; // Below: they win over link and code colours.
        case MarkType.superscript || MarkType.subscript:
          break; // Sized and placed by buildSpan and scriptRuns.
      }
    }
    for (final mark in marks) {
      if (mark.type == MarkType.textColor) {
        color = Color(0xFF000000 | mark.rgb!);
      } else if (mark.type == MarkType.highlight) {
        background = Color(0xFF000000 | mark.rgb!);
      }
    }
    return TextStyle(
      fontWeight: weight,
      fontStyle: fontStyle,
      decoration: decorations.isEmpty
          ? null
          : TextDecoration.combine(decorations),
      decorationColor: color,
      color: color,
      fontFamily: family,
      fontFamilyFallback: fallback,
      backgroundColor: background,
      fontSize: size,
    );
  }

  /// The text style of a block of [type], built on the editor's [base].
  TextStyle blockStyle(BlockType type, TextStyle base) {
    final size = base.fontSize ?? 14;
    return switch (type) {
      BlockType.heading1 => base.copyWith(
        fontSize: size * headingScales[0],
        fontWeight: FontWeight.w700,
        height: 1.25,
      ),
      BlockType.heading2 => base.copyWith(
        fontSize: size * headingScales[1],
        fontWeight: FontWeight.w700,
        height: 1.25,
      ),
      BlockType.heading3 => base.copyWith(
        fontSize: size * headingScales[2],
        fontWeight: FontWeight.w600,
        height: 1.3,
      ),
      BlockType.quote => base.copyWith(color: quoteTextColor),
      BlockType.caption => base.copyWith(
        color: captionTextColor,
        fontSize: size * captionScale,
      ),
      BlockType.codeBlock => base.copyWith(
        fontFamily: codeFontFamily,
        fontFamilyFallback: codeFontFallback,
        fontSize: size * 0.9,
      ),
      _ => base,
    };
  }

  /// The bullet or number shown before a list item.
  String listMarker(BlockType type, int indent, int? ordinal) {
    if (type == BlockType.bulletList) {
      const bullets = ['•', '◦', '▪'];
      return bullets[indent % bullets.length];
    }
    final n = ordinal ?? 1;
    return switch (indent % 3) {
      0 => '$n.',
      1 => '${_alpha(n)}.',
      _ => '${_roman(n)}.',
    };
  }

  /// The span to lay out for [content] in [base] style. Superscript and
  /// subscript runs are smaller and invisible: the paragraph paints them
  /// raised or lowered on top (see [scriptRuns]).
  TextSpan buildSpan(InlineText content, TextStyle base) => TextSpan(
    style: base,
    children: [
      for (final run in content.runs)
        TextSpan(
          text: run.text,
          style: run.marks.isEmpty
              ? null
              : _isScript(run.marks)
              ? _scriptStyle(run.marks, base).copyWith(
                  color: const Color(0x00000000),
                  decorationColor: const Color(0x00000000),
                )
              : styleFor(run.marks),
        ),
    ],
  );

  static bool _isScript(Set<Mark> marks) => marks.any(
    (m) => m.type == MarkType.superscript || m.type == MarkType.subscript,
  );

  /// A script run's style: its marks' style, smaller.
  TextStyle _scriptStyle(Set<Mark> marks, TextStyle base) {
    final style = styleFor(marks);
    final size = style.fontSize ?? base.fontSize ?? 14;
    return style.copyWith(fontSize: size * scriptScale);
  }

  /// The superscript and subscript runs of [content], to paint over their
  /// invisible place in the layout: their range, their visible style
  /// (complete, on [base]) and how far to move them down (negative: up).
  List<ScriptRun> scriptRuns(InlineText content, TextStyle base) {
    final runs = <ScriptRun>[];
    var offset = 0;
    for (final run in content.runs) {
      final start = offset;
      offset += run.text.length;
      if (!_isScript(run.marks)) continue;
      final size = styleFor(run.marks).fontSize ?? base.fontSize ?? 14;
      final up = run.marks.any((m) => m.type == MarkType.superscript);
      runs.add(
        ScriptRun(
          start: start,
          end: offset,
          style: base.merge(_scriptStyle(run.marks, base)),
          shift: up ? -superscriptRise * size : subscriptDrop * size,
        ),
      );
    }
    return runs;
  }

  @override
  bool operator ==(Object other) =>
      other is PureEditorStyles &&
      other.linkColor == linkColor &&
      other.codeBackground == codeBackground &&
      other.codeFontFamily == codeFontFamily &&
      _listEquals(other.codeFontFallback, codeFontFallback) &&
      _doublesEqual(other.headingScales, headingScales) &&
      other.quoteBorderColor == quoteBorderColor &&
      other.quoteTextColor == quoteTextColor &&
      other.captionTextColor == captionTextColor &&
      other.captionScale == captionScale &&
      other.codeBlockBackground == codeBlockBackground &&
      other.listIndent == listIndent &&
      other.listMarkerWidth == listMarkerWidth &&
      other.tableBorderColor == tableBorderColor &&
      other.tableHeaderBackground == tableHeaderBackground &&
      other.tableCellPadding == tableCellPadding &&
      other.checkboxColor == checkboxColor &&
      other.checkedColor == checkedColor &&
      other.checkedItemStyle == checkedItemStyle &&
      other.dividerColor == dividerColor &&
      other.dividerThickness == dividerThickness &&
      other.scriptScale == scriptScale &&
      other.superscriptRise == superscriptRise &&
      other.subscriptDrop == subscriptDrop;

  @override
  int get hashCode => Object.hashAll([
    linkColor,
    codeBackground,
    codeFontFamily,
    Object.hashAll(codeFontFallback),
    Object.hashAll(headingScales),
    quoteBorderColor,
    quoteTextColor,
    captionTextColor,
    captionScale,
    codeBlockBackground,
    listIndent,
    listMarkerWidth,
    tableBorderColor,
    tableHeaderBackground,
    tableCellPadding,
    checkboxColor,
    checkedColor,
    checkedItemStyle,
    dividerColor,
    dividerThickness,
    scriptScale,
    superscriptRise,
    subscriptDrop,
  ]);
}

/// A superscript or subscript run to paint: the text from [start] to
/// [end], in [style], moved down by [shift] (up when negative).
@immutable
class ScriptRun {
  const ScriptRun({
    required this.start,
    required this.end,
    required this.style,
    required this.shift,
  });

  final int start;
  final int end;
  final TextStyle style;
  final double shift;

  @override
  bool operator ==(Object other) =>
      other is ScriptRun &&
      other.start == start &&
      other.end == end &&
      other.style == style &&
      other.shift == shift;

  @override
  int get hashCode => Object.hash(start, end, style, shift);
}

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _doublesEqual(List<double> a, List<double> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// 1 → a, 26 → z, 27 → aa.
String _alpha(int n) {
  var out = '';
  for (var x = n; x > 0; x = (x - 1) ~/ 26) {
    out = String.fromCharCode(0x61 + (x - 1) % 26) + out;
  }
  return out;
}

String _roman(int n) {
  const values = [1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1];
  const symbols = [
    'm',
    'cm',
    'd',
    'cd',
    'c',
    'xc',
    'l',
    'xl',
    'x',
    'ix',
    'v',
    'iv',
    'i',
  ];
  final out = StringBuffer();
  var rest = n;
  for (var i = 0; i < values.length; i++) {
    while (rest >= values[i]) {
      out.write(symbols[i]);
      rest -= values[i];
    }
  }
  return out.toString();
}
