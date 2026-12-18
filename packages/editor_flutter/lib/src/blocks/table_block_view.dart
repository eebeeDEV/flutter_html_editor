import 'dart:math' as math;

import 'package:editor_core/editor_core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../editor_styles.dart';
import 'block_box.dart';

/// Builds the contents of one table cell: the views of its blocks (keyed
/// with their ids, so the editor can find them for the caret and clicks).
typedef TableCellBuilder =
    Widget Function(TableBlockCell cell, int row, int column);

/// A table block: a grid of cells with borders, the header row shaded,
/// selected cells tinted, and the caret just before or after the table when
/// it is there.
///
/// Columns are as wide as the table's `columnWidths` (scaled down to fit
/// the space it gets), or share that space equally. Dragging the line
/// between two columns moves width from one to the other; dragging the
/// table's right edge makes all columns wider or narrower together. The
/// new widths go to [onColumnWidthsChanged] when the drag ends. Give the
/// view loose width constraints (an `Align`, say): it is only as wide as
/// its columns.
class TableBlockView extends StatefulWidget {
  const TableBlockView({
    super.key,
    required this.table,
    required this.cellBuilder,
    required this.styles,
    required this.caretColor,
    required this.selectionColor,
    this.highlighted = false,
    this.selectedCells,
    this.caretOffset,
    this.showCaret = false,
    this.cellKey,
    this.onColumnWidthsChanged,
    this.onResizeStart,
    this.onResizeEnd,
    this.handleLinks = const [],
  });

  final TableBlock table;
  final TableCellBuilder cellBuilder;

  /// A key for each cell's box (padding included), so the editor can find
  /// the cell under the pointer.
  final Key? Function(TableBlockCell cell)? cellKey;
  final EditorStyles styles;
  final Color caretColor;
  final Color selectionColor;

  /// The whole table is inside the selection.
  final bool highlighted;

  /// Cells selected from one cell to another (in this table), tinted.
  final CellRange? selectedCells;

  /// 0 (before) or 1 (after) when the caret is next to this table.
  final int? caretOffset;
  final bool showCaret;

  /// New column widths in logical pixels, after a column border or the
  /// right edge was dragged. Without it, the table can't be resized.
  final ValueChanged<List<double>>? onColumnWidthsChanged;

  /// A resize drag started or ended (so the editor can leave the pointer
  /// to it rather than select text).
  final VoidCallback? onResizeStart;
  final VoidCallback? onResizeEnd;

  /// Touch selection handles anchored to this block (before/after it).
  final List<LayerLink> handleLinks;

  @override
  State<TableBlockView> createState() => _TableBlockViewState();
}

class _TableBlockViewState extends State<TableBlockView> {
  /// The border being dragged: i is between column i and i + 1; the last
  /// one is the table's right edge.
  int? _dragBorder;
  int? _hoverBorder;
  double _dragStartX = 0;
  List<double> _dragStartWidths = const [];
  double _maxWidth = double.infinity;

  /// Widths while dragging.
  List<double>? _dragWidths;

  /// The widths to draw in [maxWidth]: while dragging, the dragged ones;
  /// else the table's, scaled down if too wide; else equal shares.
  List<double> _widths(double maxWidth) {
    final dragged = _dragWidths;
    if (dragged != null) return dragged;
    final columns = widget.table.columnCount;
    final widths = widget.table.columnWidths;
    if (widths == null) {
      return List.filled(columns, maxWidth.isFinite ? maxWidth / columns : 120);
    }
    final total = widths.fold<double>(0, (a, b) => a + b);
    if (total <= maxWidth) return widths;
    return [for (final w in widths) w * maxWidth / total];
  }

  void _startDrag(
    int border,
    PointerDownEvent event,
    List<double> widths,
    double maxWidth,
  ) {
    if (event.buttons & kPrimaryButton == 0 &&
        event.kind == PointerDeviceKind.mouse) {
      return;
    }
    _dragStartX = event.position.dx;
    _dragStartWidths = List.of(widths);
    _maxWidth = maxWidth;
    setState(() {
      _dragBorder = border;
      _dragWidths = List.of(widths);
    });
    widget.onResizeStart?.call();
  }

  void _drag(PointerMoveEvent event) {
    final border = _dragBorder;
    if (border == null) return;
    const min = TableBlock.minColumnWidth;
    final start = _dragStartWidths;
    var dx = event.position.dx - _dragStartX;
    final List<double> widths;
    if (border < start.length - 1) {
      // Between two columns: one grows as much as the other shrinks.
      dx = dx.clamp(min - start[border], start[border + 1] - min).toDouble();
      widths = List.of(start)
        ..[border] = start[border] + dx
        ..[border + 1] = start[border + 1] - dx;
    } else {
      // The right edge: every column in proportion, up to the space there is.
      final total = start.fold<double>(0, (a, b) => a + b);
      final smallest = start.reduce(math.min);
      final lowest = total * min / smallest;
      final highest = math.max(lowest, _maxWidth);
      final scale = (total + dx).clamp(lowest, highest) / total;
      widths = [for (final w in start) w * scale];
    }
    setState(() => _dragWidths = widths);
  }

  void _endDrag(PointerEvent event) {
    final widths = _dragWidths;
    if (_dragBorder == null || widths == null) return;
    setState(() {
      _dragBorder = null;
      _dragWidths = null;
    });
    widget.onResizeEnd?.call();
    var changed = false;
    for (var i = 0; i < widths.length; i++) {
      if ((widths[i] - _dragStartWidths[i]).abs() >= 1) changed = true;
    }
    if (changed) {
      widget.onColumnWidthsChanged?.call([
        for (final w in widths) w.roundToDouble(),
      ]);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _TableBox(
      handleLinks: widget.handleLinks,
      child: LayoutBuilder(
        builder: (context, constraints) => _buildTable(constraints.maxWidth),
      ),
    );
  }

  Widget _buildTable(double maxWidth) {
    final table = widget.table;
    final styles = widget.styles;
    final selected = widget.selectedCells;
    final selectionColor = widget.selectionColor;
    final tint = selectionColor.withValues(alpha: selectionColor.a * 0.6);
    final widths = _widths(maxWidth);
    final grid = Table(
      border: TableBorder.all(color: styles.tableBorderColor),
      columnWidths: {
        for (var c = 0; c < widths.length; c++) c: FixedColumnWidth(widths[c]),
      },
      // Every cell as tall as its row, so a tint fills the whole cell and a
      // click anywhere in it lands in its text.
      defaultVerticalAlignment: TableCellVerticalAlignment.intrinsicHeight,
      children: [
        for (var r = 0; r < table.rowCount; r++)
          TableRow(
            decoration: table.headerRow && r == 0
                ? BoxDecoration(color: styles.tableHeaderBackground)
                : null,
            children: [
              for (var c = 0; c < table.columnCount; c++)
                ColoredBox(
                  key: widget.cellKey?.call(table.cellAt(r, c)),
                  color: selected != null && selected.contains(r, c)
                      ? tint
                      : const Color(0x00000000),
                  child: Padding(
                    padding: styles.tableCellPadding,
                    child: widget.cellBuilder(table.cellAt(r, c), r, c),
                  ),
                ),
            ],
          ),
      ],
    );
    final caret = widget.caretOffset;
    final resizable = widget.onColumnWidthsChanged != null;
    var x = 0.0;
    final borders = [for (final w in widths) x += w];
    return Stack(
      clipBehavior: Clip.none,
      children: [
        grid,
        if (widget.highlighted)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: tint,
                  border: Border.all(color: widget.caretColor, width: 2),
                ),
              ),
            ),
          ),
        if (caret != null && widget.showCaret)
          Positioned(
            top: 0,
            bottom: 0,
            left: caret == 0 ? -RenderTableBlock.caretGap : null,
            right: caret == 1 ? -RenderTableBlock.caretGap : null,
            width: RenderTableBlock.caretWidth,
            child: ColoredBox(color: widget.caretColor),
          ),
        if (resizable)
          for (var b = 0; b < borders.length; b++)
            Positioned(
              top: 0,
              bottom: 0,
              // On the line between two columns; for the right edge, just
              // inside it (a table only takes pointers inside itself).
              left: b < borders.length - 1
                  ? borders[b] - _handleWidth / 2
                  : borders[b] - _handleWidth,
              width: _handleWidth,
              child: _border(b, widths, maxWidth),
            ),
      ],
    );
  }

  static const _handleWidth = 8.0;

  Widget _border(int b, List<double> widths, double maxWidth) {
    final active =
        _dragBorder == b || (_dragBorder == null && _hoverBorder == b);
    final last = b == widths.length - 1;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      onEnter: (_) => setState(() => _hoverBorder = b),
      onExit: (_) {
        if (_hoverBorder == b) setState(() => _hoverBorder = null);
      },
      child: Listener(
        key: ValueKey('table-border-$b'),
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) => _startDrag(b, event, widths, maxWidth),
        onPointerMove: _drag,
        onPointerUp: _endDrag,
        onPointerCancel: _endDrag,
        child: Align(
          alignment: last ? Alignment.centerRight : Alignment.center,
          child: SizedBox(
            width: 2,
            height: double.infinity,
            child: ColoredBox(
              color: active ? widget.caretColor : const Color(0x00000000),
            ),
          ),
        ),
      ),
    );
  }
}

class _TableBox extends SingleChildRenderObjectWidget {
  const _TableBox({required super.child, this.handleLinks = const []});

  final List<LayerLink> handleLinks;

  @override
  RenderTableBlock createRenderObject(BuildContext context) =>
      RenderTableBlock()..handleLinks = handleLinks;

  @override
  void updateRenderObject(BuildContext context, RenderTableBlock renderObject) {
    renderObject.handleLinks = handleLinks;
  }
}

/// The table block's own render object, for positions on the table itself
/// (just before or after it). Positions in cells belong to the cells'
/// paragraph render objects.
class RenderTableBlock extends RenderProxyBox with EditorBlockBox {
  RenderTableBlock();

  @override
  void paint(PaintingContext context, Offset offset) {
    paintHandleLinks(context, offset);
    super.paint(context, offset);
  }

  static const double caretWidth = 2;

  /// Space between the table and the caret beside it.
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
