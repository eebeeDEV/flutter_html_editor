import 'dart:math' as math;

import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:flutter/foundation.dart';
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
    this.showGuides = true,
  });

  final TableBlock table;
  final TableCellBuilder cellBuilder;

  /// A key for each cell's box (padding included), so the editor can find
  /// the cell under the pointer.
  final Key? Function(TableBlockCell cell)? cellKey;
  final PureEditorStyles styles;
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

  /// For a table without lines: faint dashed lines between the cells,
  /// only in the editor (not in its HTML), so the cells can be seen.
  final bool showGuides;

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

  void _startDrag(int border, double x, List<double> widths, double maxWidth) {
    _dragStartX = x;
    _dragStartWidths = List.of(widths);
    _maxWidth = maxWidth;
    setState(() {
      _dragBorder = border;
      _dragWidths = List.of(widths);
    });
    widget.onResizeStart?.call();
  }

  void _drag(double x) {
    final border = _dragBorder;
    if (border == null) return;
    const min = TableBlock.minColumnWidth;
    final start = _dragStartWidths;
    var dx = x - _dragStartX;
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

  void _endDrag() {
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
    final grid = _CellGrid(
      columnWidths: widths,
      rowCount: table.rowCount,
      borderWidth: table.borderWidth,
      borderColor: Color(0xFF000000 | table.borderColor),
      guideColor: widget.showGuides ? styles.tableBorderColor : null,
      cornerRadius: table.cornerRadius,
      headerColor: table.headerRow ? styles.tableHeaderBackground : null,
      children: [
        // Only the cells that show: merged cells cover the others.
        for (var r = 0; r < table.rowCount; r++)
          for (var c = 0; c < table.columnCount; c++)
            if (!table.isCovered(r, c))
              _GridCell(
                row: r,
                column: c,
                rowSpan: table.cellAt(r, c).rowSpan,
                columnSpan: table.cellAt(r, c).columnSpan,
                child: _cellBox(
                  table.cellAt(r, c),
                  r,
                  c,
                  tinted: selected != null && selected.contains(r, c),
                  tint: tint,
                ),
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

  /// One cell: its own colour, the selection tint over it, and its
  /// blocks inside the cell padding.
  Widget _cellBox(
    TableBlockCell cell,
    int row,
    int column, {
    required bool tinted,
    required Color tint,
  }) {
    // Room for the lines: each cell draws its right and bottom ones, the
    // first row and column the top and left ones too.
    final line = widget.table.borderWidth;
    final content = ColoredBox(
      key: widget.cellKey?.call(cell),
      color: tinted ? tint : const Color(0x00000000),
      child: Padding(
        padding:
            (widget.table.cellPadding == null
                ? widget.styles.tableCellPadding
                : EdgeInsets.all(widget.table.cellPadding!)) +
            EdgeInsets.fromLTRB(
              column == 0 ? line : 0,
              row == 0 ? line : 0,
              line,
              line,
            ),
        child: _aligned(cell, widget.cellBuilder(cell, row, column)),
      ),
    );
    final background = cell.background;
    return background == null
        ? content
        : ColoredBox(color: Color(0xFF000000 | background), child: content);
  }

  /// [content] placed in the cell's height (once the row is taller than
  /// it), full width.
  static Widget _aligned(TableBlockCell cell, Widget content) =>
      switch (cell.verticalAlign) {
        CellVerticalAlign.top => content,
        CellVerticalAlign.middle || CellVerticalAlign.bottom => Column(
          // While rows are measured the height is open: then it is just
          // as tall as the content.
          mainAxisAlignment: cell.verticalAlign == CellVerticalAlign.middle
              ? MainAxisAlignment.center
              : MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [content],
        ),
      };

  /// How wide a column border's grab area is for a mouse.
  static const _mouseHandleWidth = 8.0;

  /// ... and for a finger, on phones and tablets.
  static double get _handleWidth => switch (defaultTargetPlatform) {
    TargetPlatform.iOS || TargetPlatform.android => 24,
    _ => _mouseHandleWidth,
  };

  /// The grab area on border [b]: a narrow one for the mouse (with the
  /// resize pointer), inside a wider one for a finger. A finger resizes by
  /// dragging sideways; a tap still places the caret and an up or down
  /// drag still scrolls.
  Widget _border(int b, List<double> widths, double maxWidth) {
    final active =
        _dragBorder == b || (_dragBorder == null && _hoverBorder == b);
    final last = b == widths.length - 1;
    bool isTouch(PointerEvent event) => event.kind == PointerDeviceKind.touch;
    final mouse = MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      onEnter: (_) => setState(() => _hoverBorder = b),
      onExit: (_) {
        if (_hoverBorder == b) setState(() => _hoverBorder = null);
      },
      child: Listener(
        key: ValueKey('table-border-$b'),
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) {
          if (isTouch(event) || event.buttons & kPrimaryButton == 0) return;
          _startDrag(b, event.position.dx, widths, maxWidth);
        },
        onPointerMove: (event) {
          if (!isTouch(event)) _drag(event.position.dx);
        },
        onPointerUp: (event) {
          if (!isTouch(event)) _endDrag();
        },
        onPointerCancel: (event) {
          if (!isTouch(event)) _endDrag();
        },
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
    return GestureDetector(
      key: ValueKey('table-border-touch-$b'),
      behavior: HitTestBehavior.translucent,
      supportedDevices: const {PointerDeviceKind.touch},
      dragStartBehavior: DragStartBehavior.down,
      onHorizontalDragStart: (details) =>
          _startDrag(b, details.globalPosition.dx, widths, maxWidth),
      onHorizontalDragUpdate: (details) => _drag(details.globalPosition.dx),
      onHorizontalDragEnd: (_) => _endDrag(),
      onHorizontalDragCancel: _endDrag,
      child: Align(
        alignment: last ? Alignment.centerRight : Alignment.center,
        child: SizedBox(width: _mouseHandleWidth, child: mouse),
      ),
    );
  }
}

/// Where a cell goes in a [_CellGrid].
class _GridCell extends ParentDataWidget<_GridParentData> {
  const _GridCell({
    required this.row,
    required this.column,
    required this.rowSpan,
    required this.columnSpan,
    required super.child,
  });

  final int row;
  final int column;
  final int rowSpan;
  final int columnSpan;

  @override
  void applyParentData(RenderObject renderObject) {
    final data = renderObject.parentData! as _GridParentData;
    if (data.row != row ||
        data.column != column ||
        data.rowSpan != rowSpan ||
        data.columnSpan != columnSpan) {
      data
        ..row = row
        ..column = column
        ..rowSpan = rowSpan
        ..columnSpan = columnSpan;
      renderObject.parent?.markNeedsLayout();
    }
  }

  @override
  Type get debugTypicalAncestorWidgetClass => _CellGrid;
}

class _GridParentData extends ContainerBoxParentData<RenderBox> {
  int row = 0;
  int column = 0;
  int rowSpan = 1;
  int columnSpan = 1;
}

/// A grid of cells with borders, where a cell can span several rows and
/// columns (Flutter's `Table` can't). Columns have fixed widths; each row
/// is as tall as its tallest cell, and a cell spanning rows that needs
/// more room makes its last row taller. Every cell is stretched to fill
/// its area, so a tint fills it and a click anywhere in it reaches it.
class _CellGrid extends MultiChildRenderObjectWidget {
  const _CellGrid({
    required this.columnWidths,
    required this.rowCount,
    required this.borderWidth,
    required this.borderColor,
    this.guideColor,
    this.cornerRadius = 0,
    this.headerColor,
    required super.children,
  });

  final List<double> columnWidths;
  final int rowCount;

  /// The lines' width; 0 for none (then [guideColor]'s dashed lines).
  final double borderWidth;
  final Color borderColor;
  final Color? guideColor;

  /// How round the outer corners are; 0 for square.
  final double cornerRadius;

  /// The first row's background, or null for none.
  final Color? headerColor;

  @override
  _RenderCellGrid createRenderObject(BuildContext context) => _RenderCellGrid(
    columnWidths: columnWidths,
    rowCount: rowCount,
    borderWidth: borderWidth,
    borderColor: borderColor,
    guideColor: guideColor,
    cornerRadius: cornerRadius,
    headerColor: headerColor,
  );

  @override
  void updateRenderObject(BuildContext context, _RenderCellGrid renderObject) {
    renderObject
      ..columnWidths = columnWidths
      ..rowCount = rowCount
      ..borderWidth = borderWidth
      ..borderColor = borderColor
      ..guideColor = guideColor
      ..cornerRadius = cornerRadius
      ..headerColor = headerColor;
  }
}

class _RenderCellGrid extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _GridParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _GridParentData> {
  _RenderCellGrid({
    required this._columnWidths,
    required this._rowCount,
    required this._borderWidth,
    required this._borderColor,
    this._guideColor,
    this._cornerRadius = 0,
    this._headerColor,
  });

  List<double> _columnWidths;
  set columnWidths(List<double> value) {
    if (listEquals(value, _columnWidths)) return;
    _columnWidths = value;
    markNeedsLayout();
  }

  int _rowCount;
  set rowCount(int value) {
    if (value == _rowCount) return;
    _rowCount = value;
    markNeedsLayout();
  }

  double _borderWidth;
  set borderWidth(double value) {
    if (value == _borderWidth) return;
    _borderWidth = value;
    markNeedsPaint();
  }

  Color _borderColor;
  set borderColor(Color value) {
    if (value == _borderColor) return;
    _borderColor = value;
    markNeedsPaint();
  }

  Color? _guideColor;
  set guideColor(Color? value) {
    if (value == _guideColor) return;
    _guideColor = value;
    markNeedsPaint();
  }

  double _cornerRadius;
  set cornerRadius(double value) {
    if (value == _cornerRadius) return;
    _cornerRadius = value;
    markNeedsPaint();
  }

  Color? _headerColor;
  set headerColor(Color? value) {
    if (value == _headerColor) return;
    _headerColor = value;
    markNeedsPaint();
  }

  /// Where each column starts, and the right edge last.
  List<double> _columnEdges = const [0];
  List<double> _rowEdges = const [0];

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _GridParentData) {
      child.parentData = _GridParentData();
    }
  }

  double get _width => _columnWidths.fold(0, (a, b) => a + b);

  double _spanWidth(_GridParentData data) {
    var width = 0.0;
    final end = math.min(data.column + data.columnSpan, _columnWidths.length);
    for (var c = data.column; c < end; c++) {
      width += _columnWidths[c];
    }
    return width;
  }

  /// Each row's height, given how tall each cell wants to be at its width.
  List<double> _rowHeights(double Function(RenderBox child, double width) h) {
    final heights = List<double>.filled(_rowCount, 0);
    final spanning = <(_GridParentData, double)>[];
    var child = firstChild;
    while (child != null) {
      final data = child.parentData! as _GridParentData;
      final height = h(child, _spanWidth(data));
      if (data.row < _rowCount) {
        if (data.rowSpan == 1) {
          heights[data.row] = math.max(heights[data.row], height);
        } else {
          spanning.add((data, height));
        }
      }
      child = data.nextSibling;
    }
    // Cells over fewer rows first; what doesn't fit goes to the last row.
    spanning.sort((a, b) => a.$1.rowSpan.compareTo(b.$1.rowSpan));
    for (final (data, height) in spanning) {
      final last = math.min(data.row + data.rowSpan, _rowCount) - 1;
      var have = 0.0;
      for (var r = data.row; r <= last; r++) {
        have += heights[r];
      }
      if (height > have) heights[last] += height - have;
    }
    return heights;
  }

  static List<double> _edges(List<double> sizes) {
    var x = 0.0;
    return [0, for (final size in sizes) x += size];
  }

  @override
  void performLayout() {
    final heights = _rowHeights((child, width) {
      child.layout(
        BoxConstraints(minWidth: width, maxWidth: width),
        parentUsesSize: true,
      );
      return child.size.height;
    });
    _columnEdges = _edges(_columnWidths);
    _rowEdges = _edges(heights);
    var child = firstChild;
    while (child != null) {
      final data = child.parentData! as _GridParentData;
      final rect = _cellRect(data);
      // Stretched to the whole area (laid out again only if it grew). At
      // least that tall, not exactly: a cell given its exact size is a
      // relayout boundary, so when what is in it grows on its own (a
      // picture that loads) the table wouldn't hear of it, and its row
      // wouldn't grow.
      if (rect.height != child.size.height) {
        child.layout(
          BoxConstraints(
            minWidth: rect.width,
            maxWidth: rect.width,
            minHeight: rect.height,
          ),
          parentUsesSize: true,
        );
      }
      data.offset = rect.topLeft;
      child = data.nextSibling;
    }
    size = constraints.constrain(Size(_width, _rowEdges.last));
  }

  Rect _cellRect(_GridParentData data) {
    final lastRow = math.min(data.row + data.rowSpan, _rowCount);
    final lastColumn = math.min(
      data.column + data.columnSpan,
      _columnWidths.length,
    );
    return Rect.fromLTRB(
      _columnEdges[data.column],
      _rowEdges[data.row],
      _columnEdges[lastColumn],
      _rowEdges[lastRow],
    );
  }

  double _height(double Function(RenderBox child, double width) h) =>
      _rowHeights(h).fold(0, (a, b) => a + b);

  @override
  double computeMinIntrinsicWidth(double height) => _width;

  @override
  double computeMaxIntrinsicWidth(double height) => _width;

  @override
  double computeMinIntrinsicHeight(double width) =>
      _height((child, w) => child.getMinIntrinsicHeight(w));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _height((child, w) => child.getMaxIntrinsicHeight(w));

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.constrain(
    Size(_width, _height((child, w) => child.getMaxIntrinsicHeight(w))),
  );

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) {
    final radius = math.min(
      _cornerRadius,
      math.min(size.width, size.height) / 2,
    );
    if (radius <= 0) {
      _paintCells(context, offset, outer: true);
      return;
    }
    // Rounded: the cells (their colours too) and the lines between them
    // clipped to the rounded outline, then the outline drawn over it.
    final outline = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    _clip.layer = context.pushClipRRect(
      needsCompositing,
      offset,
      Offset.zero & size,
      outline,
      (context, offset) => _paintCells(context, offset, outer: false),
      oldLayer: _clip.layer,
    );
    final canvas = context.canvas;
    final width = _borderWidth;
    if (width > 0) {
      final inner = outline.deflate(width);
      canvas.drawDRRect(
        outline.shift(offset),
        inner.shift(offset),
        Paint()..color = _borderColor,
      );
      return;
    }
    final guide = _guideColor;
    if (guide == null) return;
    // No lines: the outline as a faint dashed guide.
    final path = Path()..addRRect(outline.deflate(0.5).shift(offset));
    final paint = Paint()
      ..color = guide
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 7) {
        canvas.drawPath(metric.extractPath(d, d + 4), paint);
      }
    }
  }

  final _clip = LayerHandle<ClipRRectLayer>();

  @override
  void dispose() {
    _clip.layer = null;
    super.dispose();
  }

  /// The header row's colour, the cells and the lines between them; with
  /// [outer], also the lines around the table.
  void _paintCells(
    PaintingContext context,
    Offset offset, {
    required bool outer,
  }) {
    final header = _headerColor;
    if (header != null && _rowCount > 0) {
      context.canvas.drawRect(
        Rect.fromLTRB(0, 0, _width, _rowEdges[1]).shift(offset),
        Paint()..color = header,
      );
    }
    defaultPaint(context, offset);
    // One line on each border: every cell draws its right and bottom
    // edges, the table its top and left ones (each inside the cells, which
    // leave room for them).
    final width = _borderWidth;
    final guide = _guideColor;
    if (width <= 0 && guide == null) return;
    final solid = Paint()..color = _borderColor;
    final dashed = Paint()..color = guide ?? const Color(0x00000000);
    void line(Rect rect) {
      // The canvas now: painting the cells may have started new layers.
      final canvas = context.canvas;
      rect = rect.shift(offset);
      if (width > 0) {
        canvas.drawRect(rect, solid);
        return;
      }
      // No lines: a faint dashed guide, 1px wide.
      const dash = 4.0, gap = 3.0;
      final across = rect.width > rect.height;
      final length = across ? rect.width : rect.height;
      for (var d = 0.0; d < length; d += dash + gap) {
        final end = math.min(d + dash, length);
        canvas.drawRect(
          across
              ? Rect.fromLTWH(rect.left + d, rect.top, end - d, 1)
              : Rect.fromLTWH(rect.left, rect.top + d, 1, end - d),
          dashed,
        );
      }
    }

    final w = width > 0 ? width : 1.0;
    if (outer) {
      line(Rect.fromLTWH(0, 0, size.width, w));
      line(Rect.fromLTWH(0, 0, w, size.height));
    }
    const slack = 0.01;
    var child = firstChild;
    while (child != null) {
      final data = child.parentData! as _GridParentData;
      final rect = _cellRect(data);
      if (outer || rect.right < size.width - slack) {
        line(Rect.fromLTRB(rect.right - w, rect.top, rect.right, rect.bottom));
      }
      if (outer || rect.bottom < size.height - slack) {
        line(
          Rect.fromLTRB(rect.left, rect.bottom - w, rect.right, rect.bottom),
        );
      }
      child = data.nextSibling;
    }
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
class RenderTableBlock extends RenderProxyBox with PureEditorBlockBox {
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
