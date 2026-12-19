import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'paragraph_block_view.dart';

/// A picture the text flows around, with the blocks after it: [picture]
/// (and its [caption], as wide as the picture) at the [right] or left
/// edge, the [flow] blocks one below the other, their paragraphs' lines
/// leaving room beside the picture. Blocks that aren't text (pictures,
/// tables) go below it.
class FloatGroup extends MultiChildRenderObjectWidget {
  FloatGroup({
    super.key,
    required this.right,
    required Widget picture,
    Widget? caption,
    required List<Widget> flow,
    this.gap = 16,
    this.bottomGap = 8,
    this.captionGap = 4,
  }) : hasCaption = caption != null,
       super(children: [picture, ?caption, ...flow]);

  final bool right;
  final bool hasCaption;

  /// Between the picture and the text beside it.
  final double gap;

  /// Below the picture (and its caption), before the text under it.
  final double bottomGap;

  /// Between the picture and its caption.
  final double captionGap;

  @override
  RenderFloatGroup createRenderObject(BuildContext context) => RenderFloatGroup(
    right: right,
    hasCaption: hasCaption,
    gap: gap,
    bottomGap: bottomGap,
    captionGap: captionGap,
  );

  @override
  void updateRenderObject(BuildContext context, RenderFloatGroup renderObject) {
    renderObject
      ..right = right
      ..hasCaption = hasCaption
      ..gap = gap
      ..bottomGap = bottomGap
      ..captionGap = captionGap;
  }
}

class _FloatParentData extends ContainerBoxParentData<RenderBox> {}

class RenderFloatGroup extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _FloatParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FloatParentData> {
  RenderFloatGroup({
    required this._right,
    required this._hasCaption,
    required this._gap,
    required this._bottomGap,
    required this._captionGap,
  });

  bool _right;
  set right(bool value) {
    if (value == _right) return;
    _right = value;
    markNeedsLayout();
  }

  bool _hasCaption;
  set hasCaption(bool value) {
    if (value == _hasCaption) return;
    _hasCaption = value;
    markNeedsLayout();
  }

  double _gap;
  set gap(double value) {
    if (value == _gap) return;
    _gap = value;
    markNeedsLayout();
  }

  double _bottomGap;
  set bottomGap(double value) {
    if (value == _bottomGap) return;
    _bottomGap = value;
    markNeedsLayout();
  }

  double _captionGap;
  set captionGap(double value) {
    if (value == _captionGap) return;
    _captionGap = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FloatParentData) {
      child.parentData = _FloatParentData();
    }
  }

  /// The picture and its caption, then the blocks flowing around them.
  Iterable<RenderBox> get _flow sync* {
    var child = firstChild;
    var skip = _hasCaption ? 2 : 1;
    while (child != null) {
      if (skip > 0) {
        skip--;
      } else {
        yield child;
      }
      child = childAfter(child);
    }
  }

  RenderBox? get _caption => _hasCaption ? childAfter(firstChild!) : null;

  /// The paragraph a flow block draws its text with, if it has one.
  static RenderParagraphBlock? _paragraphIn(RenderObject root) {
    if (root is RenderParagraphBlock) return root;
    RenderParagraphBlock? found;
    root.visitChildren((child) => found ??= _paragraphIn(child));
    return found;
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final picture = firstChild;
    if (picture == null) {
      size = constraints.smallest;
      return;
    }
    // The picture, at most as wide as the editor, then its caption.
    picture.layout(BoxConstraints(maxWidth: width), parentUsesSize: true);
    final x = _right ? width - picture.size.width : 0.0;
    (picture.parentData! as _FloatParentData).offset = Offset(x, 0);
    var floatBottom = picture.size.height;
    final caption = _caption;
    if (caption != null) {
      caption.layout(
        BoxConstraints.tightFor(width: picture.size.width),
        parentUsesSize: true,
      );
      (caption.parentData! as _FloatParentData).offset = Offset(
        x,
        floatBottom + _captionGap,
      );
      floatBottom += _captionGap + caption.size.height;
    }
    final floatLeft = x;
    final floatRight = x + picture.size.width;
    floatBottom += _bottomGap;

    var y = 0.0;
    final flowConstraints = BoxConstraints(minWidth: width, maxWidth: width);
    for (final child in _flow) {
      final paragraph = _paragraphIn(child);
      if (paragraph == null) {
        // Not text: below the picture.
        y = math.max(y, floatBottom);
        child.layout(flowConstraints, parentUsesSize: true);
      } else {
        child.layout(flowConstraints, parentUsesSize: true);
        // Where the paragraph sits in its block (inside a list's marker,
        // a quote's bar), and so the room the picture leaves it.
        final at = MatrixUtils.transformPoint(
          paragraph.getTransformTo(child),
          Offset.zero,
        );
        final top = y + at.dy;
        final exclusion = top >= floatBottom
            ? null
            : FloatExclusion(
                height: floatBottom - top,
                left: _right ? 0 : math.max(0, floatRight + _gap - at.dx),
                right: _right
                    ? math.max(
                        0,
                        at.dx + paragraph.laidOutWidth - (floatLeft - _gap),
                      )
                    : 0,
              );
        if (exclusion != paragraph.exclusion) {
          invokeLayoutCallback<BoxConstraints>(
            (_) => paragraph.exclusion = exclusion,
          );
          child.layout(flowConstraints, parentUsesSize: true);
        }
      }
      (child.parentData! as _FloatParentData).offset = Offset(0, y);
      y += child.size.height;
    }
    size = constraints.constrain(Size(width, math.max(y, floatBottom)));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    // The text first, the picture (with its caption) on top.
    for (final child in _flow) {
      context.paintChild(
        child,
        offset + (child.parentData! as _FloatParentData).offset,
      );
    }
    final picture = firstChild;
    if (picture != null) {
      context.paintChild(
        picture,
        offset + (picture.parentData! as _FloatParentData).offset,
      );
    }
    final caption = _caption;
    if (caption != null) {
      context.paintChild(
        caption,
        offset + (caption.parentData! as _FloatParentData).offset,
      );
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    // The picture and caption first: they are drawn on top.
    for (final child in [?firstChild, ?_caption, ..._flow.toList().reversed]) {
      final data = child.parentData! as _FloatParentData;
      final hit = result.addWithPaintOffset(
        offset: data.offset,
        position: position,
        hitTest: (result, transformed) =>
            child.hitTest(result, position: transformed),
      );
      if (hit) return true;
    }
    return false;
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) =>
      // Only needed for intrinsic queries, which lists don't make.
      constraints.constrain(Size(constraints.maxWidth, 0));
}
