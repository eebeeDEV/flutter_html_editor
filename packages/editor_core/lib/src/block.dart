import 'inline_text.dart';

/// A top-level unit of a [Document]: a paragraph (heading, list item, ...),
/// an image or a table.
///
/// Blocks are immutable. Every block has an [id] that is unique within its
/// document and stays stable across edits, so positions, selections and
/// undo history can refer to blocks without depending on their index.
sealed class Block {
  const Block({required this.id});

  final String id;

  /// Number of caret steps inside the block. Positions in the block go from
  /// 0 to [length]: for text, UTF-16 offsets; for an image or a table
  /// (length 1), 0 is just before it and 1 just after it.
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
  quote,
  codeBlock;

  bool get isList => this == bulletList || this == numberedList;
  bool get isHeading =>
      this == heading1 || this == heading2 || this == heading3;
}

/// A text block's type and list nesting level.
///
/// Lists are flat, like in most editors' internal models: each list item is
/// its own block, and nesting is just [indent]. That keeps every edit (split,
/// merge, indent) a simple per-block change; the HTML serializer rebuilds
/// nested `<ul>`/`<ol>` from it.
final class BlockFormat {
  const BlockFormat(
    this.type, [
    this.indent = 0,
    this.alignment = BlockAlignment.left,
  ]);

  static const paragraph = BlockFormat(BlockType.paragraph);

  /// Deepest list nesting supported.
  static const maxIndent = 6;

  final BlockType type;

  /// List nesting level, 0 = top level. Always 0 for non-list types.
  final int indent;

  /// How the block's lines sit horizontally.
  final BlockAlignment alignment;

  /// A copy with the given parts replaced. Changing the type keeps the
  /// alignment, so a centered paragraph stays centered as a heading.
  BlockFormat copyWith({
    BlockType? type,
    int? indent,
    BlockAlignment? alignment,
  }) => BlockFormat(
    type ?? this.type,
    indent ?? this.indent,
    alignment ?? this.alignment,
  );

  @override
  bool operator ==(Object other) =>
      other is BlockFormat &&
      other.type == type &&
      other.indent == indent &&
      other.alignment == alignment;

  @override
  int get hashCode => Object.hash(type, indent, alignment);

  @override
  String toString() {
    final base = indent == 0 ? type.name : '${type.name}[$indent]';
    return alignment == BlockAlignment.left ? base : '$base ${alignment.name}';
  }
}

/// How a text block's lines sit horizontally (CSS `text-align`).
enum BlockAlignment { left, center, right, justify }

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

/// Where an [ImageBlock] sits horizontally.
enum ImageAlign { left, center, right }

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
final class TableBlockCell {
  TableBlockCell({required this.id, required List<Block> blocks})
    : blocks = List.unmodifiable(blocks) {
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
  }) => TableBlockCell(id: id, blocks: [ParagraphBlock(id: paragraphId)]);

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

  /// The text of its paragraphs (image descriptions for images), one per
  /// line.
  String get text => blocks
      .map(
        (b) => switch (b) {
          ParagraphBlock() => b.text,
          ImageBlock() => b.alt,
          TableBlock() => '',
        },
      )
      .join('\n');

  /// Whether it holds just one empty paragraph.
  bool get isEmpty =>
      blocks.length == 1 &&
      blocks.first is ParagraphBlock &&
      (blocks.first as ParagraphBlock).content.isEmpty;

  TableBlockCell copyWith({String? id, List<Block>? blocks}) =>
      TableBlockCell(id: id ?? this.id, blocks: blocks ?? this.blocks);

  @override
  bool operator ==(Object other) {
    if (other is! TableBlockCell ||
        other.id != id ||
        other.blocks.length != blocks.length) {
      return false;
    }
    for (var i = 0; i < blocks.length; i++) {
      if (other.blocks[i] != blocks[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(id, Object.hashAll(blocks));

  @override
  String toString() => 'TableBlockCell($id, $blocks)';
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
final class TableBlock extends Block {
  /// [rows] must be rectangular, with at least one row and one column.
  TableBlock({
    required super.id,
    required List<List<TableBlockCell>> rows,
    this.headerRow = false,
    List<double>? columnWidths,
  }) : rows = List.unmodifiable(rows.map(List<TableBlockCell>.unmodifiable)),
       columnWidths = columnWidths == null
           ? null
           : List.unmodifiable(columnWidths) {
    if (this.rows.isEmpty || this.rows.first.isEmpty) {
      throw ArgumentError('A table needs at least one row and one column.');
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
  }

  /// The narrowest a column can be made, in logical pixels.
  static const double minColumnWidth = 24;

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

  /// Each column's width in logical pixels, or null for equal columns
  /// across the page.
  final List<double>? columnWidths;

  /// The sum of [columnWidths], or null when they aren't set.
  double? get width => columnWidths?.fold<double>(0, (a, b) => a + b);

  int get rowCount => rows.length;
  int get columnCount => rows.first.length;

  /// All cells, row by row.
  Iterable<TableBlockCell> get cells => rows.expand((row) => row);

  TableBlockCell cellAt(int row, int column) => rows[row][column];

  @override
  int get length => 1;

  /// A copy with the cell that has [cell]'s id replaced by [cell].
  TableBlock withCell(TableBlockCell cell) => copyWith(
    rows: [
      for (final row in rows)
        [for (final c in row) c.id == cell.id ? cell : c],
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
  }) => TableBlock(
    id: id ?? this.id,
    rows: rows ?? this.rows,
    headerRow: headerRow ?? this.headerRow,
    columnWidths: clearColumnWidths
        ? null
        : (columnWidths ?? this.columnWidths),
  );

  @override
  bool operator ==(Object other) {
    if (other is! TableBlock ||
        other.id != id ||
        other.headerRow != headerRow ||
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
    Object.hashAll(columnWidths ?? const []),
    Object.hashAll(cells),
  );

  @override
  String toString() =>
      'TableBlock($id, ${rowCount}x$columnCount'
      '${headerRow ? ', header' : ''}'
      '${columnWidths == null ? '' : ', widths $columnWidths'}, '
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
