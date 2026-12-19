import 'block.dart';
import 'position.dart';

/// An immutable, ordered list of [Block]s.
///
/// A document always contains at least one block, and ids are unique:
/// block ids, table cell ids and the ids of blocks inside cells together.
/// All edits go through `Operation`s, which return a new [Document].
///
/// Blocks inside table cells work with [blockById], [paragraph],
/// [contains] and [replaceBlock] like any other; [indexOf] gives the index
/// of their table. [siblingsOf] and [indexInParent] give their place in
/// their cell (or in the document for top-level blocks). Positions are
/// ordered row by row through a table, between its "before" (0) and
/// "after" (1) positions.
final class Document {
  Document(Iterable<Block> blocks) : blocks = List.unmodifiable(blocks) {
    if (this.blocks.isEmpty) {
      throw ArgumentError('A document needs at least one block.');
    }
    if (_index.length != this.blocks.length) {
      throw ArgumentError('Block ids must be unique.');
    }
    // Cells and the blocks in them, hidden cells (under merged ones) too.
    final ids = <String>{..._index.keys};
    for (final block in this.blocks) {
      if (block is! TableBlock) continue;
      for (final cell in block.allCells) {
        if (!ids.add(cell.id) || !cell.blocks.every((b) => ids.add(b.id))) {
          throw ArgumentError('Block ids must be unique.');
        }
      }
    }
    _allIds = ids;
  }

  /// [blocks] with the same ids in the same places as [shape]'s, only
  /// their contents changed (paragraph text or format, an image): the id
  /// lookups are shared instead of built again, which keeps edits fast in
  /// long documents.
  Document._sameShape(Iterable<Block> blocks, Document shape)
    : blocks = List.unmodifiable(blocks) {
    _allIds = shape._allIds;
    _indexCache = shape._index;
    _cellsCache = shape._cells;
    _nestedCache = shape._nested;
    _leafIndexCache = shape._leafIndexCache;
  }

  /// A document with one empty paragraph.
  factory Document.empty({String blockId = 'b0'}) =>
      Document([ParagraphBlock(id: blockId)]);

  /// One paragraph per line of [text].
  factory Document.fromPlainText(
    String text, {
    required String Function() newId,
  }) => Document([
    for (final line in text.split('\n'))
      ParagraphBlock(id: newId(), text: line),
  ]);

  final List<Block> blocks;

  /// Every id in use: blocks, cells, and blocks in cells (hidden ones too).
  late final Set<String> _allIds;

  Map<String, int>? _indexCache;
  Map<String, int> get _index =>
      _indexCache ??= {for (var i = 0; i < blocks.length; i++) blocks[i].id: i};

  /// Table cells by cell id.
  Map<String, CellLocation>? _cellsCache;
  Map<String, CellLocation> get _cells => _cellsCache ??= {
    for (var i = 0; i < blocks.length; i++)
      if (blocks[i] case final TableBlock table)
        for (var r = 0; r < table.rowCount; r++)
          for (var c = 0; c < table.columnCount; c++)
            table.cellAt(r, c).id: CellLocation(i, r, c),
  };

  /// Blocks inside table cells by id: their cell and index in it. Cells
  /// hidden under merged cells are left out: they hold no positions.
  Map<String, (CellLocation, int)>? _nestedCache;
  Map<String, (CellLocation, int)> get _nested => _nestedCache ??= {
    for (final location in _cells.values)
      if (!(blocks[location.tableIndex] as TableBlock).isCovered(
        location.row,
        location.column,
      ))
        for (final (k, block) in _cellAt(location).blocks.indexed)
          block.id: (location, k),
  };

  TableBlockCell _cellAt(CellLocation l) =>
      (blocks[l.tableIndex] as TableBlock).cellAt(l.row, l.column);

  /// Every block that holds positions other than a table's edges, in
  /// document order: top-level paragraphs and images, and the blocks in
  /// each table's cells, row by row.
  late final List<Block> leaves = [
    for (final block in blocks)
      if (block is TableBlock)
        for (final cell in block.cells) ...cell.blocks
      else
        block,
  ];

  Map<String, int>? _leafIndexCache;
  Map<String, int> get _leafIndex => _leafIndexCache ??= {
    for (var i = 0; i < leaves.length; i++) leaves[i].id: i,
  };

  /// Index of block [blockId] in [leaves].
  int leafIndexOf(String blockId) {
    final i = _leafIndex[blockId];
    if (i == null) throw StateError('No text or image block "$blockId".');
    return i;
  }

  /// Number of top-level blocks.
  int get length => blocks.length;

  /// Whether a block (top-level or inside a table cell) with [blockId]
  /// exists. Cell ids are not blocks.
  bool contains(String blockId) =>
      _index.containsKey(blockId) || _nested.containsKey(blockId);

  /// Index of the top-level block [blockId]; for a block in a table cell,
  /// of its table.
  int indexOf(String blockId) {
    final i = _index[blockId] ?? _nested[blockId]?.$1.tableIndex;
    if (i == null) throw StateError('No block with id "$blockId".');
    return i;
  }

  /// The block (top-level or inside a table cell) with [blockId].
  Block blockById(String blockId) {
    final i = _index[blockId];
    if (i != null) return blocks[i];
    final nested = _nested[blockId];
    if (nested == null) throw StateError('No block with id "$blockId".');
    return _cellAt(nested.$1).blocks[nested.$2];
  }

  /// Whether [id] is used by a block or a table cell.
  bool isIdTaken(String id) => _allIds.contains(id);

  /// Whether [blockId] is a block inside a table cell.
  bool isInCell(String blockId) => _nested.containsKey(blockId);

  /// Where the cell of block [blockId] is, or null if it isn't in a cell.
  CellLocation? cellLocation(String blockId) => _nested[blockId]?.$1;

  /// The cell that holds block [blockId], or null.
  TableBlockCell? cellOf(String blockId) {
    final nested = _nested[blockId];
    return nested == null ? null : _cellAt(nested.$1);
  }

  /// The table cell with id [cellId].
  TableBlockCell cellById(String cellId) {
    final location = _cells[cellId];
    if (location == null) throw StateError('No table cell "$cellId".');
    return _cellAt(location);
  }

  /// The table that holds block [blockId] in one of its cells, or null.
  TableBlock? tableOfCell(String blockId) {
    final nested = _nested[blockId];
    return nested == null ? null : blocks[nested.$1.tableIndex] as TableBlock;
  }

  /// The id of the cell that holds block [blockId]; null for a top-level
  /// block.
  String? parentOf(String blockId) => cellOf(blockId)?.id;

  /// The blocks of cell [cellId], or the top-level blocks for null.
  List<Block> blocksIn(String? cellId) =>
      cellId == null ? blocks : cellById(cellId).blocks;

  /// The blocks next to which [blockId] sits: its cell's, or the top-level
  /// blocks.
  List<Block> siblingsOf(String blockId) =>
      cellOf(blockId)?.blocks ?? (contains(blockId) ? blocks : _missing(blockId));

  /// Index of [blockId] among [siblingsOf] it.
  int indexInParent(String blockId) =>
      _nested[blockId]?.$2 ?? _index[blockId] ?? _missing(blockId);

  static Never _missing(String blockId) =>
      throw StateError('No block with id "$blockId".');

  /// The table with [blockId]; throws if that block is not a table.
  TableBlock table(String blockId) {
    final block = blockById(blockId);
    if (block is! TableBlock) {
      throw StateError('Block "$blockId" is not a table.');
    }
    return block;
  }

  ParagraphBlock paragraph(String blockId) {
    final block = blockById(blockId);
    if (block is! ParagraphBlock) {
      throw StateError('Block "$blockId" is not a paragraph.');
    }
    return block;
  }

  /// The image with [blockId]; throws if that block is not an image.
  ImageBlock image(String blockId) {
    final block = blockById(blockId);
    if (block is! ImageBlock) {
      throw StateError('Block "$blockId" is not an image.');
    }
    return block;
  }

  /// A copy with the block (anywhere, also in a table cell) that has
  /// [block]'s id replaced.
  Document replaceBlock(Block block) => replaceBlocks([block]);

  /// Replaces several blocks at once, each by the one with its id (as
  /// [replaceBlock], but building one document). When none of them is or
  /// was a table, the ids stay where they were and the new document
  /// shares this one's id lookups.
  Document replaceBlocks(Iterable<Block> replacements) {
    final top = [...blocks];
    // Per table: its changed cells' blocks.
    final cells = <int, Map<String, List<Block>>>{};
    var sameShape = true;
    for (final block in replacements) {
      final location = _nested[block.id];
      if (location == null) {
        final i = indexOf(block.id);
        if (top[i] is TableBlock || block is TableBlock) sameShape = false;
        top[i] = block;
        continue;
      }
      if (block is TableBlock) {
        throw ArgumentError('Tables cannot be nested ("${block.id}").');
      }
      final (cell, k) = location;
      final cellBlocks = cells
          .putIfAbsent(cell.tableIndex, () => {})
          .putIfAbsent(_cellAt(cell).id, () => [..._cellAt(cell).blocks]);
      cellBlocks[k] = block;
    }
    for (final MapEntry(key: i, value: changed) in cells.entries) {
      var table = top[i] as TableBlock;
      for (final MapEntry(key: cellId, value: cellBlocks) in changed.entries) {
        final location = _cells[cellId]!;
        table = table.withCell(
          table
              .cellAt(location.row, location.column)
              .copyWith(blocks: cellBlocks),
        );
      }
      top[i] = table;
    }
    return sameShape ? Document._sameShape(top, this) : Document(top);
  }

  /// Inserts [block] at [index] among the top-level blocks, or among the
  /// blocks of cell [cellId].
  Document insertBlock(int index, Block block, {String? cellId}) {
    final list = blocksIn(cellId);
    RangeError.checkValueInInterval(index, 0, list.length, 'index');
    final updated = [...list.take(index), block, ...list.skip(index)];
    return cellId == null
        ? Document(updated)
        : _withCell(cellById(cellId).copyWith(blocks: updated));
  }

  /// Removes the block at [index] among the top-level blocks, or among the
  /// blocks of cell [cellId].
  Document removeBlockAt(int index, {String? cellId}) {
    final list = blocksIn(cellId);
    RangeError.checkValidIndex(index, list, 'index');
    final updated = [...list.take(index), ...list.skip(index + 1)];
    return cellId == null
        ? Document(updated)
        : _withCell(cellById(cellId).copyWith(blocks: updated));
  }

  Document _withCell(TableBlockCell cell) {
    final i = _cells[cell.id]!.tableIndex;
    final table = (blocks[i] as TableBlock).withCell(cell);
    return Document([...blocks.take(i), table, ...blocks.skip(i + 1)]);
  }

  /// Negative if [a] comes before [b], zero if equal, positive if after.
  /// Inside a table: before it (offset 0), then the cells row by row (each
  /// cell's blocks in order), then after it (offset 1).
  int compare(DocPosition a, DocPosition b) {
    final byBlock = indexOf(a.blockId).compareTo(indexOf(b.blockId));
    if (byBlock != 0) return byBlock;
    if (a.blockId == b.blockId) return a.offset.compareTo(b.offset);
    // Two positions in the same table.
    int rank(DocPosition p) {
      if (!_nested.containsKey(p.blockId)) {
        return p.offset == 0 ? -1 : 1 << 30;
      }
      return _leafIndex[p.blockId]!;
    }

    return rank(a).compareTo(rank(b));
  }

  /// The rectangle of cells selected when [selection] goes from one cell to
  /// another cell of the same table; null otherwise (also within one cell).
  CellRange? cellRange(DocSelection selection) {
    final a = _nested[selection.base.blockId]?.$1;
    final b = _nested[selection.extent.blockId]?.$1;
    if (a == null || b == null || a.tableIndex != b.tableIndex) return null;
    if (a == b) return null;
    return CellRange.around(
      blocks[a.tableIndex] as TableBlock,
      a.row < b.row ? a.row : b.row,
      a.row < b.row ? b.row : a.row,
      a.column < b.column ? a.column : b.column,
      a.column < b.column ? b.column : a.column,
    );
  }

  /// [selection] adjusted so it never has one end inside a table and the
  /// other outside it (or on the table itself): that end moves to the
  /// table's edge, so the whole table is selected, like an image.
  DocSelection normalizeSelection(DocSelection selection) {
    var base = selection.base;
    var extent = selection.extent;
    final baseCell = _nested[base.blockId]?.$1;
    final extentCell = _nested[extent.blockId]?.$1;
    if (baseCell != null &&
        extentCell != null &&
        baseCell.tableIndex == extentCell.tableIndex) {
      return selection; // Inside one table.
    }
    if (baseCell == null && extentCell == null) return selection;
    final forward = compare(base, extent) <= 0;
    // An end in a cell goes to its table's far edge: the start of the
    // selection to "before the table", the end to "after the table".
    DocPosition edge(CellLocation cell, bool isStart) =>
        DocPosition(blocks[cell.tableIndex].id, isStart ? 0 : 1);
    if (baseCell != null) base = edge(baseCell, forward);
    if (extentCell != null) extent = edge(extentCell, !forward);
    return DocSelection(base: base, extent: extent);
  }

  /// The [selection]'s endpoints in document order.
  (DocPosition start, DocPosition end) ordered(DocSelection selection) =>
      compare(selection.base, selection.extent) <= 0
      ? (selection.base, selection.extent)
      : (selection.extent, selection.base);

  /// Whether [position] points at an existing block and a valid offset.
  bool isValid(DocPosition position) {
    if (!contains(position.blockId)) return false;
    final block = blockById(position.blockId);
    return position.offset >= 0 && position.offset <= block.length;
  }

  DocPosition get start => DocPosition(blocks.first.id, 0);

  DocPosition get end {
    final last = blocks.last;
    return DocPosition(last.id, last.length);
  }

  String toPlainText() => blocks
      .map(
        (b) => switch (b) {
          ParagraphBlock() => b.text,
          ImageBlock() => b.alt,
          DividerBlock() => '',
          TableBlock() => b.rows
              .map(
                (row) => row
                    .map((c) => c.text.replaceAll('\n', ' '))
                    .join('\t'),
              )
              .join('\n'),
        },
      )
      .join('\n');

  @override
  bool operator ==(Object other) =>
      other is Document && _listEquals(other.blocks, blocks);

  @override
  int get hashCode => Object.hashAll(blocks);

  @override
  String toString() => 'Document($blocks)';
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Where a table cell is: its table's index among the document's blocks,
/// and its row and column.
final class CellLocation {
  const CellLocation(this.tableIndex, this.row, this.column);

  final int tableIndex;
  final int row;
  final int column;

  @override
  bool operator ==(Object other) =>
      other is CellLocation &&
      other.tableIndex == tableIndex &&
      other.row == row &&
      other.column == column;

  @override
  int get hashCode => Object.hash(tableIndex, row, column);

  @override
  String toString() => 'CellLocation($tableIndex, $row, $column)';
}

/// A rectangle of cells in [table]: rows [firstRow]..[lastRow] and columns
/// [firstColumn]..[lastColumn], inclusive.
final class CellRange {
  /// The rectangle as given; see [CellRange.around] for one that holds
  /// merged cells whole.
  const CellRange(
    this.table,
    this.firstRow,
    this.lastRow,
    this.firstColumn,
    this.lastColumn,
  );

  /// The smallest rectangle that holds the given rows and columns and every
  /// merged cell it touches whole.
  factory CellRange.around(
    TableBlock table,
    int firstRow,
    int lastRow,
    int firstColumn,
    int lastColumn,
  ) {
    final (r0, r1, c0, c1) = table.enclose(
      firstRow,
      lastRow,
      firstColumn,
      lastColumn,
    );
    return CellRange(table, r0, r1, c0, c1);
  }

  final TableBlock table;
  final int firstRow;
  final int lastRow;
  final int firstColumn;
  final int lastColumn;

  /// The cells shown in it (not those hidden under merged cells), row by
  /// row.
  Iterable<TableBlockCell> get cells sync* {
    for (var r = firstRow; r <= lastRow; r++) {
      for (var c = firstColumn; c <= lastColumn; c++) {
        if (!table.isCovered(r, c)) yield table.cellAt(r, c);
      }
    }
  }

  /// Whether it is a single cell (merged or not).
  bool get isSingleCell {
    final (r, c) = table.ownerOf(lastRow, lastColumn);
    return r == firstRow && c == firstColumn;
  }

  bool contains(int row, int column) =>
      row >= firstRow &&
      row <= lastRow &&
      column >= firstColumn &&
      column <= lastColumn;
}
