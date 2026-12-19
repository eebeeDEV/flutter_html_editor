import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

/// What the editor needs from every block's render object (text or image)
/// for hit-testing, the caret and keyboard movement. Positions are the
/// block's offsets: UTF-16 offsets for text, 0/1 (before/after) for an
/// image.
mixin PureEditorBlockBox on RenderBox {
  /// The position nearest to [localPosition].
  int offsetAt(Offset localPosition);

  /// Where the caret is drawn for [offset], in local coordinates.
  Rect caretRect(int offset);

  /// The text character under [localPosition], or null (also for blocks
  /// without text). Used to find links under the mouse.
  int? characterAt(Offset localPosition) => null;

  /// The word around [offset], for double-click selection.
  TextRange wordAt(int offset);

  /// The visual line holding [offset], for Home/End: its first offset and
  /// the offset where the caret goes at its end. Blocks without text are
  /// one "line" from 0 to their length.
  TextRange lineAt(int offset) => const TextRange(start: 0, end: 1);

  /// Anchors for touch selection handles: the editor links its handles to
  /// the blocks holding the selection's ends. Each link gets a (contentless)
  /// leader layer at this box's origin, so a handle in the overlay follows
  /// the block as it scrolls.
  List<LayerLink> get handleLinks => _handleLinks;
  List<LayerLink> _handleLinks = const [];
  set handleLinks(List<LayerLink> links) {
    if (listEquals(links, _handleLinks)) return;
    final compositing = links.isNotEmpty != _handleLinks.isNotEmpty;
    _handleLinks = links;
    if (compositing) markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing =>
      _handleLinks.isNotEmpty || super.alwaysNeedsCompositing;

  /// Paints the [handleLinks]' leader layers; call from `paint`.
  void paintHandleLinks(PaintingContext context, Offset offset) {
    for (final link in _handleLinks) {
      context.pushLayer(
        LeaderLayer(link: link, offset: offset),
        (context, offset) {},
        Offset.zero,
      );
    }
  }
}
