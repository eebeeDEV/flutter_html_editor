import 'dart:math' as math;

import 'inline_text.dart';

/// A top-level unit of a [Document]: a paragraph (heading, list item, ...),
/// an image, a table or a horizontal line.
///
/// Blocks are immutable. Every block has an [id] that is unique within its
/// document and stays stable across edits, so positions, selections and
/// undo history can refer to blocks without depending on their index.
sealed class Block {
  const Block({required this.id});

  final String id;

  /// Number of caret steps inside the block. Positions in the block go from
  /// 0 to [length]: for text, UTF-16 offsets; for an image, a table or a
  /// line (length 1), 0 is just before it and 1 just after it.
  int get length;
}

/// What kind of text block a [ParagraphBlock] is.
enum BlockType {
  paragraph,
  heading1,
  heading2,
  heading3,
  bulletList,
  numberedList,

  /// A to-do item with a checkbox; whether it is ticked is
  /// [BlockFormat.checked].
  checkList,
  quote,
  codeBlock,

  /// A picture's caption: the line under an image, `<figcaption>` in HTML.
  caption;

  bool get isList =>
      this == bulletList || this == numberedList || this == checkList;
  bool get isHeading =>
      this == heading1 || this == heading2 || this == heading3;
}

/// A text block's type, list nesting level, alignment and, for a
/// checklist item, whether it is ticked.
///
/// Lists are flat, like in most editors' internal models: each list item is
/// its own block, and nesting is just [indent]. That keeps every edit (split,
/// merge, indent) a simple per-block change; the HTML serializer rebuilds
/// nested `<ul>`/`<ol>` from it.
final class BlockFormat {
  const BlockFormat(
    this.type, [
    this.indent = 0,
    this.alignment = BlockAlignment.start,
    this.checked = false,
    this.direction = BlockDirection.auto,
  ]) : assert(!checked || type == BlockType.checkList);

  static const paragraph = BlockFormat(BlockType.paragraph);

  /// Deepest list nesting supported.
  static const maxIndent = 6;

  final BlockType type;

  /// List nesting level, 0 = top level. Always 0 for non-list types.
  final int indent;

  /// How the block's lines sit horizontally.
  final BlockAlignment alignment;

  /// Whether a checklist item is ticked. Always false for other types.
  final bool checked;

  /// Which way the text runs: left to right, right to left (Hebrew,
  /// Arabic), or [BlockDirection.auto], decided by the first letter.
  final BlockDirection direction;

  /// [direction] for a block with [text]: [fallback] when auto and no
  /// letter decides (an empty line, only digits).
  BlockDirection resolveDirection(
    String text, [
    BlockDirection fallback = BlockDirection.ltr,
  ]) => direction != BlockDirection.auto
      ? direction
      : strongDirectionOf(text) ?? fallback;

  /// A copy with the given parts replaced. Changing the type keeps the
  /// alignment, so a centered paragraph stays centered as a heading; a
  /// type other than a checklist item is never [checked].
  BlockFormat copyWith({
    BlockType? type,
    int? indent,
    BlockAlignment? alignment,
    bool? checked,
    BlockDirection? direction,
  }) {
    final newType = type ?? this.type;
    return BlockFormat(
      newType,
      indent ?? this.indent,
      alignment ?? this.alignment,
      newType == BlockType.checkList && (checked ?? this.checked),
      direction ?? this.direction,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is BlockFormat &&
      other.type == type &&
      other.indent == indent &&
      other.alignment == alignment &&
      other.checked == checked &&
      other.direction == direction;

  @override
  int get hashCode => Object.hash(type, indent, alignment, checked, direction);

  @override
  String toString() {
    var base = indent == 0 ? type.name : '${type.name}[$indent]';
    if (checked) base = '$base checked';
    if (direction != BlockDirection.auto) base = '$base ${direction.name}';
    return alignment == BlockAlignment.start ? base : '$base ${alignment.name}';
  }
}

/// How a text block's lines sit horizontally (CSS `text-align`).
/// [start] is the side the text starts on: left, or right in a
/// right-to-left block.
enum BlockAlignment {
  start,
  left,
  center,
  right,
  justify;

  /// The same alignment, with [left] or [right] given as [start] when that
  /// is the side text in [direction] starts on.
  BlockAlignment normalizedFor(BlockDirection direction) => switch (this) {
    left when direction != BlockDirection.rtl => start,
    right when direction == BlockDirection.rtl => start,
    _ => this,
  };
}

/// Which way a text block runs (HTML `dir`).
enum BlockDirection {
  /// Decided by the block's first letter, as HTML's `dir="auto"`.
  auto,

  /// Left to right.
  ltr,

  /// Right to left: Hebrew, Arabic, Persian, Urdu...
  rtl,
}

/// The direction of the first letter in [text] that has one: rtl for
/// Hebrew, Arabic and other right-to-left scripts, ltr for other letters,
/// null if there is none (empty, digits, punctuation, emoji).
BlockDirection? strongDirectionOf(String text) {
  for (final rune in text.runes) {
    if (_isRtl(rune)) return BlockDirection.rtl;
    if (rune < 0x41) continue;
    if (_letter.hasMatch(String.fromCharCode(rune))) return BlockDirection.ltr;
  }
  return null;
}

final _letter = RegExp(r'\p{L}', unicode: true);

/// Hebrew, Arabic, Syriac, Thaana, NKo, Samaritan, Mandaic and their
/// presentation forms, and the historic right-to-left scripts.
bool _isRtl(int rune) =>
    (rune >= 0x0590 && rune <= 0x08FF) ||
    (rune >= 0xFB1D && rune <= 0xFDFF) ||
    (rune >= 0xFE70 && rune <= 0xFEFF) ||
    (rune >= 0x10800 && rune <= 0x10FFF) ||
    (rune >= 0x1E800 && rune <= 0x1EFFF);

/// A block of formatted text: a paragraph, heading, list item, quote line
/// or code line, depending on its [format].
final class ParagraphBlock extends Block {
  /// Pass either [content] (formatted) or [text] (plain), not both.
  ParagraphBlock({
    required super.id,
    InlineText? content,
    String? text,
    this.format = BlockFormat.paragraph,
  }) : assert(content == null || text == null),
       content = content ?? InlineText.plain(text ?? '');

  final InlineText content;
  final BlockFormat format;

  BlockType get type => format.type;
  int get indent => format.indent;

  /// Whether this is a ticked checklist item.
  bool get checked => format.checked;

  /// Which way this block's text runs: its format's direction, or the
  /// first letter's; [fallback] if none decides.
  BlockDirection directionOr([BlockDirection fallback = BlockDirection.ltr]) =>
      format.resolveDirection(text, fallback);

  /// Plain text without formatting.
  String get text => content.text;

  /// Length in UTF-16 code units; offsets into this block use the same unit.
  @override
  int get length => content.length;

  ParagraphBlock copyWith({InlineText? content, BlockFormat? format}) =>
      ParagraphBlock(
        id: id,
        content: content ?? this.content,
        format: format ?? this.format,
      );

  @override
  bool operator ==(Object other) =>
      other is ParagraphBlock &&
      other.id == id &&
      other.format == format &&
      other.content == content;

  @override
  int get hashCode => Object.hash(id, format, content);

  @override
  String toString() => format == BlockFormat.paragraph
      ? 'ParagraphBlock($id, $content)'
      : 'ParagraphBlock($id, $format, $content)';
}

/// A horizontal line between blocks (`<hr>` in HTML, `---` in Markdown).
///
/// Like an image, the caret can be just before it (offset 0) or just
/// after it (offset 1); selecting 0..1 selects the line.
final class DividerBlock extends Block {
  const DividerBlock({required super.id});

  @override
  int get length => 1;

  @override
  bool operator ==(Object other) => other is DividerBlock && other.id == id;

  @override
  int get hashCode => Object.hash(DividerBlock, id);

  @override
  String toString() => 'DividerBlock($id)';
}

/// Where an [ImageBlock] sits horizontally. [floatLeft] and [floatRight]
/// put it at that side with the text after it flowing around it (CSS
/// `float`).
enum ImageAlign {
  left,
  center,
  right,
  floatLeft,
  floatRight;

  /// Whether text flows around the picture.
  bool get isFloat => this == floatLeft || this == floatRight;

  /// The side it sits at, without the text flow.
  ImageAlign get side => switch (this) {
    floatLeft => left,
    floatRight => right,
    _ => this,
  };
}

/// A picture on its own line between text blocks.
///
/// The caret can be just before it (offset 0) or just after it (offset 1);
/// selecting 0..1 selects the image.
final class ImageBlock extends Block {
  /// [src] must already be sanitized (see `sanitizeImageSrc`).
  const ImageBlock({
    required super.id,
    required this.src,
    this.alt = '',
    this.width,
    this.align = ImageAlign.center,
  });

  /// http(s) URL, relative URL or `data:image/...;base64,...`.
  final String src;

  /// Text description for screen readers, and shown if it can't load.
  final String alt;

  /// Display width in logical pixels; null for the picture's own size. The
  /// height follows from the picture's proportions. Never wider than the
  /// editor.
  final double? width;

  final ImageAlign align;

  @override
  int get length => 1;

  /// A copy with the given fields changed. [clearWidth] goes back to the
  /// picture's own size.
  ImageBlock copyWith({
    String? id,
    String? src,
    String? alt,
    double? width,
    bool clearWidth = false,
    ImageAlign? align,
  }) => ImageBlock(
    id: id ?? this.id,
    src: src ?? this.src,
    alt: alt ?? this.alt,
    width: clearWidth ? null : (width ?? this.width),
    align: align ?? this.align,
  );

  @override
  bool operator ==(Object other) =>
      other is ImageBlock &&
      other.id == id &&
      other.src == src &&
      other.alt == alt &&
      other.width == width &&
      other.align == align;

  @override
  int get hashCode => Object.hash(id, src, alt, width, align);

  @override
  String toString() {
    final shortSrc = src.length > 40 ? '${src.substring(0, 40)}…' : src;
    return 'ImageBlock($id, $shortSrc, ${align.name}'
        '${width == null ? '' : ', ${width}px'})';
  }
}

/// One cell of a [TableBlock]: its own small list of blocks (paragraphs,
/// with any format, and images; no tables). A cell always has at least one
/// block.
///
/// The cell [id] names the cell itself (operations that add or remove
/// blocks in it use it); positions are always in its blocks, which have
/// ids of their own.
/// Where a table cell's content sits when the row is taller than it.
enum CellVerticalAlign { top, middle, bottom }

final class TableBlockCell {
  /// [rowSpan] and [columnSpan] make a merged cell, covering that many
  /// rows and columns from its own place (see [TableBlock]).
  TableBlockCell({
    required this.id,
    required List<Block> blocks,
    this.rowSpan = 1,
    this.columnSpan = 1,
    int? background,
    this.verticalAlign = CellVerticalAlign.top,
  }) : blocks = List.unmodifiable(blocks),
       background = background == null ? null : background & 0xFFFFFF {
    if (rowSpan < 1 || columnSpan < 1) {
      throw ArgumentError('Cell "$id" spans must be at least 1.');
    }
    if (this.blocks.isEmpty) {
      throw ArgumentError('Table cell "$id" needs at least one block.');
    }
    if (this.blocks.any((b) => b is TableBlock)) {
      throw ArgumentError('Tables cannot be nested (cell "$id").');
    }
  }

  /// A cell with one empty paragraph.
  factory TableBlockCell.empty({
    required String id,
    required String paragraphId,
  }) => TableBlockCell(
    id: id,
    blocks: [ParagraphBlock(id: paragraphId)],
  );

  /// A cell with one paragraph of [content].
  factory TableBlockCell.text(
    String id,
    String paragraphId, [
    InlineText content = InlineText.empty,
  ]) => TableBlockCell(
    id: id,
    blocks: [ParagraphBlock(id: paragraphId, content: content)],
  );

  final String id;
  final List<Block> blocks;

  /// How many rows and columns the cell covers (1 unless it is merged).
  final int rowSpan;
  final int columnSpan;

  /// Its background colour as 0xRRGGBB, or null for none.
  final int? background;

  /// Where its content sits when its row is taller.
  final CellVerticalAlign verticalAlign;

  /// Whether it covers more than its own place.
  bool get isMerged => rowSpan > 1 || columnSpan > 1;

  /// The text of its paragraphs (image descriptions for images), one per
  /// line.
  String get text => blocks
      .map(
        (b) => switch (b) {
          ParagraphBlock() => b.text,
          ImageBlock() => b.alt,
          TableBlock() || DividerBlock() => '',
        },
      )
      .join('\n');

  /// Whether it holds just one empty paragraph.
  bool get isEmpty =>
      blocks.length == 1 &&
      blocks.first is ParagraphBlock &&
      (blocks.first as ParagraphBlock).content.isEmpty;

  /// A copy with the given parts replaced; [clearBackground] removes the
  /// background colour.
  TableBlockCell copyWith({
    String? id,
    List<Block>? blocks,
    int? rowSpan,
    int? columnSpan,
    int? background,
    bool clearBackground = false,
    CellVerticalAlign? verticalAlign,
  }) => TableBlockCell(
    id: id ?? this.id,
    blocks: blocks ?? this.blocks,
    rowSpan: rowSpan ?? this.rowSpan,
    columnSpan: columnSpan ?? this.columnSpan,
    background: clearBackground ? null : (background ?? this.background),
    verticalAlign: verticalAlign ?? this.verticalAlign,
  );

  @override
  bool operator ==(Object other) {
    if (other is! TableBlockCell ||
        other.id != id ||
        other.rowSpan != rowSpan ||
        other.columnSpan != columnSpan ||
        other.background != background ||
        other.verticalAlign != verticalAlign ||
        other.blocks.length != blocks.length) {
      return false;
    }
    for (var i = 0; i < blocks.length; i++) {
      if (other.blocks[i] != blocks[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    id,
    rowSpan,
    columnSpan,
    background,
    verticalAlign,
    Object.hashAll(blocks),
  );

  @override
  String toString() =>
      'TableBlockCell($id${isMerged ? ', ${rowSpan}x$columnSpan' : ''}'
      '${background == null ? '' : ', #${background!.toRadixString(16).padLeft(6, '0')}'}'
      '${verticalAlign == CellVerticalAlign.top ? '' : ', ${verticalAlign.name}'}, '
      '$blocks)';
}

/// A table: rows of [TableBlockCell]s, each holding its own paragraphs and
/// images.
///
/// Typing, deleting, formatting and undo work inside cells as anywhere
/// else; positions in a cell use the ids of the cell's blocks.
///
/// To everything outside it, a table is like an image: positions with the
/// table's own [id] are 0 (just before it) and 1 (just after it), and
/// selecting 0..1 selects the whole table.
///
/// [columnWidths] are in logical pixels, one per column; the table is as
/// wide as their sum (shrunk to fit if the page is narrower). Without
/// them, the table fills the page's width with equal columns.
///
/// Merged cells: a cell with a [TableBlockCell.rowSpan] or
/// [TableBlockCell.columnSpan] over 1 covers the places to its right and
/// below. The cells in those places stay in [rows] (so every row has
/// [columnCount] cells) but are hidden: they hold no positions, [cells]
/// leaves them out, and they should be empty.
final class TableBlock extends Block {
  /// [rows] must be rectangular, with at least one row and one column,
  /// and merged cells must fit in the table without overlapping.
  TableBlock({
    required super.id,
    required List<List<TableBlockCell>> rows,
    this.headerRow = false,
    List<double>? columnWidths,
    this.borderWidth = 1,
    this.borderColor = defaultBorderColor,
    this.cornerRadius = 0,
    this.cellPadding,
  }) : rows = List.unmodifiable(rows.map(List<TableBlockCell>.unmodifiable)),
       columnWidths = columnWidths == null
           ? null
           : List.unmodifiable(columnWidths) {
    if (this.rows.isEmpty || this.rows.first.isEmpty) {
      throw ArgumentError('A table needs at least one row and one column.');
    }
    if (!borderWidth.isFinite || borderWidth < 0) {
      throw ArgumentError('Border width must be 0 or more: $borderWidth.');
    }
    if (!cornerRadius.isFinite || cornerRadius < 0) {
      throw ArgumentError('Corner radius must be 0 or more: $cornerRadius.');
    }
    final padding = cellPadding;
    if (padding != null && (!padding.isFinite || padding < 0)) {
      throw ArgumentError('Cell padding must be 0 or more: $padding.');
    }
    if (this.rows.any((row) => row.length != this.rows.first.length)) {
      throw ArgumentError('Every table row needs the same number of cells.');
    }
    final widths = this.columnWidths;
    if (widths != null) {
      if (widths.length != columnCount) {
        throw ArgumentError(
          'A table with $columnCount columns needs $columnCount column '
          'widths, not ${widths.length}.',
        );
      }
      if (widths.any((w) => !w.isFinite || w <= 0)) {
        throw ArgumentError('Column widths must be positive: $widths.');
      }
    }
    // Which cell shows at each place: row by row, a cell not covered by an
    // earlier one shows itself and covers its span.
    final columns = columnCount;
    final owners = List<int>.filled(rowCount * columns, -1);
    for (var r = 0; r < rowCount; r++) {
      for (var c = 0; c < columns; c++) {
        final cell = this.rows[r][c];
        if (owners[r * columns + c] != -1) {
          if (cell.isMerged) {
            throw ArgumentError(
              'Merged cell "${cell.id}" overlaps another merged cell.',
            );
          }
          continue;
        }
        if (r + cell.rowSpan > rowCount || c + cell.columnSpan > columns) {
          throw ArgumentError('Merged cell "${cell.id}" goes past the table.');
        }
        for (var rr = r; rr < r + cell.rowSpan; rr++) {
          for (var cc = c; cc < c + cell.columnSpan; cc++) {
            if (owners[rr * columns + cc] != -1) {
              throw ArgumentError(
                'Merged cell "${cell.id}" overlaps another merged cell.',
              );
            }
            owners[rr * columns + cc] = r * columns + c;
          }
        }
      }
    }
    _owners = owners;
  }

  /// For each place (row * columnCount + column), the place of the cell
  /// shown there.
  late final List<int> _owners;

  /// The narrowest a column can be made, in logical pixels.
  static const double minColumnWidth = 24;

  /// The colour of a new table's lines: light grey.
  static const int defaultBorderColor = 0xBFBFBF;

  /// An empty [rowCount] × [columnCount] table; [newId] names the table,
  /// each cell and each cell's paragraph.
  factory TableBlock.empty(
    int rowCount,
    int columnCount, {
    required String Function() newId,
    bool headerRow = false,
  }) => TableBlock(
    id: newId(),
    headerRow: headerRow,
    rows: [
      for (var r = 0; r < rowCount; r++)
        [
          for (var c = 0; c < columnCount; c++)
            TableBlockCell.empty(id: newId(), paragraphId: newId()),
        ],
    ],
  );

  final List<List<TableBlockCell>> rows;

  /// Whether the first row holds column titles (`<th>`), shown bold.
  final bool headerRow;

  /// The width of the lines around and between the cells, in logical
  /// pixels (CSS pixels in HTML); 0 for none.
  final double borderWidth;

  /// The lines' colour, 0xRRGGBB.
  final int borderColor;

  /// Whether the table has lines (a [borderWidth] above 0).
  bool get hasBorder => borderWidth > 0;

  /// How round the table's four outer corners are, in logical pixels;
  /// 0 for square.
  final double cornerRadius;

  /// Space between each cell's lines and its content, in logical pixels,
  /// on every side; null for the editor's own (see the Flutter package's
  /// `EditorStyles.tableCellPadding`), and then none is written to HTML.
  final double? cellPadding;

  /// Each column's width in logical pixels, or null for equal columns
  /// across the page.
  final List<double>? columnWidths;

  /// The sum of [columnWidths], or null when they aren't set.
  double? get width => columnWidths?.fold<double>(0, (a, b) => a + b);

  int get rowCount => rows.length;
  int get columnCount => rows.first.length;

  /// The cells that show, row by row: all of them, except those hidden
  /// under merged cells.
  Iterable<TableBlockCell> get cells sync* {
    for (var r = 0; r < rowCount; r++) {
      for (var c = 0; c < columnCount; c++) {
        if (!isCovered(r, c)) yield rows[r][c];
      }
    }
  }

  /// Every cell, hidden ones too, row by row.
  Iterable<TableBlockCell> get allCells => rows.expand((row) => row);

  /// The cell at [row], [column] in [rows] (hidden or not).
  TableBlockCell cellAt(int row, int column) => rows[row][column];

  /// Whether the place [row], [column] is covered by a merged cell that
  /// starts elsewhere.
  bool isCovered(int row, int column) =>
      _owners[row * columnCount + column] != row * columnCount + column;

  /// Where the cell shown at [row], [column] starts.
  (int row, int column) ownerOf(int row, int column) {
    final owner = _owners[row * columnCount + column];
    return (owner ~/ columnCount, owner % columnCount);
  }

  /// The cell shown at [row], [column]: the merged cell covering it, or
  /// the cell itself.
  TableBlockCell cellShownAt(int row, int column) {
    final (r, c) = ownerOf(row, column);
    return rows[r][c];
  }

  /// The cells shown in [row], left to right, with the column each starts
  /// in (a cell merged across rows counts in each of them).
  List<(int column, TableBlockCell cell)> cellsInRow(int row) => [
    for (var c = 0; c < columnCount; c++)
      if (ownerOf(row, c) case (final r0, final c0) when c0 == c)
        (c, rows[r0][c0]),
  ];

  /// The smallest rectangle of places that holds rows [firstRow]..[lastRow]
  /// and columns [firstColumn]..[lastColumn] and doesn't cut through a
  /// merged cell.
  (int firstRow, int lastRow, int firstColumn, int lastColumn) enclose(
    int firstRow,
    int lastRow,
    int firstColumn,
    int lastColumn,
  ) {
    var (r0, r1, c0, c1) = (firstRow, lastRow, firstColumn, lastColumn);
    var changed = true;
    while (changed) {
      changed = false;
      for (var r = r0; r <= r1; r++) {
        for (var c = c0; c <= c1; c++) {
          final (or, oc) = ownerOf(r, c);
          final cell = rows[or][oc];
          final er = or + cell.rowSpan - 1;
          final ec = oc + cell.columnSpan - 1;
          if (or < r0 || oc < c0 || er > r1 || ec > c1) {
            r0 = math.min(r0, or);
            c0 = math.min(c0, oc);
            r1 = math.max(r1, er);
            c1 = math.max(c1, ec);
            changed = true;
          }
        }
      }
    }
    return (r0, r1, c0, c1);
  }

  /// The table made of the rows and columns at [keptRows] and
  /// [keptColumns] (in order, each at most once). A merged cell keeps the
  /// part of its span that is kept and moves to the first kept place it
  /// covered; one with nothing kept is dropped. Column widths follow
  /// their columns.
  TableBlock pick(List<int> keptRows, List<int> keptColumns) {
    final grid = [
      for (final r in keptRows)
        [
          for (final c in keptColumns)
            rows[r][c].isMerged
                ? rows[r][c].copyWith(rowSpan: 1, columnSpan: 1)
                : rows[r][c],
        ],
    ];
    for (var r = 0; r < rowCount; r++) {
      for (var c = 0; c < columnCount; c++) {
        final cell = rows[r][c];
        if (!cell.isMerged || isCovered(r, c)) continue;
        final newRows = [
          for (var i = 0; i < keptRows.length; i++)
            if (keptRows[i] >= r && keptRows[i] < r + cell.rowSpan) i,
        ];
        final newColumns = [
          for (var j = 0; j < keptColumns.length; j++)
            if (keptColumns[j] >= c && keptColumns[j] < c + cell.columnSpan) j,
        ];
        if (newRows.isEmpty || newColumns.isEmpty) continue;
        grid[newRows.first][newColumns.first] = cell.copyWith(
          rowSpan: newRows.length,
          columnSpan: newColumns.length,
        );
      }
    }
    final widths = columnWidths;
    return TableBlock(
      id: id,
      headerRow: headerRow,
      borderWidth: borderWidth,
      borderColor: borderColor,
      cornerRadius: cornerRadius,
      cellPadding: cellPadding,
      rows: grid,
      columnWidths: widths == null
          ? null
          : [for (final c in keptColumns) widths[c]],
    );
  }

  /// A copy with [newRow] inserted before row [at] (or at the end). Merged
  /// cells that reach across that line grow by a row and hide the new
  /// cells under them.
  TableBlock withRowAt(int at, List<TableBlockCell> newRow) {
    RangeError.checkValueInInterval(at, 0, rowCount, 'at');
    if (newRow.length != columnCount) {
      throw ArgumentError('A new row needs $columnCount cells.');
    }
    final grid = [
      for (final row in rows) [...row],
    ]..insert(at, newRow);
    for (var r = 0; r < at; r++) {
      for (var c = 0; c < columnCount; c++) {
        final cell = rows[r][c];
        if (!isCovered(r, c) && r + cell.rowSpan > at) {
          grid[r][c] = cell.copyWith(rowSpan: cell.rowSpan + 1);
        }
      }
    }
    return copyWith(rows: grid);
  }

  /// A copy with [newColumn] (one cell per row) inserted before column [at]
  /// (or at the end), [width] wide when the table has column widths.
  /// Merged cells that reach across that line grow by a column.
  TableBlock withColumnAt(
    int at,
    List<TableBlockCell> newColumn, {
    List<double>? columnWidths,
  }) {
    RangeError.checkValueInInterval(at, 0, columnCount, 'at');
    if (newColumn.length != rowCount) {
      throw ArgumentError('A new column needs $rowCount cells.');
    }
    final grid = [
      for (var r = 0; r < rowCount; r++)
        [...rows[r].take(at), newColumn[r], ...rows[r].skip(at)],
    ];
    for (var r = 0; r < rowCount; r++) {
      for (var c = 0; c < at; c++) {
        final cell = rows[r][c];
        if (!isCovered(r, c) && c + cell.columnSpan > at) {
          grid[r][c] = cell.copyWith(columnSpan: cell.columnSpan + 1);
        }
      }
    }
    return copyWith(rows: grid, columnWidths: columnWidths);
  }

  @override
  int get length => 1;

  /// A copy with the cell that has [cell]'s id replaced by [cell].
  TableBlock withCell(TableBlockCell cell) => copyWith(
    rows: [
      for (final row in rows) [for (final c in row) c.id == cell.id ? cell : c],
    ],
  );

  /// A copy with the given parts replaced; [clearColumnWidths] goes back to
  /// equal columns across the page. Changing the number of columns needs
  /// new [columnWidths] (or [clearColumnWidths]) when widths are set.
  TableBlock copyWith({
    String? id,
    List<List<TableBlockCell>>? rows,
    bool? headerRow,
    List<double>? columnWidths,
    bool clearColumnWidths = false,
    double? borderWidth,
    int? borderColor,
    double? cornerRadius,
    double? cellPadding,
    bool clearCellPadding = false,
  }) => TableBlock(
    id: id ?? this.id,
    rows: rows ?? this.rows,
    headerRow: headerRow ?? this.headerRow,
    borderWidth: borderWidth ?? this.borderWidth,
    borderColor: borderColor ?? this.borderColor,
    cornerRadius: cornerRadius ?? this.cornerRadius,
    cellPadding: clearCellPadding ? null : (cellPadding ?? this.cellPadding),
    columnWidths: clearColumnWidths
        ? null
        : (columnWidths ?? this.columnWidths),
  );

  @override
  bool operator ==(Object other) {
    if (other is! TableBlock ||
        other.id != id ||
        other.headerRow != headerRow ||
        other.borderWidth != borderWidth ||
        other.borderColor != borderColor ||
        other.cornerRadius != cornerRadius ||
        other.cellPadding != cellPadding ||
        !_doublesEqual(other.columnWidths, columnWidths) ||
        other.rowCount != rowCount ||
        other.columnCount != columnCount) {
      return false;
    }
    for (var r = 0; r < rowCount; r++) {
      for (var c = 0; c < columnCount; c++) {
        if (other.rows[r][c] != rows[r][c]) return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    id,
    headerRow,
    borderWidth,
    borderColor,
    cornerRadius,
    cellPadding,
    Object.hashAll(columnWidths ?? const []),
    Object.hashAll(allCells),
  );

  @override
  String toString() =>
      'TableBlock($id, ${rowCount}x$columnCount'
      '${headerRow ? ', header' : ''}'
      '${columnWidths == null ? '' : ', widths $columnWidths'}'
      '${borderWidth == 1 && borderColor == defaultBorderColor ? '' : ', border $borderWidth #${borderColor.toRadixString(16).padLeft(6, '0')}'}'
      '${cornerRadius == 0 ? '' : ', radius $cornerRadius'}'
      '${cellPadding == null ? '' : ', padding $cellPadding'}, '
      '${rows.map((r) => r.map((c) => c.text).toList()).toList()})';
}

/// The number shown for each numbered list item (null for other blocks).
///
/// Numbering counts consecutive numbered items at the same level; deeper
/// items don't interrupt it, and any non-list block (or a bullet item at
/// the same level) restarts it.
List<int?> listOrdinals(List<Block> blocks) {
  final counters = <int, int>{};
  return [
    for (final block in blocks)
      switch (block) {
        ParagraphBlock(type: BlockType.numberedList, :final indent) => () {
          counters.removeWhere((level, _) => level > indent);
          return counters[indent] = (counters[indent] ?? 0) + 1;
        }(),
        ParagraphBlock(type: BlockType.bulletList, :final indent) => () {
          counters.removeWhere((level, _) => level >= indent);
          return null;
        }(),
        _ => () {
          counters.clear();
          return null;
        }(),
      },
  ];
}

bool _doublesEqual(List<double>? a, List<double>? b) {
  if (a == null || b == null) return a == b;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
