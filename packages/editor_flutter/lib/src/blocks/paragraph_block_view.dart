import 'dart:math' as math;

import 'package:editor_core/editor_core.dart';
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
    this.styles = const EditorStyles(),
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
  });

  final InlineText content;

  /// Base style for the paragraph; marks are applied on top via [styles].
  final TextStyle style;

  /// How the lines sit in the block's width.
  final TextAlign textAlign;
  final EditorStyles styles;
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
  /// [EditorBlockBox.handleLinks]).
  final List<LayerLink> handleLinks;

  /// Where a search matched in this block (drawn behind the text in
  /// [findMatchColor]).
  final List<TextRange> findMatches;
  final Color findMatchColor;

  /// Hint drawn while the block is empty (see `EditorView.placeholder`).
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
      )..handleLinks = handleLinks;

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
      ..handleLinks = handleLinks;
  }
}

class RenderParagraphBlock extends RenderBox
    with EditorBlockBox, RelayoutWhenSystemFontsChangeMixin {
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

  final TextPainter _painter;
  static const double caretWidth = 2;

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
  int offsetAt(Offset localPosition) =>
      _painter.getPositionForOffset(localPosition).offset;

  /// Index of the character drawn under [localPosition], or null when the
  /// point is not on any character (past the end of a line, in padding).
  /// Unlike [offsetAt], which gives the caret position nearest to a point,
  /// this is for "what did the user click on", e.g. a link.
  @override
  int? characterAt(Offset localPosition) {
    if (_textLength == 0) return null;
    final position = _painter.getPositionForOffset(localPosition);
    final candidates = [
      if (position.affinity == TextAffinity.upstream) position.offset - 1,
      position.offset,
      position.offset - 1,
    ];
    for (final index in candidates) {
      if (index < 0 || index >= _textLength) continue;
      // Include a surrogate pair's second half so emoji have a box.
      final end = (index + 2).clamp(0, _textLength);
      final boxes = _painter.getBoxesForSelection(
        TextSelection(baseOffset: index, extentOffset: index + 1),
      );
      final pairBoxes = boxes.isEmpty
          ? _painter.getBoxesForSelection(
              TextSelection(baseOffset: index, extentOffset: end),
            )
          : boxes;
      for (final box in pairBoxes) {
        if (box.toRect().inflate(1).contains(localPosition)) return index;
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
    final line = _painter.getLineBoundary(
      TextPosition(offset: offset.clamp(0, _textLength)),
    );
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
    final position = TextPosition(offset: offset.clamp(0, _textLength));
    final topLeft = _painter.getOffsetForCaret(position, Rect.zero);
    final height = _painter.getFullHeightForCaret(position, Rect.zero);
    return Rect.fromLTWH(
      math.min(topLeft.dx, math.max(0, size.width - caretWidth)),
      topLeft.dy,
      caretWidth,
      height > 0 ? height : _painter.preferredLineHeight,
    );
  }

  // --- Layout ----------------------------------------------------------------

  Size _layoutText(BoxConstraints constraints) {
    _layoutPainter(constraints.maxWidth);
    var height = math.max(_painter.height, _painter.preferredLineHeight);
    final hint = _shownPlaceholder;
    if (hint != null) {
      final width = constraints.maxWidth;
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
    if (hasSize) _layoutPainter(constraints.maxWidth);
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
    _placeholderPainter?.markNeedsLayout();
  }

  void _layoutPainter(double width) =>
      _painter.layout(minWidth: width.isFinite ? width : 0, maxWidth: width);

  @override
  double computeMaxIntrinsicHeight(double width) =>
      computeMinIntrinsicHeight(width);

  @override
  void performLayout() => size = _layoutText(constraints);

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
        for (final box in _painter.getBoxesForSelection(
          TextSelection(baseOffset: match.start, extentOffset: match.end),
        )) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              box.toRect().shift(offset),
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
        for (final box in _painter.getBoxesForSelection(
          TextSelection(
            baseOffset: selection.start,
            extentOffset: selection.end,
          ),
        )) {
          canvas.drawRect(box.toRect().shift(offset), paint);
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

    _painter.paint(canvas, offset);
    _shownPlaceholder?.paint(canvas, offset);

    final composing = _composing;
    if (composing != null && !composing.isCollapsed) {
      final paint = Paint()
        ..color = span.style?.color ?? _caretColor
        ..strokeWidth = 1;
      for (final box in _painter.getBoxesForSelection(
        TextSelection(baseOffset: composing.start, extentOffset: composing.end),
      )) {
        final r = box.toRect().shift(offset);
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
    _placeholderPainter?.dispose();
    super.dispose();
  }
}
