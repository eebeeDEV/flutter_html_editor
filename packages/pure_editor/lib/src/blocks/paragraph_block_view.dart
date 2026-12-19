import 'dart:math' as math;

import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../editor_styles.dart';
import 'block_box.dart';

/// Renders one paragraph: formatted text, selection highlight, IME composing
/// underline and caret. Built directly on [TextPainter], so the editor
/// controls exactly what gets painted and can ask the layout where any
/// character or caret position is.
class ParagraphBlockView extends LeafRenderObjectWidget {
  const ParagraphBlockView({
    super.key,
    required this.content,
    required this.style,
    this.textAlign = TextAlign.left,
    this.styles = const PureEditorStyles(),
    required this.caretColor,
    required this.selectionColor,
    this.selection,
    this.selectsLineBreak = false,
    this.composing,
    this.caretOffset,
    this.showCaret = false,
    this.handleLinks = const [],
    this.findMatches = const [],
    this.findMatchColor = const Color(0x80FFD54F),
    this.placeholder,
    this.semantics,
  });

  final InlineText content;

  /// What screen readers are told about the paragraph; null leaves it out.
  final ParagraphSemantics? semantics;

  /// Base style for the paragraph; marks are applied on top via [styles].
  final TextStyle style;

  /// How the lines sit in the block's width.
  final TextAlign textAlign;
  final PureEditorStyles styles;
  final Color caretColor;
  final Color selectionColor;

  /// Selected range inside this block, if the selection touches it.
  final TextRange? selection;

  /// Whether the selection continues past the end of this block, so the
  /// line break is selected too (drawn as a small box after the text).
  final bool selectsLineBreak;

  /// Text the IME is still composing (underlined).
  final TextRange? composing;

  /// Caret position if the caret is in this block.
  final int? caretOffset;

  /// Blink phase: whether the caret is currently drawn.
  final bool showCaret;

  /// Touch selection handles anchored to this block (see
  /// [PureEditorBlockBox.handleLinks]).
  final List<LayerLink> handleLinks;

  /// Where a search matched in this block (drawn behind the text in
  /// [findMatchColor]).
  final List<TextRange> findMatches;
  final Color findMatchColor;

  /// Hint drawn while the block is empty (see `PureEditor.placeholder`).
  final TextSpan? placeholder;

  @override
  RenderParagraphBlock createRenderObject(BuildContext context) =>
      RenderParagraphBlock(
          span: styles.buildSpan(content, style),
          textAlign: textAlign,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          caretColor: caretColor,
          selectionColor: selectionColor,
          selection: selection,
          selectsLineBreak: selectsLineBreak,
          composing: composing,
          caretOffset: caretOffset,
          showCaret: showCaret,
          findMatches: findMatches,
          findMatchColor: findMatchColor,
          placeholder: placeholder,
        )
        ..handleLinks = handleLinks
        ..semantics = semantics
        ..scripts = styles.scriptRuns(content, style);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderParagraphBlock renderObject,
  ) {
    renderObject
      ..span = styles.buildSpan(content, style)
      ..textAlign = textAlign
      ..textDirection = Directionality.of(context)
      ..textScaler = MediaQuery.textScalerOf(context)
      ..caretColor = caretColor
      ..selectionColor = selectionColor
      ..selection = selection
      ..selectsLineBreak = selectsLineBreak
      ..composing = composing
      ..caretOffset = caretOffset
      ..showCaret = showCaret
      ..findMatches = findMatches
      ..findMatchColor = findMatchColor
      ..placeholder = placeholder
      ..handleLinks = handleLinks
      ..semantics = semantics
      ..scripts = styles.scriptRuns(content, style);
  }
}

/// The editor's side of a paragraph's screen reader actions, for the
/// paragraph [blockId].
abstract interface class ParagraphSemanticsActions {
  /// The screen reader activated the paragraph (a double tap): the editor
  /// takes focus with the caret in it.
  void activate(String blockId);
  void setSelection(String blockId, TextSelection selection);
  void moveCaret({
    required bool forward,
    required bool byWord,
    required bool extend,
  });
  void copy();
  void cut();
  void paste();
}

/// What screen readers are told about one paragraph: its text (from the
/// view), and the rest from here.
@immutable
class ParagraphSemantics {
  const ParagraphSemantics({
    required this.blockId,
    required this.actions,
    this.editable = true,
    this.focused = false,
    this.selection,
    this.headingLevel = 0,
    this.prefix,
    this.hint,
  });

  final String blockId;
  final ParagraphSemanticsActions actions;

  /// An editable text (else read-only text).
  final bool editable;

  /// Whether the editor has focus and the caret is in this paragraph.
  final bool focused;

  /// The selection in this paragraph's text, while it has the caret.
  final TextSelection? selection;

  /// 1–6 for headings, 0 for other paragraphs.
  final int headingLevel;

  /// Read before the text: a list item's bullet or number.
  final String? prefix;

  /// Read after the text, as a hint: the placeholder of an empty editor.
  final String? hint;

  @override
  bool operator ==(Object other) =>
      other is ParagraphSemantics &&
      other.blockId == blockId &&
      identical(other.actions, actions) &&
      other.editable == editable &&
      other.focused == focused &&
      other.selection == selection &&
      other.headingLevel == headingLevel &&
      other.prefix == prefix &&
      other.hint == hint;

  @override
  int get hashCode => Object.hash(
    blockId,
    actions,
    editable,
    focused,
    selection,
    headingLevel,
    prefix,
    hint,
  );
}

/// Room a picture the text flows around takes beside a paragraph, in the
/// paragraph's coordinates: lines starting above [height] leave [left]
/// and [right] free.
@immutable
class FloatExclusion {
  const FloatExclusion({required this.height, this.left = 0, this.right = 0});

  final double height;
  final double left;
  final double right;

  @override
  bool operator ==(Object other) =>
      other is FloatExclusion &&
      other.height == height &&
      other.left == left &&
      other.right == right;

  @override
  int get hashCode => Object.hash(height, left, right);

  @override
  String toString() => 'FloatExclusion($height, $left, $right)';
}

class RenderParagraphBlock extends RenderBox
    with PureEditorBlockBox, RelayoutWhenSystemFontsChangeMixin {
  RenderParagraphBlock({
    required TextSpan span,
    TextAlign textAlign = TextAlign.left,
    required TextDirection textDirection,
    required TextScaler textScaler,
    required this._caretColor,
    required this._selectionColor,
    this._selection,
    this._selectsLineBreak = false,
    this._composing,
    this._caretOffset,
    this._showCaret = false,
    this._findMatches = const [],
    this._findMatchColor = const Color(0x80FFD54F),
    TextSpan? placeholder,
  }) : _textLength = span.toPlainText(includeSemanticsLabels: false).length,
       _painter = TextPainter(
         text: span,
         textAlign: textAlign,
         textDirection: textDirection,
         textScaler: textScaler,
       ) {
    this.placeholder = placeholder;
  }

  /// The whole text, laid out in the room beside a picture when there is
  /// one ([exclusion]); only its lines above [_splitY] are drawn then.
  final TextPainter _painter;

  /// The text from [_split] on, at full width below the picture; empty
  /// when all of it fits beside the picture (or there is none).
  final TextPainter _below = TextPainter();
  static const double caretWidth = 2;

  /// Lines narrower than this beside a picture aren't worth it: the text
  /// starts below the picture instead.
  static const double minFlowWidth = 48;

  /// The first offset drawn by [_below], or the text length.
  int _split = 0;

  /// Where [_below]'s text starts.
  double _splitY = 0;

  /// Where [_painter]'s text starts: right of a picture on the left.
  double _shiftX = 0;

  bool get _hasBelow => _split < _textLength;
  bool _isBelow(int offset) => _hasBelow && offset >= _split;
  Offset get _belowOrigin => Offset(0, _splitY);
  Offset get _aboveOrigin => Offset(_shiftX, 0);

  FloatExclusion? _exclusion;

  /// Set by a floating picture's group (see `FloatGroup`) as it lays this
  /// paragraph out next to the picture.
  FloatExclusion? get exclusion => _exclusion;
  set exclusion(FloatExclusion? value) {
    if (value == _exclusion) return;
    _exclusion = value;
    markNeedsLayout();
  }

  // Moved under another parent (its block left or joined a picture's
  // group): that parent says where pictures are.
  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    if (_exclusion != null) {
      _exclusion = null;
      markNeedsLayout();
    }
  }

  // --- Properties that change layout -----------------------------------------

  int _textLength;

  TextSpan get span => _painter.text! as TextSpan;
  set span(TextSpan value) {
    switch (value.compareTo(span)) {
      case RenderComparison.identical:
        return;
      case RenderComparison.metadata:
        _painter.text = value;
      case RenderComparison.paint:
        _painter.text = value;
        markNeedsPaint();
      case RenderComparison.layout:
        _painter.text = value;
        _textLength = value.toPlainText(includeSemanticsLabels: false).length;
        markNeedsLayout();
    }
    markNeedsSemanticsUpdate();
  }

  // --- Superscript and subscript ---------------------------------------------

  List<ScriptRun> _scripts = const [];
  set scripts(List<ScriptRun> value) {
    if (listEquals(value, _scripts)) return;
    _scripts = value;
    markNeedsPaint();
  }

  /// Paints each script run where the layout left room for it, moved up
  /// or down: line by line, as the run may wrap.
  void _paintScripts(Canvas canvas, Offset offset) {
    final text = span.toPlainText(includeSemanticsLabels: false);
    final scaler = _painter.textScaler;
    for (final run in _scripts) {
      if (run.end > text.length) continue;
      final shift = scaler.scale(run.shift);
      var i = run.start;
      while (i < run.end) {
        // The characters of the run on the same line as the one at i.
        final first = _charBox(i);
        if (first == null) break;
        var lineEnd = _nextChar(text, i);
        var left = first.left;
        while (lineEnd < run.end) {
          final box = _charBox(lineEnd);
          if (box == null || (box.top - first.top).abs() > 1) break;
          left = math.min(left, box.left);
          lineEnd = _nextChar(text, lineEnd);
        }
        final painter = TextPainter(
          text: TextSpan(text: text.substring(i, lineEnd), style: run.style),
          textDirection: _painter.textDirection,
          textScaler: scaler,
        )..layout();
        painter.paint(canvas, offset + Offset(left, first.top + shift));
        painter.dispose();
        i = lineEnd;
      }
    }
  }

  Rect? _charBox(int index) {
    final boxes = _boxes(index, index + 1);
    return boxes.isEmpty ? null : boxes.first;
  }

  static int _nextChar(String text, int index) {
    final unit = text.codeUnitAt(index);
    final pair = unit >= 0xD800 && unit <= 0xDBFF && index + 1 < text.length;
    return index + (pair ? 2 : 1);
  }

  // --- Screen readers ---------------------------------------------------------

  ParagraphSemantics? _semantics;
  set semantics(ParagraphSemantics? value) {
    if (value == _semantics) return;
    _semantics = value;
    markNeedsSemanticsUpdate();
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    final semantics = _semantics;
    if (semantics == null) return;
    final text = span.toPlainText(includeSemanticsLabels: false);
    final prefix = semantics.prefix;
    config
      ..isSemanticBoundary = true
      ..textDirection = _painter.textDirection;
    // In a browser a heading can't also be the text area being edited.
    if (semantics.headingLevel > 0 &&
        !(kIsWeb && semantics.editable && semantics.focused)) {
      config
        ..isHeader = true
        ..headingLevel = semantics.headingLevel;
    }
    final hint = semantics.hint;
    if (hint != null && text.isEmpty) config.hint = hint;
    if (!semantics.editable) {
      // Read-only: plain text, read with its bullet or number.
      config.label = prefix == null ? text : '$prefix $text';
      return;
    }
    final id = semantics.blockId;
    final actions = semantics.actions;
    config
      ..isTextField = true
      ..isMultiline = true
      ..isReadOnly = false
      ..isEnabled = true
      ..isFocused = semantics.focused
      ..onTap = (() => actions.activate(id))
      // Browsers send this when their text area for the paragraph is
      // focused.
      ..onFocus = (() => actions.activate(id));
    if (kIsWeb && !semantics.focused) {
      // Browsers only get the text of the text area being edited: the
      // others are named by their text.
      config.label = prefix == null ? text : '$prefix $text';
    } else {
      config.value = text;
      if (prefix != null) config.label = prefix;
    }
    if (!semantics.focused) return;
    config.textSelection = semantics.selection;
    config.onSetSelection = (selection) => actions.setSelection(id, selection);
    config.onMoveCursorForwardByCharacter = (extend) =>
        actions.moveCaret(forward: true, byWord: false, extend: extend);
    config.onMoveCursorBackwardByCharacter = (extend) =>
        actions.moveCaret(forward: false, byWord: false, extend: extend);
    config.onMoveCursorForwardByWord = (extend) =>
        actions.moveCaret(forward: true, byWord: true, extend: extend);
    config.onMoveCursorBackwardByWord = (extend) =>
        actions.moveCaret(forward: false, byWord: true, extend: extend);
    config.onPaste = actions.paste;
    final selection = semantics.selection;
    if (selection != null && !selection.isCollapsed) {
      config
        ..onCopy = actions.copy
        ..onCut = actions.cut;
    }
  }

  set textAlign(TextAlign value) {
    if (value == _painter.textAlign) return;
    _painter.textAlign = value;
    markNeedsLayout();
  }

  set textDirection(TextDirection value) {
    if (value == _painter.textDirection) return;
    _painter.textDirection = value;
    markNeedsLayout();
  }

  set textScaler(TextScaler value) {
    if (value == _painter.textScaler) return;
    _painter.textScaler = value;
    markNeedsLayout();
  }

  // --- Properties that only change painting ----------------------------------

  Color _caretColor;
  set caretColor(Color value) =>
      _setPaint(_caretColor != value, () => _caretColor = value);

  Color _selectionColor;
  set selectionColor(Color value) =>
      _setPaint(_selectionColor != value, () => _selectionColor = value);

  TextRange? _selection;
  set selection(TextRange? value) =>
      _setPaint(_selection != value, () => _selection = value);

  List<TextRange> _findMatches;
  set findMatches(List<TextRange> value) =>
      _setPaint(!listEquals(_findMatches, value), () => _findMatches = value);

  Color _findMatchColor;
  set findMatchColor(Color value) =>
      _setPaint(_findMatchColor != value, () => _findMatchColor = value);

  bool _selectsLineBreak;
  set selectsLineBreak(bool value) =>
      _setPaint(_selectsLineBreak != value, () => _selectsLineBreak = value);

  TextRange? _composing;
  set composing(TextRange? value) =>
      _setPaint(_composing != value, () => _composing = value);

  int? _caretOffset;
  set caretOffset(int? value) =>
      _setPaint(_caretOffset != value, () => _caretOffset = value);

  bool _showCaret;
  set showCaret(bool value) =>
      _setPaint(_showCaret != value, () => _showCaret = value);

  void _setPaint(bool changed, VoidCallback assign) {
    if (!changed) return;
    assign();
    markNeedsPaint();
  }

  // --- Geometry queries used by the editor -----------------------------------

  /// Text offset closest to [localPosition].
  @override
  int offsetAt(Offset localPosition) {
    if (_hasBelow && localPosition.dy >= _splitY) {
      return _split +
          _below.getPositionForOffset(localPosition - _belowOrigin).offset;
    }
    final offset = _painter
        .getPositionForOffset(localPosition - _aboveOrigin)
        .offset;
    return _hasBelow ? math.min(offset, _split) : offset;
  }

  /// The rectangles covering offsets [start] to [end], in this box's
  /// coordinates, from whichever painter draws them.
  List<Rect> _boxes(int start, int end) {
    final rects = <Rect>[];
    final aboveEnd = _hasBelow ? math.min(end, _split) : end;
    if (start < aboveEnd) {
      for (final box in _painter.getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: aboveEnd),
      )) {
        rects.add(box.toRect().shift(_aboveOrigin));
      }
    }
    if (_hasBelow && end > _split) {
      for (final box in _below.getBoxesForSelection(
        TextSelection(
          baseOffset: math.max(start, _split) - _split,
          extentOffset: end - _split,
        ),
      )) {
        rects.add(box.toRect().shift(_belowOrigin));
      }
    }
    return rects;
  }

  /// Index of the character drawn under [localPosition], or null when the
  /// point is not on any character (past the end of a line, in padding).
  /// Unlike [offsetAt], which gives the caret position nearest to a point,
  /// this is for "what did the user click on", e.g. a link.
  @override
  int? characterAt(Offset localPosition) {
    if (_textLength == 0) return null;
    final below = _hasBelow && localPosition.dy >= _splitY;
    final position = below
        ? TextPosition(
            offset:
                _split +
                _below
                    .getPositionForOffset(localPosition - _belowOrigin)
                    .offset,
          )
        : _painter.getPositionForOffset(localPosition - _aboveOrigin);
    final candidates = [
      if (position.affinity == TextAffinity.upstream) position.offset - 1,
      position.offset,
      position.offset - 1,
    ];
    for (final index in candidates) {
      if (index < 0 || index >= _textLength) continue;
      // Include a surrogate pair's second half so emoji have a box.
      final end = (index + 2).clamp(0, _textLength);
      final boxes = _boxes(index, index + 1);
      final pairBoxes = boxes.isEmpty ? _boxes(index, end) : boxes;
      for (final box in pairBoxes) {
        if (box.inflate(1).contains(localPosition)) return index;
      }
    }
    return null;
  }

  /// The word (or run of spaces/punctuation) at [offset], using the text
  /// engine's Unicode word rules. At the end of the text, the last word.
  @override
  TextRange wordAt(int offset) {
    if (_textLength == 0) return const TextRange.collapsed(0);
    final clamped = offset.clamp(0, _textLength - 1);
    return _painter.getWordBoundary(TextPosition(offset: clamped));
  }

  @override
  TextRange lineAt(int offset) {
    if (_textLength == 0) return const TextRange.collapsed(0);
    final clamped = offset.clamp(0, _textLength);
    var line = _isBelow(clamped)
        ? _below.getLineBoundary(TextPosition(offset: clamped - _split))
        : _painter.getLineBoundary(TextPosition(offset: clamped));
    if (_isBelow(clamped)) {
      line = TextRange(start: line.start + _split, end: line.end + _split);
    }
    var end = line.end;
    // A line that wraps ends where the next one starts; the caret there
    // would show on the next line, so stop before the space it wraps at.
    if (end < _textLength && end > line.start) {
      final before = _painter.plainText.codeUnitAt(end - 1);
      if (before == 0x20 || before == 0x09) end--;
    }
    return TextRange(start: line.start, end: end);
  }

  /// Caret rectangle for [offset], in this box's coordinates.
  @override
  Rect caretRect(int offset) {
    final clamped = offset.clamp(0, _textLength);
    final below = _isBelow(clamped);
    final painter = below ? _below : _painter;
    final origin = below ? _belowOrigin : _aboveOrigin;
    final position = TextPosition(offset: below ? clamped - _split : clamped);
    final topLeft = painter.getOffsetForCaret(position, Rect.zero) + origin;
    final height = painter.getFullHeightForCaret(position, Rect.zero);
    final right = below || _exclusion == null
        ? size.width
        : size.width - _exclusion!.right;
    return Rect.fromLTWH(
      math.min(topLeft.dx, math.max(0, right - caretWidth)),
      topLeft.dy,
      caretWidth,
      height > 0 ? height : _painter.preferredLineHeight,
    );
  }

  // --- Layout ----------------------------------------------------------------

  Size _layoutText(BoxConstraints constraints) {
    final width = constraints.maxWidth;
    _split = _textLength;
    _splitY = 0;
    _shiftX = 0;
    final exclusion = _exclusion;
    var height = 0.0;
    if (exclusion == null || !width.isFinite || exclusion.height <= 0) {
      _layoutPainter(width);
      height = _painter.height;
    } else {
      final room = width - exclusion.left - exclusion.right;
      if (room < minFlowWidth) {
        // No room beside the picture: all of it below.
        _layoutPainter(width);
        _split = 0;
        _splitY = exclusion.height;
      } else {
        _shiftX = exclusion.left;
        _layoutPainter(room);
        // The first line starting below the picture, if any, and the rest
        // of the text from there on at full width.
        for (final line in _painter.computeLineMetrics()) {
          final top = line.baseline - line.ascent;
          if (top < exclusion.height) continue;
          final inLine = _painter.getPositionForOffset(
            Offset(room / 2, top + line.height / 2),
          );
          _split = _painter.getLineBoundary(inLine).start;
          _splitY = top;
          break;
        }
      }
      if (_hasBelow) {
        _below
          ..text = _slice(span, _split)
          ..textAlign = _painter.textAlign
          ..textDirection = _painter.textDirection
          ..textScaler = _painter.textScaler
          ..layout(minWidth: width, maxWidth: width);
        height = _splitY + _below.height;
      } else {
        height = _painter.height;
      }
    }
    height = math.max(height, _painter.preferredLineHeight);
    final hint = _shownPlaceholder;
    if (hint != null) {
      hint.layout(minWidth: width.isFinite ? width : 0, maxWidth: width);
      // A long hint wraps, and the block grows to show it.
      height = math.max(height, hint.height);
    }
    return constraints.constrain(Size(constraints.maxWidth, height));
  }

  // --- Placeholder -------------------------------------------------------------

  TextPainter? _placeholderPainter;

  set placeholder(TextSpan? value) {
    final painter = _placeholderPainter;
    if (value == null) {
      if (painter == null) return;
      painter.dispose();
      _placeholderPainter = null;
      markNeedsLayout();
      return;
    }
    if (painter != null && painter.text == value) return;
    (_placeholderPainter ??= TextPainter())
      ..text = value
      ..textAlign = _painter.textAlign
      ..textDirection = _painter.textDirection
      ..textScaler = _painter.textScaler;
    markNeedsLayout();
  }

  /// The placeholder's painter while it is shown: only in an empty block.
  TextPainter? get _shownPlaceholder {
    final painter = _placeholderPainter;
    if (painter == null || _textLength != 0) return null;
    // Follow the block's alignment and scaling.
    painter
      ..textAlign = _painter.textAlign
      ..textDirection = _painter.textDirection
      ..textScaler = _painter.textScaler;
    return painter;
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) =>
      _layoutText(constraints);

  // Natural sizes, so a table row can be as tall as its tallest cell. Each
  // measures with the shared painter, then puts back the current layout,
  // which painting and hit-testing use.
  @override
  double computeMinIntrinsicWidth(double height) =>
      _measure(() => (_painter..layout()).minIntrinsicWidth);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _measure(() => (_painter..layout()).maxIntrinsicWidth);

  @override
  double computeMinIntrinsicHeight(double width) =>
      _measure(() => _layoutText(BoxConstraints(maxWidth: width)).height);

  double _measure(double Function() measure) {
    final result = measure();
    if (hasSize) _layoutText(constraints);
    return result;
  }

  /// Lays the text out across the whole [width] (when it is bounded), so
  /// centered, right-aligned and justified lines use the block's width,
  /// not just that of the longest line.
  /// Fonts arrived (on the web, the emoji and other fallback fonts load
  /// after the first layout): lay the text out again.
  @override
  void systemFontsDidChange() {
    super.systemFontsDidChange();
    _painter.markNeedsLayout();
    _below.markNeedsLayout();
    _placeholderPainter?.markNeedsLayout();
  }

  void _layoutPainter(double width) =>
      _painter.layout(minWidth: width.isFinite ? width : 0, maxWidth: width);

  @override
  double computeMaxIntrinsicHeight(double width) =>
      computeMinIntrinsicHeight(width);

  @override
  void performLayout() {
    size = _layoutText(constraints);
    laidOutWidth = size.width;
  }

  /// Its width at the last layout, for a picture's group, which (not
  /// being its parent) may not ask for its size.
  double laidOutWidth = 0;

  @override
  bool hitTestSelf(Offset position) => true;

  // --- Paint -----------------------------------------------------------------

  @override
  void paint(PaintingContext context, Offset offset) {
    paintHandleLinks(context, offset);
    final canvas = context.canvas;

    if (_findMatches.isNotEmpty) {
      final paint = Paint()..color = _findMatchColor;
      for (final match in _findMatches) {
        if (match.end > _textLength) continue;
        for (final box in _boxes(match.start, match.end)) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              box.shift(offset),
              const Radius.circular(2),
            ),
            paint,
          );
        }
      }
    }

    final selection = _selection;
    if (selection != null) {
      final paint = Paint()..color = _selectionColor;
      if (!selection.isCollapsed) {
        for (final box in _boxes(selection.start, selection.end)) {
          canvas.drawRect(box.shift(offset), paint);
        }
      }
      if (_selectsLineBreak) {
        final end = caretRect(_textLength);
        final width = _painter.preferredLineHeight * 0.3;
        canvas.drawRect(
          Rect.fromLTWH(end.left, end.top, width, end.height).shift(offset),
          paint,
        );
      }
    }

    if (_hasBelow) {
      // Only the lines beside the picture; the rest is drawn below.
      canvas
        ..save()
        ..clipRect(Rect.fromLTWH(offset.dx, offset.dy, size.width, _splitY));
      _painter.paint(canvas, offset + _aboveOrigin);
      canvas.restore();
      _below.paint(canvas, offset + _belowOrigin);
    } else {
      _painter.paint(canvas, offset + _aboveOrigin);
    }
    _shownPlaceholder?.paint(canvas, offset + _aboveOrigin);
    if (_scripts.isNotEmpty) _paintScripts(canvas, offset);

    final composing = _composing;
    if (composing != null && !composing.isCollapsed) {
      final paint = Paint()
        ..color = span.style?.color ?? _caretColor
        ..strokeWidth = 1;
      for (final box in _boxes(composing.start, composing.end)) {
        final r = box.shift(offset);
        canvas.drawLine(r.bottomLeft, r.bottomRight, paint);
      }
    }

    final caretOffset = _caretOffset;
    if (_showCaret && caretOffset != null) {
      canvas.drawRect(
        caretRect(caretOffset).shift(offset),
        Paint()..color = _caretColor,
      );
    }
  }

  @override
  void dispose() {
    _painter.dispose();
    _below.dispose();
    _placeholderPainter?.dispose();
    super.dispose();
  }
}

/// [span]'s text from offset [from] on, with the same styles.
TextSpan _slice(TextSpan span, int from) {
  var position = 0;
  TextSpan? slice(TextSpan span) {
    String? text;
    final own = span.text;
    if (own != null) {
      final start = position;
      position += own.length;
      if (position > from) text = own.substring(math.max(0, from - start));
    }
    final children = <InlineSpan>[
      for (final child in span.children ?? const <InlineSpan>[])
        if (child is TextSpan) ?slice(child),
    ];
    if (text == null && children.isEmpty) return null;
    return TextSpan(
      text: text,
      children: children.isEmpty ? null : children,
      style: span.style,
      locale: span.locale,
      spellOut: span.spellOut,
    );
  }

  return slice(span) ?? TextSpan(style: span.style, text: '');
}
