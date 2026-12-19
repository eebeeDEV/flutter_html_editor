import 'dart:math' as math;

import 'package:editor_core/editor_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'block_box.dart';

/// Turns an image block's `src` into something Flutter can draw, or null if
/// it can't (the block then shows its description instead).
typedef EditorImageProvider = ImageProvider? Function(String src);

/// The default [EditorImageProvider]: pictures embedded as `data:` URIs,
/// http(s) URLs, and on the web also relative URLs (relative to the page).
///
/// On the web, a picture from a server that doesn't allow other sites to
/// read it (no CORS headers) is shown with a plain browser `<img>` instead.
ImageProvider? defaultEditorImageProvider(String src) {
  if (src.startsWith('data:')) {
    try {
      return MemoryImage(UriData.parse(src).contentAsBytes());
    } on FormatException {
      return null;
    }
  }
  final uri = Uri.tryParse(src);
  if (uri == null) return null;
  final web = uri.scheme == 'http' || uri.scheme == 'https';
  if (!web && !(kIsWeb && !uri.hasScheme)) return null;
  return NetworkImage(
    src,
    webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
  );
}

/// Smallest width an image can be resized to.
const double _minWidth = 24;

/// An image block: the picture, a highlight when selected, the caret just
/// before or after it, and, when it is the selection, a resize handle and a
/// small bar (alignment, caption, edit, delete) floating above it.
class ImageBlockView extends StatefulWidget {
  const ImageBlockView({
    super.key,
    required this.image,
    required this.provider,
    required this.caretColor,
    required this.selectionColor,
    this.highlighted = false,
    this.showControls = false,
    this.caretOffset,
    this.showCaret = false,
    this.handleLinks = const [],
    this.onResized,
    this.onAlign,
    this.onCaption,
    this.onEdit,
    this.onDelete,
  });

  final ImageBlock image;

  /// From [EditorImageProvider]; null shows the description instead.
  final ImageProvider? provider;

  final Color caretColor;
  final Color selectionColor;

  /// Inside the selection.
  final bool highlighted;

  /// The image alone is selected: show the resize handle and image bar.
  final bool showControls;

  /// 0 (before) or 1 (after) when the caret is next to this image.
  final int? caretOffset;
  final bool showCaret;

  /// Touch selection handles anchored to this block.
  final List<LayerLink> handleLinks;

  final ValueChanged<double>? onResized;
  final ValueChanged<ImageAlign>? onAlign;

  /// Adds a caption under the image, or goes to the one it has.
  final VoidCallback? onCaption;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  State<ImageBlockView> createState() => _ImageBlockViewState();
}

class _ImageBlockViewState extends State<ImageBlockView> {
  final _overlay = OverlayPortalController();
  final _link = LayerLink();

  /// A zero-size point at the corner with the resize handle. The handle
  /// follows this point rather than the image's corner, because a follower
  /// doesn't notice when the image changes size, only when it moves.
  final _cornerLink = LayerLink();

  /// Width while the resize handle is dragged.
  double? _dragWidth;
  double _dragStartX = 0;
  double _dragStartWidth = 0;
  double _maxWidth = double.infinity;

  @override
  void initState() {
    super.initState();
    // The overlay can't be shown during a build, so it is shown once right
    // after the first frame and stays; _controls builds nothing while the
    // image isn't selected.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _overlay.show();
    });
  }

  RenderImageBlock? get _box {
    final box = context.findRenderObject();
    return box is RenderImageBlock && box.hasSize ? box : null;
  }

  void _startResize(PointerDownEvent event) {
    final box = _box;
    if (box == null) return;
    _dragStartX = event.position.dx;
    _dragStartWidth = box.size.width;
    _maxWidth = box.constraints.maxWidth;
    setState(() => _dragWidth = _dragStartWidth);
  }

  void _resize(PointerMoveEvent event) {
    if (_dragWidth == null) return;
    final dx = event.position.dx - _dragStartX;
    // A centered image grows on both sides, so the handle follows the
    // pointer only if the width changes twice as much; a right-aligned
    // image has its handle on the left.
    final change = switch (widget.image.align.side) {
      ImageAlign.left => dx,
      ImageAlign.center => 2 * dx,
      ImageAlign.right => -dx,
      _ => dx,
    };
    final width = (_dragStartWidth + change)
        .clamp(_minWidth, math.max(_minWidth, _maxWidth))
        .toDouble();
    setState(() => _dragWidth = width);
  }

  void _endResize(PointerEvent event) {
    final width = _dragWidth;
    if (width == null) return;
    setState(() => _dragWidth = null);
    if ((width - _dragStartWidth).abs() >= 1) {
      widget.onResized?.call(width.roundToDouble());
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = widget.image;
    final width = _dragWidth ?? image.width;
    final provider = widget.provider;
    final picture = provider == null
        ? _Unavailable(image: image, width: width)
        : Image(
            image: provider,
            width: width,
            fit: BoxFit.contain,
            semanticLabel: image.alt.isEmpty ? null : image.alt,
            gaplessPlayback: true,
            frameBuilder: (context, child, frame, synchronous) =>
                frame == null && !synchronous
                ? _Placeholder(width: width)
                : child,
            errorBuilder: (context, error, stack) =>
                _Unavailable(image: image, width: width),
          );

    final caretOffset = widget.caretOffset;
    return _ImageBox(
      handleLinks: widget.handleLinks,
      child: CompositedTransformTarget(
        link: _link,
        child: OverlayPortal(
          controller: _overlay,
          overlayChildBuilder: _controls,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // The arrow, not the editor's text I-beam: clicking a picture
              // selects it rather than placing the caret.
              MouseRegion(cursor: SystemMouseCursors.basic, child: picture),
              Positioned(
                bottom: 0,
                left: image.align.side == ImageAlign.right ? 0 : null,
                right: image.align.side == ImageAlign.right ? null : 0,
                child: CompositedTransformTarget(
                  link: _cornerLink,
                  child: const SizedBox.shrink(),
                ),
              ),
              if (widget.highlighted)
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: widget.selectionColor.withValues(
                          alpha: widget.selectionColor.a * 0.5,
                        ),
                        border: Border.all(color: widget.caretColor, width: 2),
                      ),
                    ),
                  ),
                ),
              if (caretOffset != null && widget.showCaret)
                Positioned(
                  top: 0,
                  bottom: 0,
                  left: caretOffset == 0 ? -RenderImageBlock.caretGap : null,
                  right: caretOffset == 1 ? -RenderImageBlock.caretGap : null,
                  width: RenderImageBlock.caretWidth,
                  child: ColoredBox(color: widget.caretColor),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Resize handle at the bottom corner and the image bar above the image,
  /// in the overlay so they take clicks without moving the caret.
  Widget _controls(BuildContext context) {
    if (!widget.showControls) return const SizedBox.shrink();
    final align = widget.image.align;
    return Stack(
      children: [
        // While resizing, the pointer stays the resize pointer even where
        // the mouse gets ahead of the handle (over text, say). Drag moves
        // still reach the handle, which got the press.
        if (_dragWidth != null)
          const Positioned.fill(
            child: MouseRegion(cursor: SystemMouseCursors.resizeLeftRight),
          ),
        CompositedTransformFollower(
          link: _cornerLink,
          followerAnchor: Alignment.center,
          child: MouseRegion(
            // Left-right, not diagonal: dragging changes the width, and
            // diagonal resize pointers are missing on macOS and in some
            // browsers.
            cursor: SystemMouseCursors.resizeLeftRight,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _startResize,
              onPointerMove: _resize,
              onPointerUp: _endResize,
              onPointerCancel: _endResize,
              // A larger invisible area around the small square, so it is
              // easy to grab: a finger's width on phones and tablets.
              child: Padding(
                padding: EdgeInsets.all(switch (defaultTargetPlatform) {
                  TargetPlatform.iOS || TargetPlatform.android => 15,
                  _ => 5,
                }),
                child: Container(
                  key: const ValueKey('image-resize-handle'),
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: widget.caretColor, width: 2),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          ),
        ),
        CompositedTransformFollower(
          link: _link,
          // Over the picture's outer corner, so it stays on screen.
          targetAnchor: align.side == ImageAlign.right
              ? Alignment.topRight
              : Alignment.topLeft,
          followerAnchor: align.side == ImageAlign.right
              ? Alignment.bottomRight
              : Alignment.bottomLeft,
          offset: const Offset(0, -6),
          child: _ImageBar(
            align: align,
            onAlign: widget.onAlign,
            onCaption: widget.onCaption,
            onEdit: widget.onEdit,
            onDelete: widget.onDelete,
          ),
        ),
      ],
    );
  }
}

/// Alignment, caption, edit and delete buttons for the selected image.
class _ImageBar extends StatelessWidget {
  const _ImageBar({
    required this.align,
    this.onAlign,
    this.onCaption,
    this.onEdit,
    this.onDelete,
  });

  final ImageAlign align;
  final ValueChanged<ImageAlign>? onAlign;
  final VoidCallback? onCaption;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget button(
      Object icon,
      String tooltip,
      VoidCallback? onPressed, {
      bool active = false,
    }) => IconButton(
      icon: icon is IconData ? Icon(icon, size: 18) : icon as Widget,
      tooltip: tooltip,
      onPressed: onPressed,
      isSelected: active,
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(
        backgroundColor: active ? colors.secondaryContainer : null,
      ),
    );
    return ExcludeFocus(
      child: Material(
        color: colors.surfaceContainerHigh,
        elevation: 3,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (value, icon, label)
                  in const <(ImageAlign, Object, String)>[
                    (ImageAlign.left, Icons.format_align_left, 'Align left'),
                    (ImageAlign.center, Icons.format_align_center, 'Center'),
                    (ImageAlign.right, Icons.format_align_right, 'Align right'),
                    (
                      ImageAlign.floatLeft,
                      _WrapIcon(right: false),
                      'Wrap text, picture left',
                    ),
                    (
                      ImageAlign.floatRight,
                      _WrapIcon(right: true),
                      'Wrap text, picture right',
                    ),
                  ])
                // The wrap button that is on turns wrapping off again,
                // leaving the picture at its side.
                button(
                  icon,
                  value.isFloat && value == align
                      ? 'Stop wrapping text'
                      : label,
                  onAlign == null
                      ? null
                      : () => onAlign!(value == align ? value.side : value),
                  active: value == align,
                ),
              if (onCaption != null || onEdit != null) const SizedBox(width: 4),
              if (onCaption != null)
                button(Icons.short_text, 'Caption', onCaption),
              if (onEdit != null)
                button(Icons.edit_outlined, 'Edit image', onEdit),
              if (onDelete != null)
                button(Icons.delete_outline, 'Delete image', onDelete),
            ],
          ),
        ),
      ),
    );
  }
}

/// A picture at one side with lines of text beside and below it.
class _WrapIcon extends StatelessWidget {
  const _WrapIcon({required this.right});

  final bool right;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.square(18),
    painter: _WrapIconPainter(
      right: right,
      color: IconTheme.of(context).color ?? const Color(0xFF000000),
    ),
  );
}

class _WrapIconPainter extends CustomPainter {
  const _WrapIconPainter({required this.right, required this.color});

  final bool right;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final w = size.width;
    // In an 18 px square: the picture, 8 px, at the top corner; three
    // short lines beside it, two full ones below.
    final pictureLeft = right ? w - 10 : 2.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(pictureLeft, 3, 8, 8),
        const Radius.circular(1),
      ),
      paint,
    );
    final lineLeft = right ? 2.0 : 12.0;
    for (final y in [3.0, 6.5, 10.0]) {
      canvas.drawRect(Rect.fromLTWH(lineLeft, y, 4, 1.5), paint);
    }
    for (final y in [13.0, 16.0]) {
      canvas.drawRect(Rect.fromLTWH(2, y - 0.5, w - 4, 1.5), paint);
    }
  }

  @override
  bool shouldRepaint(_WrapIconPainter old) =>
      old.right != right || old.color != color;
}

/// While the picture loads.
class _Placeholder extends StatelessWidget {
  const _Placeholder({this.width});

  final double? width;

  @override
  Widget build(BuildContext context) => Container(
    width: width ?? 240,
    height: (width ?? 240) * 0.6,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(4),
    ),
    alignment: Alignment.center,
    child: Icon(
      Icons.image_outlined,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
}

/// When the picture can't be loaded or shown: an icon and its description.
class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.image, this.width});

  final ImageBlock image;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: width ?? 240,
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        children: [
          Icon(Icons.broken_image_outlined, color: colors.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              image.alt.isEmpty ? "Image can't be shown" : image.alt,
              style: TextStyle(color: colors.onSurfaceVariant),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _ImageBox extends SingleChildRenderObjectWidget {
  const _ImageBox({required super.child, this.handleLinks = const []});

  final List<LayerLink> handleLinks;

  @override
  RenderImageBlock createRenderObject(BuildContext context) =>
      RenderImageBlock()..handleLinks = handleLinks;

  @override
  void updateRenderObject(BuildContext context, RenderImageBlock renderObject) {
    renderObject.handleLinks = handleLinks;
  }
}

/// The image block's render object: the picture's own box, with the
/// block geometry the editor needs (the caret goes just left or right of
/// the picture; clicks left of its middle mean "before", else "after").
class RenderImageBlock extends RenderProxyBox with EditorBlockBox {
  RenderImageBlock();

  @override
  void paint(PaintingContext context, Offset offset) {
    paintHandleLinks(context, offset);
    super.paint(context, offset);
  }

  static const double caretWidth = 2;

  /// Space between the picture and the caret.
  static const double caretGap = 4;

  @override
  int offsetAt(Offset localPosition) =>
      localPosition.dx < size.width / 2 ? 0 : 1;

  @override
  Rect caretRect(int offset) => Rect.fromLTWH(
    offset == 0 ? -caretGap : size.width + caretGap - caretWidth,
    0,
    caretWidth,
    size.height,
  );

  @override
  TextRange wordAt(int offset) => const TextRange(start: 0, end: 1);
}
