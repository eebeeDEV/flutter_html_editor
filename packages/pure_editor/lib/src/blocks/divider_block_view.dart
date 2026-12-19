import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'block_box.dart';

/// A horizontal line across the editor, as tall as a line of text. The
/// caret goes just before it (offset 0, at its left end) or just after it
/// (offset 1, at its right end); clicks on its left half mean before.
class DividerBlockView extends LeafRenderObjectWidget {
  const DividerBlockView({
    super.key,
    required this.height,
    required this.color,
    required this.thickness,
    required this.caretColor,
    required this.selectionColor,
    this.highlighted = false,
    this.caretOffset,
    this.showCaret = false,
    this.handleLinks = const [],
    this.semanticsLabel,
  });

  /// What screen readers call the line ("Horizontal line").
  final String? semanticsLabel;

  final double height;
  final Color color;
  final double thickness;
  final Color caretColor;
  final Color selectionColor;

  /// Whether the line is inside the selection.
  final bool highlighted;

  /// 0 or 1 when the caret is next to the line.
  final int? caretOffset;
  final bool showCaret;
  final List<LayerLink> handleLinks;

  @override
  RenderDividerBlock createRenderObject(BuildContext context) =>
      RenderDividerBlock()
        .._height = height
        .._color = color
        .._thickness = thickness
        .._caretColor = caretColor
        .._selectionColor = selectionColor
        .._highlighted = highlighted
        .._caretOffset = caretOffset
        .._showCaret = showCaret
        .._semanticsLabel = semanticsLabel
        .._textDirection = Directionality.maybeOf(context)
        ..handleLinks = handleLinks;

  @override
  void updateRenderObject(
    BuildContext context,
    RenderDividerBlock renderObject,
  ) {
    renderObject
      ..height = height
      ..color = color
      ..thickness = thickness
      ..caretColor = caretColor
      ..selectionColor = selectionColor
      ..highlighted = highlighted
      ..caretOffset = caretOffset
      ..showCaret = showCaret
      ..semanticsLabel = semanticsLabel
      ..textDirection = Directionality.maybeOf(context)
      ..handleLinks = handleLinks;
  }
}

class RenderDividerBlock extends RenderBox with PureEditorBlockBox {
  RenderDividerBlock();

  static const double caretWidth = 2;

  double _height = 20;
  set height(double value) {
    if (value == _height) return;
    _height = value;
    markNeedsLayout();
  }

  Color _color = const Color(0x55808080);
  set color(Color value) {
    if (value == _color) return;
    _color = value;
    markNeedsPaint();
  }

  double _thickness = 1;
  set thickness(double value) {
    if (value == _thickness) return;
    _thickness = value;
    markNeedsPaint();
  }

  Color _caretColor = const Color(0xFF000000);
  set caretColor(Color value) {
    if (value == _caretColor) return;
    _caretColor = value;
    markNeedsPaint();
  }

  Color _selectionColor = const Color(0x332196F3);
  set selectionColor(Color value) {
    if (value == _selectionColor) return;
    _selectionColor = value;
    markNeedsPaint();
  }

  bool _highlighted = false;
  set highlighted(bool value) {
    if (value == _highlighted) return;
    _highlighted = value;
    markNeedsPaint();
  }

  int? _caretOffset;
  set caretOffset(int? value) {
    if (value == _caretOffset) return;
    _caretOffset = value;
    markNeedsPaint();
  }

  bool _showCaret = false;
  set showCaret(bool value) {
    if (value == _showCaret) return;
    _showCaret = value;
    markNeedsPaint();
  }

  String? _semanticsLabel;
  set semanticsLabel(String? value) {
    if (value == _semanticsLabel) return;
    _semanticsLabel = value;
    markNeedsSemanticsUpdate();
  }

  TextDirection? _textDirection;
  set textDirection(TextDirection? value) {
    if (value == _textDirection) return;
    _textDirection = value;
    markNeedsSemanticsUpdate();
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    final label = _semanticsLabel;
    if (label == null) return;
    config
      ..isSemanticBoundary = true
      ..label = label
      ..textDirection = _textDirection ?? TextDirection.ltr;
  }

  @override
  void performLayout() {
    size = constraints.constrain(Size(constraints.maxWidth, _height));
  }

  @override
  double computeMinIntrinsicHeight(double width) => _height;

  @override
  double computeMaxIntrinsicHeight(double width) => _height;

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(Size(constraints.maxWidth, _height));

  @override
  bool hitTestSelf(Offset position) => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    paintHandleLinks(context, offset);
    final canvas = context.canvas;
    final rect = offset & size;
    if (_highlighted) canvas.drawRect(rect, Paint()..color = _selectionColor);
    canvas.drawRect(
      Rect.fromCenter(
        center: rect.center,
        width: rect.width,
        height: _thickness,
      ),
      Paint()..color = _color,
    );
    final caret = _caretOffset;
    if (caret != null && _showCaret) {
      canvas.drawRect(
        caretRect(caret).shift(offset),
        Paint()..color = _caretColor,
      );
    }
  }

  @override
  int offsetAt(Offset localPosition) =>
      localPosition.dx < size.width / 2 ? 0 : 1;

  @override
  Rect caretRect(int offset) => Rect.fromLTWH(
    offset == 0 ? 0 : size.width - caretWidth,
    0,
    caretWidth,
    size.height,
  );

  @override
  TextRange wordAt(int offset) => const TextRange(start: 0, end: 1);
}
