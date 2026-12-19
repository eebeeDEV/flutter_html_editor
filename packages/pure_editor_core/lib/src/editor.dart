import 'block.dart';
import 'document.dart';
import 'find.dart';
import 'history.dart';
import 'html/html_parser.dart';
import 'html/html_serializer.dart';
import 'inline_text.dart';
import 'operation.dart';
import 'position.dart';
import 'grapheme.dart';
import 'text_boundaries.dart';
import 'transaction.dart';

/// The editing engine: holds the current [document] and [selection] and
/// turns user commands (type, delete, newline, undo, ...) into
/// [Transaction]s.
///
/// UI-independent: the Flutter layer calls these commands from keyboard and
/// IME events and re-renders when listeners fire.
class Editor {
  Editor({
    Document? document,
    DocSelection? selection,
    UndoHistory? history,
    DateTime Function()? clock,
    this.markdownShortcuts = true,
  }) : _document = document ?? Document.empty(),
       _history = history ?? UndoHistory(),
       _clock = clock ?? DateTime.now {
    _selection = selection ?? DocSelection.collapsed(_document.start);
    _checkSelection(_selection);
    _selection = _document.normalizeSelection(_selection);
  }

  Document _document;
  late DocSelection _selection;
  final UndoHistory _history;
  final DateTime Function() _clock;

  /// Whether typing "# ", "- ", "1. ", "> ", "[] " ... at the start of a
  /// paragraph turns it into a heading, list item, quote or checklist item;
  /// and whether Enter after "---" alone on a line makes a horizontal line
  /// (as in Word).
  final bool markdownShortcuts;
  final List<void Function()> _listeners = [];
  int _nextId = 1;

  /// Marks chosen with the caret collapsed (e.g. Cmd+B before typing);
  /// they apply to the next typed text. Cleared when the caret moves.
  Set<Mark>? _typingMarks;

  Document get document => _document;
  DocSelection get selection => _selection;
  bool get canUndo => _history.canUndo;
  bool get canRedo => _history.canRedo;

  // ---------------------------------------------------------------------------
  // Listeners

  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    for (final listener in List.of(_listeners)) {
      listener();
    }
  }

  // ---------------------------------------------------------------------------
  // Selection

  /// Moves the caret or selection. Does not create an undo step, but ends
  /// the current typing group.
  ///
  /// A selection with one end in a table cell and the other outside the
  /// table is widened to the whole table (see
  /// [Document.normalizeSelection]).
  void setSelection(DocSelection selection) {
    _checkSelection(selection);
    // Never inside a character (an emoji sequence, an accented letter).
    selection = DocSelection(
      base: _snapped(selection.base),
      extent: _snapped(selection.extent),
    );
    selection = _document.normalizeSelection(selection);
    if (selection == _selection) return;
    _selection = selection;
    _typingMarks = null;
    _history.breakGroup();
    _notify();
  }

  /// The input method committed or cancelled its composition: the next
  /// edit is a new undo step.
  void endComposition() => _history.endComposition();

  void selectAll() =>
      setSelection(DocSelection(base: _document.start, extent: _document.end));

  /// Moves the caret one character left; at the start of a block, to the
  /// end of the previous one. With [extend], grows the selection instead.
  /// Without [extend], a non-collapsed selection collapses to its start.
  void moveLeft({bool extend = false}) {
    if (!extend && !_selection.isCollapsed) {
      setSelection(DocSelection.collapsed(_document.ordered(_selection).$1));
      return;
    }
    final target = _positionBefore(_selection.extent) ?? _selection.extent;
    setSelection(_moveExtent(target, extend));
  }

  /// Mirror of [moveLeft].
  void moveRight({bool extend = false}) {
    if (!extend && !_selection.isCollapsed) {
      setSelection(DocSelection.collapsed(_document.ordered(_selection).$2));
      return;
    }
    final target = _positionAfter(_selection.extent) ?? _selection.extent;
    setSelection(_moveExtent(target, extend));
  }

  /// Moves one word left (Alt+Left on macOS, Ctrl+Left elsewhere): to the
  /// start of the word before the caret, else into the previous block.
  /// Without [extend], a selection starts the move from its start.
  void moveWordLeft({bool extend = false}) {
    final from = !extend && !_selection.isCollapsed
        ? _document.ordered(_selection).$1
        : _selection.extent;
    setSelection(_moveExtent(_wordBefore(from) ?? from, extend));
  }

  /// Mirror of [moveWordLeft].
  void moveWordRight({bool extend = false}) {
    final from = !extend && !_selection.isCollapsed
        ? _document.ordered(_selection).$2
        : _selection.extent;
    setSelection(_moveExtent(_wordAfter(from) ?? from, extend));
  }

  /// To the start of the document; with [extend], selects up to it.
  void moveToDocumentStart({bool extend = false}) =>
      setSelection(_moveExtent(_document.start, extend));

  /// To the end of the document; with [extend], selects up to it.
  void moveToDocumentEnd({bool extend = false}) =>
      setSelection(_moveExtent(_document.end, extend));

  DocPosition? _wordBefore(DocPosition p) {
    final block = _document.blockById(p.blockId);
    if (block is ParagraphBlock && p.offset > 0) {
      return p.copyWith(offset: previousWordBoundary(block.text, p.offset));
    }
    return _positionBefore(p);
  }

  DocPosition? _wordAfter(DocPosition p) {
    final block = _document.blockById(p.blockId);
    if (block is ParagraphBlock && p.offset < block.length) {
      return p.copyWith(offset: nextWordBoundary(block.text, p.offset));
    }
    return _positionAfter(p);
  }

  /// Moves the caret to [offset] in the previous block, or to the document
  /// start in the first block. A layout-aware version (same x, previous
  /// visual line) belongs in the UI layer, which knows where lines wrap.
  /// In a table cell: to the previous block in the cell, else to the cell
  /// above, or before the table from the first row.
  void moveToPreviousBlock({bool extend = false}) {
    final extent = _selection.extent;
    final k = _document.indexInParent(extent.blockId);
    final cell = _document.cellLocation(extent.blockId);
    final DocPosition target;
    if (cell != null && k > 0) {
      target = _clampedIn(
        _document.siblingsOf(extent.blockId)[k - 1],
        extent.offset,
      );
    } else if (cell != null) {
      final table = _document.blocks[cell.tableIndex] as TableBlock;
      target = cell.row == 0
          ? DocPosition(table.id, 0)
          : _clampedIn(
              table.cellShownAt(cell.row - 1, cell.column).blocks.last,
              extent.offset,
            );
    } else {
      target = k == 0
          ? _document.start
          : _clampedPosition(k - 1, extent.offset);
    }
    setSelection(_moveExtent(target, extend));
  }

  /// Mirror of [moveToPreviousBlock].
  void moveToNextBlock({bool extend = false}) {
    final extent = _selection.extent;
    final siblings = _document.siblingsOf(extent.blockId);
    final k = _document.indexInParent(extent.blockId);
    final cell = _document.cellLocation(extent.blockId);
    final DocPosition target;
    if (cell != null && k < siblings.length - 1) {
      target = _clampedIn(siblings[k + 1], extent.offset);
    } else if (cell != null) {
      final table = _document.blocks[cell.tableIndex] as TableBlock;
      // Below a merged cell: the row after its last.
      final below = cell.row + table.cellAt(cell.row, cell.column).rowSpan;
      target = below >= table.rowCount
          ? DocPosition(table.id, 1)
          : _clampedIn(
              table.cellShownAt(below, cell.column).blocks.first,
              extent.offset,
            );
    } else {
      target = k == _document.length - 1
          ? _document.end
          : _clampedPosition(k + 1, extent.offset);
    }
    setSelection(_moveExtent(target, extend));
  }

  // ---------------------------------------------------------------------------
  // Editing commands

  /// Types [text] at the caret, replacing the selection if there is one.
  /// Line breaks in [text] split the paragraph; a single line break follows
  /// the Enter rules of [insertNewline]. In a table cell, the new
  /// paragraphs stay in the cell.
  void insertText(String text) {
    if (text.isEmpty && _selection.isCollapsed) return;
    if (text == '\n' && _selection.isCollapsed && _enterSpecialCase()) return;
    final marks = typingMarks;
    final tx = _TransactionBuilder(this);
    var caret = tx.textCaret(tx.deleteSelection());
    final lines = text.split('\n');
    for (var i = 0; i < lines.length; i++) {
      if (i > 0) caret = tx.split(caret, _formatAfterSplit(tx, caret));
      if (lines[i].isNotEmpty) {
        tx.add(
          InsertText(
            caret.blockId,
            caret.offset,
            InlineText.plain(lines[i], marks),
          ),
        );
        caret = caret.copyWith(offset: caret.offset + lines[i].length);
      }
    }
    final kind = lines.length == 1 && _selection.isCollapsed
        ? EditKind.typing
        : EditKind.other;
    tx.commit(DocSelection.collapsed(caret), kind);
    if (text == ' ' && markdownShortcuts) _applyMarkdownShortcut();
  }

  /// Inserts [blocks] (content and format; their ids are ignored) at the
  /// caret, replacing the selection, as one undo step. The first block's
  /// text joins the text before the caret, the last joins the text after
  /// it; if the caret's block is empty it takes the first block's format.
  /// This is what paste and "load HTML" use:
  /// `editor.insertContent(parseHtml(html).blocks)`.
  ///
  /// Images and tables go between paragraphs: inserted mid-text, they split
  /// the paragraph there. Inside a table cell, paragraphs and images go
  /// into the cell; a table's rows become lines of text there (tables
  /// can't be nested).
  void insertContent(List<Block> blocks) {
    if (blocks.isEmpty) return;
    final tx = _TransactionBuilder(this);
    final (_, _, caret) = _insertAt(tx, tx.deleteSelection(), blocks);
    tx.commit(DocSelection.collapsed(caret), EditKind.other);
  }

  /// Inserts [blocks] at [target], leaving the selection's content alone:
  /// files dropped from outside the editor. What was dropped is selected
  /// after; one undo step.
  void insertContentAt(DocPosition target, List<Block> blocks) {
    if (blocks.isEmpty || !_document.contains(target.blockId)) return;
    final tx = _TransactionBuilder(this);
    final (from, to, _) = _insertAt(tx, target, blocks);
    tx.commit(DocSelection(base: from, extent: to), EditKind.other);
  }

  /// Moves the selected content to [target], or copies it there with
  /// [copy]: drag and drop. The dropped content is selected after; one
  /// undo step. A moved image or table leaves no empty line behind. Does
  /// nothing for a collapsed selection, for selected table cells, or when
  /// moving to a [target] inside the selection (or at its edge).
  void moveSelectionTo(DocPosition target, {bool copy = false}) {
    if (_selection.isCollapsed || _document.cellRange(_selection) != null) {
      return;
    }
    final content = selectedContent;
    if (content.isEmpty || !_document.contains(target.blockId)) return;
    final (start, end) = _document.ordered(_selection);
    final before = _document.compare(target, start) <= 0;
    final after = _document.compare(target, end) >= 0;
    if (!copy && (!before && !after || _sameSpot(target, start, end))) {
      return;
    }
    final tx = _TransactionBuilder(this);
    DocPosition from;
    DocPosition to;
    if (copy) {
      (from, to, _) = _insertAt(tx, target, content);
    } else if (before) {
      // Removing it first leaves the target where it is.
      _removeMoved(tx, start, end);
      (from, to, _) = _insertAt(tx, target, content);
    } else {
      // Inserting first leaves the selection where it is; removing it then
      // shifts what was dropped into its last paragraph.
      (from, to, _) = _insertAt(tx, target, content);
      final caret = _removeMoved(tx, start, end);
      DocPosition shifted(DocPosition p) =>
          p.blockId == end.blockId && p.offset >= end.offset
          ? DocPosition(caret.blockId, caret.offset + p.offset - end.offset)
          : p;
      from = shifted(from);
      to = shifted(to);
    }
    tx.commit(DocSelection(base: from, extent: to), EditKind.other);
  }

  /// Whether [target] is where the selection [start]–[end] already is: at
  /// its edge, or right beside an image or table that is the selection.
  bool _sameSpot(DocPosition target, DocPosition start, DocPosition end) {
    if (target == start || target == end) return true;
    if (start.blockId != end.blockId ||
        _document.blockById(start.blockId) is ParagraphBlock) {
      return false;
    }
    // Just before or after the selected image, in the block next to it.
    final siblings = _document.siblingsOf(start.blockId);
    final index = _document.indexInParent(start.blockId);
    final previous = index > 0 ? siblings[index - 1] : null;
    final next = index + 1 < siblings.length ? siblings[index + 1] : null;
    return target.blockId == previous?.id &&
            target.offset == previous!.length ||
        target.blockId == next?.id && target.offset == 0;
  }

  /// Removes the dragged selection [start]–[end]; returns where its end
  /// went. A whole image or table goes without leaving an empty line
  /// (unless it was all its cell had).
  DocPosition _removeMoved(
    _TransactionBuilder tx,
    DocPosition start,
    DocPosition end,
  ) {
    final block = tx.document.blockById(start.blockId);
    if (start.blockId == end.blockId && block is! ParagraphBlock) {
      if (tx.document.siblingsOf(block.id).length == 1) {
        return tx.replaceWithLine(block);
      }
      tx.add(
        RemoveBlock(
          tx.document.indexInParent(block.id),
          block,
          cellId: tx.document.parentOf(block.id),
        ),
      );
      return start;
    }
    return tx.deleteSelection();
  }

  /// Inserts [blocks] at [at] (see [insertContent]); returns where they
  /// start and end, and where the caret goes after them (the start of the
  /// paragraph after an image or table).
  (DocPosition, DocPosition, DocPosition) _insertAt(
    _TransactionBuilder tx,
    DocPosition at,
    List<Block> blocks,
  ) {
    var caret = tx.textCaret(at);
    DocPosition? start;
    DocPosition? end;
    if (tx.document.isInCell(caret.blockId)) {
      blocks = [
        for (final block in blocks)
          if (block is TableBlock) ..._tableAsLines(block) else block,
      ];
    }
    // Whether the next text block goes into the caret's paragraph (at the
    // start, or right after an image) rather than into a new one.
    var joinCaretParagraph = true;
    for (final source in blocks) {
      switch (source) {
        case ParagraphBlock():
          if (!joinCaretParagraph) {
            caret = tx.split(caret, source.format);
          } else {
            start ??= caret;
            final target = tx.document.paragraph(caret.blockId);
            if (target.content.isEmpty && target.format != source.format) {
              tx.add(SetBlockFormat(target.id, target.format, source.format));
            }
          }
          if (source.content.isNotEmpty) {
            tx.add(InsertText(caret.blockId, caret.offset, source.content));
            caret = caret.copyWith(offset: caret.offset + source.length);
          }
          end = caret;
          joinCaretParagraph = false;
        case ImageBlock() || TableBlock() || DividerBlock():
          final paragraph = tx.document.paragraph(caret.blockId);
          if (caret.offset > 0) caret = tx.split(caret, paragraph.format);
          // The image or table goes just before the caret's paragraph.
          final block = _withNewIds(source);
          start ??= DocPosition(block.id, 0);
          end = DocPosition(block.id, 1);
          tx.add(
            InsertBlock(
              tx.document.indexInParent(caret.blockId),
              block,
              cellId: tx.document.parentOf(caret.blockId),
            ),
          );
          joinCaretParagraph = true;
      }
    }
    return (start ?? caret, end ?? caret, caret);
  }

  /// One paragraph per row of [table], its cells' text separated by spaces
  /// (images dropped).
  static List<ParagraphBlock> _tableAsLines(TableBlock table) => [
    for (var r = 0; r < table.rowCount; r++)
      ParagraphBlock(
        id: 'line',
        content:
            [
              for (var c = 0; c < table.columnCount; c++)
                if (!table.isCovered(r, c))
                  for (final block in table.cellAt(r, c).blocks)
                    if (block is ParagraphBlock && block.content.isNotEmpty)
                      block.content,
            ].fold<InlineText>(
              InlineText.empty,
              (line, text) =>
                  line.isEmpty ? text : line + InlineText.plain(' ') + text,
            ),
      ),
  ];

  /// A copy of [block] with fresh ids (for a table, also its cells and
  /// their blocks).
  Block _withNewIds(Block block) => switch (block) {
    ParagraphBlock() => ParagraphBlock(
      id: _newBlockId(),
      content: block.content,
      format: block.format,
    ),
    ImageBlock() => block.copyWith(id: _newBlockId()),
    DividerBlock() => DividerBlock(id: _newBlockId()),
    TableBlock() => TableBlock(
      id: _newBlockId(),
      headerRow: block.headerRow,
      columnWidths: block.columnWidths,
      borderWidth: block.borderWidth,
      borderColor: block.borderColor,
      cornerRadius: block.cornerRadius,
      cellPadding: block.cellPadding,
      rows: [
        for (final row in block.rows)
          [
            for (final cell in row)
              TableBlockCell(
                id: _newBlockId(),
                blocks: [for (final b in cell.blocks) _withNewIds(b)],
                rowSpan: cell.rowSpan,
                columnSpan: cell.columnSpan,
                background: cell.background,
                verticalAlign: cell.verticalAlign,
              ),
          ],
      ],
    ),
  };

  /// Selects a whole image or table (from just before it to just after it).
  void selectBlock(String blockId) {
    final block = _document.blockById(blockId);
    if (block is ParagraphBlock) {
      throw ArgumentError('Use setSelection to select text in "$blockId".');
    }
    setSelection(
      DocSelection(
        base: DocPosition(blockId, 0),
        extent: DocPosition(blockId, 1),
      ),
    );
  }

  /// Selects rows [firstRow] to [lastRow] (just [firstRow] if left out)
  /// of table [tableId], from their first cell to their last, with any
  /// merged cell that reaches into them.
  void selectTableRows(String tableId, int firstRow, [int? lastRow]) {
    final table = _document.table(tableId);
    final (r0, r1) = _span(firstRow, lastRow ?? firstRow, table.rowCount);
    _selectCells(table, r0, r1, 0, table.columnCount - 1);
  }

  /// Selects columns [firstColumn] to [lastColumn] (just [firstColumn] if
  /// left out) of table [tableId], from their top cell to their bottom
  /// one, with any merged cell that reaches into them.
  void selectTableColumns(String tableId, int firstColumn, [int? lastColumn]) {
    final table = _document.table(tableId);
    final (c0, c1) = _span(
      firstColumn,
      lastColumn ?? firstColumn,
      table.columnCount,
    );
    _selectCells(table, 0, table.rowCount - 1, c0, c1);
  }

  static (int, int) _span(int a, int b, int count) {
    if (a < 0 || a >= count || b < 0 || b >= count) {
      throw RangeError('$a to $b is outside 0 to ${count - 1}.');
    }
    return a <= b ? (a, b) : (b, a);
  }

  /// Selects the rectangle (grown around merged cells): from the start of
  /// its top-left cell to the end of its bottom-right one.
  void _selectCells(TableBlock table, int r0, int r1, int c0, int c1) {
    final range = CellRange.around(table, r0, r1, c0, c1);
    final first = table.cellShownAt(range.firstRow, range.firstColumn);
    final last = table.cellShownAt(range.lastRow, range.lastColumn);
    setSelection(
      DocSelection(
        base: DocPosition(first.blocks.first.id, 0),
        extent: _endOf(last.blocks.last),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Images

  /// Inserts an image at the caret (replacing the selection); mid-text it
  /// splits the paragraph. The caret ends up just after it. [src] must
  /// already be sanitized (see `sanitizeImageSrc`).
  void insertImage(
    String src, {
    String alt = '',
    double? width,
    ImageAlign align = ImageAlign.center,
  }) => insertContent([
    ImageBlock(id: 'new', src: src, alt: alt, width: width, align: align),
  ]);

  /// Inserts a horizontal line at the caret (replacing the selection);
  /// mid-text it splits the paragraph. The caret ends up just after it.
  void insertDivider() => insertContent([const DividerBlock(id: 'new')]);

  /// The image, if the selection is exactly one image.
  ImageBlock? get selectedImage {
    final (start, end) = _document.ordered(_selection);
    if (start.blockId != end.blockId || start.offset != 0 || end.offset != 1) {
      return null;
    }
    final block = _document.blockById(start.blockId);
    return block is ImageBlock ? block : null;
  }

  /// Selects the image [blockId].
  void selectImage(String blockId) {
    _document.image(blockId);
    selectBlock(blockId);
  }

  /// The caption of image [imageId]: the caption line right after it, if
  /// there is one.
  ParagraphBlock? captionOf(String imageId) {
    _document.image(imageId);
    final siblings = _document.siblingsOf(imageId);
    final index = _document.indexInParent(imageId);
    final next = index + 1 < siblings.length ? siblings[index + 1] : null;
    if (next is ParagraphBlock && next.type == BlockType.caption) return next;
    return null;
  }

  static BlockAlignment _captionAlignment(ImageAlign align) => switch (align) {
    ImageAlign.left || ImageAlign.floatLeft => BlockAlignment.start,
    ImageAlign.center => BlockAlignment.center,
    ImageAlign.right || ImageAlign.floatRight => BlockAlignment.right,
  };

  /// Puts the caret in the caption of image [imageId], adding an empty one
  /// (aligned like the image) if it has none. Enter at the caption's end
  /// goes on with a normal paragraph; Backspace in an empty one removes it.
  void editCaption(String imageId) {
    final existing = captionOf(imageId);
    if (existing != null) {
      setSelection(
        DocSelection.collapsed(DocPosition(existing.id, existing.length)),
      );
      return;
    }
    final image = _document.image(imageId);
    final caption = ParagraphBlock(
      id: _newBlockId(),
      format: BlockFormat(BlockType.caption, 0, _captionAlignment(image.align)),
    );
    final tx = _TransactionBuilder(this);
    tx.add(
      InsertBlock(
        _document.indexInParent(imageId) + 1,
        caption,
        cellId: _document.parentOf(imageId),
      ),
    );
    tx.commit(
      DocSelection.collapsed(DocPosition(caption.id, 0)),
      EditKind.other,
    );
  }

  /// Changes image [blockId]: its source, description, width (or back to
  /// its own size with [clearWidth]) or alignment. One undo step.
  void updateImage(
    String blockId, {
    String? src,
    String? alt,
    double? width,
    bool clearWidth = false,
    ImageAlign? align,
  }) {
    final before = _document.image(blockId);
    final after = before.copyWith(
      src: src,
      alt: alt,
      width: width,
      clearWidth: clearWidth,
      align: align,
    );
    if (after == before) return;
    final tx = _TransactionBuilder(this);
    tx.add(ReplaceBlock(before, after));
    // Its caption keeps lined up with it.
    final caption = captionOf(blockId);
    if (caption != null && after.align != before.align) {
      tx.add(
        SetBlockFormat(
          caption.id,
          caption.format,
          caption.format.copyWith(alignment: _captionAlignment(after.align)),
        ),
      );
    }
    tx.commit(_selection, EditKind.other);
  }

  // ---------------------------------------------------------------------------
  // Tables

  /// Inserts an empty [rows] × [columns] table at the caret (replacing the
  /// selection); mid-text it splits the paragraph. The caret goes into the
  /// first cell. Does nothing inside a table (no nested tables).
  void insertTable(int rows, int columns, {bool headerRow = false}) {
    if (rows < 1 || columns < 1) {
      throw ArgumentError('A table needs at least one row and one column.');
    }
    if (_document.isInCell(_selection.extent.blockId) ||
        _document.isInCell(_selection.base.blockId)) {
      return;
    }
    final tx = _TransactionBuilder(this);
    var caret = tx.textCaret(tx.deleteSelection());
    if (caret.offset > 0) {
      caret = tx.split(caret, tx.document.paragraph(caret.blockId).format);
    }
    final table = TableBlock.empty(
      rows,
      columns,
      newId: _newBlockId,
      headerRow: headerRow,
    );
    tx.add(InsertBlock(tx.document.indexOf(caret.blockId), table));
    tx.commit(
      DocSelection.collapsed(
        DocPosition(table.cellAt(0, 0).blocks.first.id, 0),
      ),
      EditKind.other,
    );
  }

  /// The table the caret (or the selection's moving end) is in or next to.
  TableBlock? get selectedTable {
    final id = _selection.extent.blockId;
    final block = _document.tableOfCell(id) ?? _document.blockById(id);
    return block is TableBlock ? block : null;
  }

  /// Where the caret is, if it is in a table cell.
  CellLocation? get selectedCell =>
      _document.cellLocation(_selection.extent.blockId);

  /// The cells the table commands work on: the selected rectangle of cells,
  /// or the caret's cell.
  CellRange? get _activeCells {
    final range = _document.cellRange(_selection);
    if (range != null) return range;
    final cell = selectedCell;
    if (cell == null) return null;
    final table = _document.blocks[cell.tableIndex] as TableBlock;
    return CellRange.around(
      table,
      cell.row,
      cell.row,
      cell.column,
      cell.column,
    );
  }

  /// Whether the selection covers more than one table cell, so
  /// [mergeCells] can join them.
  bool get canMergeCells {
    final cells = _document.cellRange(_selection);
    return cells != null && !cells.isSingleCell;
  }

  /// Whether the caret's cell, or a selected cell, is merged, so
  /// [splitCells] can undo it.
  bool get canSplitCells =>
      _activeCells?.cells.any((cell) => cell.isMerged) ?? false;

  /// Joins the selected cells (a rectangle, grown to hold merged cells
  /// whole) into one. Their contents go into it one after the other,
  /// empty cells left out. The caret goes to the start of the merged cell.
  /// One undo step.
  void mergeCells() {
    final range = _document.cellRange(_selection);
    if (range == null || range.isSingleCell) return;
    final table = range.table;
    final filled = range.cells.where((cell) => !cell.isEmpty).toList();
    final first = table.cellAt(range.firstRow, range.firstColumn);
    final merged = first.copyWith(
      blocks: filled.isEmpty
          ? first.blocks
          : [for (final cell in filled) ...cell.blocks],
      rowSpan: range.lastRow - range.firstRow + 1,
      columnSpan: range.lastColumn - range.firstColumn + 1,
    );
    final after = table.copyWith(
      rows: [
        for (var r = 0; r < table.rowCount; r++)
          [
            for (var c = 0; c < table.columnCount; c++)
              if (r == range.firstRow && c == range.firstColumn)
                merged
              else if (range.contains(r, c))
                // Hidden under the merged cell; its blocks may have moved
                // there, so it gets a new empty paragraph.
                TableBlockCell.empty(
                  id: table.cellAt(r, c).id,
                  paragraphId: _newBlockId(),
                )
              else
                table.cellAt(r, c),
          ],
      ],
    );
    _replaceTable(
      table,
      after,
      DocSelection.collapsed(DocPosition(merged.blocks.first.id, 0)),
    );
  }

  /// The background colour (0xRRGGBB) of the caret's cell, or of all the
  /// selected cells when they share one; null for none, or when they
  /// differ, or outside a table.
  int? get cellBackground {
    final cells = _activeCells?.cells.map((cell) => cell.background).toSet();
    return cells != null && cells.length == 1 ? cells.single : null;
  }

  /// Gives the caret's cell, or every selected cell, the background colour
  /// [rgb] (0xRRGGBB), or with null removes it. One undo step; the
  /// selection stays. Does nothing outside a table.
  void setCellBackground(int? rgb) {
    final range = _activeCells;
    if (range == null) return;
    final table = range.table;
    final after = table.copyWith(
      rows: [
        for (var r = 0; r < table.rowCount; r++)
          [
            for (var c = 0; c < table.columnCount; c++)
              range.contains(r, c) && !table.isCovered(r, c)
                  ? table
                        .cellAt(r, c)
                        .copyWith(background: rgb, clearBackground: rgb == null)
                  : table.cellAt(r, c),
          ],
      ],
    );
    if (after == table) return;
    _replaceTable(table, after, _selection);
  }

  /// The vertical alignment of the caret's cell, or of all the selected
  /// cells when they share one; null when they differ, or outside a table.
  CellVerticalAlign? get cellVerticalAlign {
    final aligns = _activeCells?.cells
        .map((cell) => cell.verticalAlign)
        .toSet();
    return aligns != null && aligns.length == 1 ? aligns.single : null;
  }

  /// Sets where the content of the caret's cell, or of every selected
  /// cell, sits when its row is taller. One undo step; the selection
  /// stays. Does nothing outside a table.
  void setCellVerticalAlign(CellVerticalAlign align) {
    final range = _activeCells;
    if (range == null) return;
    final table = range.table;
    final after = table.copyWith(
      rows: [
        for (var r = 0; r < table.rowCount; r++)
          [
            for (var c = 0; c < table.columnCount; c++)
              range.contains(r, c) && !table.isCovered(r, c)
                  ? table.cellAt(r, c).copyWith(verticalAlign: align)
                  : table.cellAt(r, c),
          ],
      ],
    );
    if (after == table) return;
    _replaceTable(table, after, _selection);
  }

  /// Splits the caret's merged cell (or every merged cell in the selected
  /// ones) back into single cells. Its content stays in the top-left one;
  /// the others are empty. One undo step; the selection stays.
  void splitCells() {
    final range = _activeCells;
    if (range == null) return;
    final table = range.table;
    TableBlockCell split(int r, int c) {
      final cell = table.cellAt(r, c);
      if (!range.contains(r, c)) return cell;
      if (cell.isMerged) return cell.copyWith(rowSpan: 1, columnSpan: 1);
      // A freed cell takes the merged cell's colour and alignment.
      final owner = table.cellShownAt(r, c);
      return table.isCovered(r, c) && owner.isMerged
          ? cell.copyWith(
              background: owner.background,
              clearBackground: owner.background == null,
              verticalAlign: owner.verticalAlign,
            )
          : cell;
    }

    final after = table.copyWith(
      rows: [
        for (var r = 0; r < table.rowCount; r++)
          [for (var c = 0; c < table.columnCount; c++) split(r, c)],
      ],
    );
    if (after == table) return;
    _replaceTable(table, after, _selection);
  }

  /// Adds an empty row above the selected cells, or below them with
  /// [below]. Does nothing outside a table. The caret stays.
  void insertTableRow({bool below = false}) {
    final cells = _activeCells;
    if (cells == null) return;
    final table = cells.table;
    final at = below ? cells.lastRow + 1 : cells.firstRow;
    _replaceTable(
      table,
      table.withRowAt(at, [
        for (var c = 0; c < table.columnCount; c++) _newCell(),
      ]),
      _selection,
    );
  }

  /// Adds an empty column left of the selected cells, or right of them
  /// with [after]. Does nothing outside a table. The caret stays. A table
  /// with set widths keeps its width: the new column gets an equal share
  /// and the others shrink to make room.
  void insertTableColumn({bool after = false}) {
    final cells = _activeCells;
    if (cells == null) return;
    final table = cells.table;
    final at = after ? cells.lastColumn + 1 : cells.firstColumn;
    final widths = table.columnWidths;
    List<double>? newWidths;
    if (widths != null) {
      final n = widths.length;
      final share = table.width! / (n + 1);
      newWidths = [
        for (final w in widths)
          (w * n / (n + 1)).clamp(TableBlock.minColumnWidth, double.infinity),
      ]..insert(at, share.clamp(TableBlock.minColumnWidth, double.infinity));
    }
    _replaceTable(
      table,
      table.withColumnAt(at, [
        for (var r = 0; r < table.rowCount; r++) _newCell(),
      ], columnWidths: newWidths),
      _selection,
    );
  }

  /// Sets the width of each column of table [tableId], in logical pixels
  /// (at least [TableBlock.minColumnWidth]), or with null goes back to equal
  /// columns across the page. One undo step. The selection stays.
  void setTableColumnWidths(String tableId, List<double>? widths) {
    final table = _document.table(tableId);
    final after = widths == null
        ? table.copyWith(clearColumnWidths: true)
        : table.copyWith(
            columnWidths: [
              for (final w in widths)
                w.clamp(TableBlock.minColumnWidth, double.infinity).toDouble(),
            ],
          );
    if (after == table) return;
    _replaceTable(table, after, _selection);
  }

  /// Deletes the rows of the selected cells (the whole table if that is
  /// every row). The caret goes to the same column in the row that moved
  /// up (or the new last row).
  void deleteTableRows() {
    final cells = _activeCells;
    if (cells == null) return;
    final table = cells.table;
    final kept = [
      for (var r = 0; r < table.rowCount; r++)
        if (r < cells.firstRow || r > cells.lastRow) r,
    ];
    if (kept.isEmpty) return deleteTable();
    // The header row stays a header only if it wasn't deleted.
    final after = table
        .pick(kept, [for (var c = 0; c < table.columnCount; c++) c])
        .copyWith(headerRow: table.headerRow && cells.firstRow > 0);
    final row = cells.firstRow.clamp(0, kept.length - 1);
    _replaceTable(
      table,
      after,
      DocSelection.collapsed(
        DocPosition(
          after.cellShownAt(row, cells.firstColumn).blocks.first.id,
          0,
        ),
      ),
    );
  }

  /// Deletes the columns of the selected cells (the whole table if that is
  /// every column).
  void deleteTableColumns() {
    final cells = _activeCells;
    if (cells == null) return;
    final table = cells.table;
    final count = cells.lastColumn - cells.firstColumn + 1;
    if (count == table.columnCount) return deleteTable();
    // The table gets narrower by the deleted columns' widths.
    final after = table.pick(
      [for (var r = 0; r < table.rowCount; r++) r],
      [
        for (var c = 0; c < table.columnCount; c++)
          if (c < cells.firstColumn || c > cells.lastColumn) c,
      ],
    );
    final column = cells.firstColumn.clamp(0, after.columnCount - 1);
    _replaceTable(
      table,
      after,
      DocSelection.collapsed(
        DocPosition(
          after.cellShownAt(cells.firstRow, column).blocks.first.id,
          0,
        ),
      ),
    );
  }

  /// Replaces the selected (or caret's) table with an empty line.
  void deleteTable() {
    final table = selectedTable;
    if (table == null) return;
    final tx = _TransactionBuilder(this);
    final caret = tx.replaceWithLine(table);
    tx.commit(DocSelection.collapsed(caret), EditKind.other);
  }

  /// Sets the lines of the selected table (the one with the caret or the
  /// selection): [width] in logical pixels, 0 for none, [color]
  /// (0xRRGGBB) and the outer corners' [radius], 0 for square. Leaves
  /// out any to keep it. One undo step.
  void setTableBorder({double? width, int? color, double? radius}) {
    final table = selectedTable;
    if (table == null) return;
    if (width != null && (!width.isFinite || width < 0)) {
      throw ArgumentError('Border width must be 0 or more: $width.');
    }
    if (radius != null && (!radius.isFinite || radius < 0)) {
      throw ArgumentError('Corner radius must be 0 or more: $radius.');
    }
    final changed = table.copyWith(
      borderWidth: width,
      borderColor: color,
      cornerRadius: radius,
    );
    if (changed == table) return;
    _replaceTable(table, changed, _selection);
  }

  /// Sets the space inside every cell of the selected table, in logical
  /// pixels; null goes back to the editor's own. One undo step.
  void setTableCellPadding(double? padding) {
    final table = selectedTable;
    if (table == null) return;
    if (padding != null && (!padding.isFinite || padding < 0)) {
      throw ArgumentError('Cell padding must be 0 or more: $padding.');
    }
    final changed = table.copyWith(
      cellPadding: padding,
      clearCellPadding: padding == null,
    );
    if (changed == table) return;
    _replaceTable(table, changed, _selection);
  }

  /// Turns the selected table's first row into column titles, or back.
  void toggleTableHeaderRow() {
    final table = selectedTable;
    if (table == null) return;
    _replaceTable(
      table,
      table.copyWith(headerRow: !table.headerRow),
      _selection,
    );
  }

  /// Tab in a table: selects the next cell's text. In the last cell, adds
  /// a row first. Returns false outside a table cell, so Tab can do
  /// something else there.
  bool moveToNextCell() {
    final cell = selectedCell;
    if (cell == null) return false;
    var table = _document.blocks[cell.tableIndex] as TableBlock;
    final shown = table.cells.toList();
    final i = shown.indexOf(table.cellAt(cell.row, cell.column));
    if (i == shown.length - 1) {
      setSelection(DocSelection.collapsed(_selection.extent));
      insertTableRow(below: true);
      table = _document.blocks[cell.tableIndex] as TableBlock;
      _selectCellText(table.cellShownAt(table.rowCount - 1, 0));
      return true;
    }
    _selectCellText(shown[i + 1]);
    return true;
  }

  /// Shift+Tab in a table: selects the previous cell's text (stays in the
  /// first cell). Returns false outside a table cell.
  bool moveToPreviousCell() {
    final cell = selectedCell;
    if (cell == null) return false;
    final table = _document.blocks[cell.tableIndex] as TableBlock;
    final shown = table.cells.toList();
    final i = shown.indexOf(table.cellAt(cell.row, cell.column));
    _selectCellText(shown[i == 0 ? 0 : i - 1]);
    return true;
  }

  /// Selects everything in [cell].
  void _selectCellText(TableBlockCell cell) => setSelection(
    DocSelection(
      base: DocPosition(cell.blocks.first.id, 0),
      extent: DocPosition(cell.blocks.last.id, cell.blocks.last.length),
    ),
  );

  TableBlockCell _newCell() =>
      TableBlockCell.empty(id: _newBlockId(), paragraphId: _newBlockId());

  void _replaceTable(
    TableBlock before,
    TableBlock after,
    DocSelection selectionAfter,
  ) {
    final tx = _TransactionBuilder(this);
    tx.add(ReplaceBlock(before, after));
    tx.commit(selectionAfter, EditKind.other);
  }

  /// Enter. Splits the block at the caret, except:
  /// - in an empty list item, quote or code line, it leaves the list/quote
  ///   (outdenting a nested list item first) instead of adding another one;
  /// - at the end of a heading, the new block is a normal paragraph.
  void insertNewline() => insertText('\n');

  /// Handles Enter in an empty list item, quote or code line. Returns
  /// whether it did.
  bool _enterSpecialCase() {
    final caret = _selection.extent;
    final current = _document.blockById(caret.blockId);
    if (current is! ParagraphBlock) {
      // Before an image or table: a new line above it (it moves down, the
      // caret stays). After it: a new line below, with the caret in it.
      final tx = _TransactionBuilder(this);
      final index = _document.indexInParent(current.id) + caret.offset;
      final line = ParagraphBlock(id: _newBlockId());
      tx.add(InsertBlock(index, line, cellId: _document.parentOf(current.id)));
      tx.commit(
        caret.offset == 0
            ? _selection
            : DocSelection.collapsed(DocPosition(line.id, 0)),
        EditKind.other,
      );
      return true;
    }
    final block = current;
    if (_dividerShortcut(block)) return true;
    if (block.content.isNotEmpty) return false;
    final format = block.format;
    final BlockFormat target;
    if (format.type.isList && format.indent > 0) {
      target = format.copyWith(indent: format.indent - 1);
    } else if (format.type == BlockType.caption) {
      target = BlockFormat.paragraph;
    } else if (format.type.isList ||
        format.type == BlockType.quote ||
        format.type == BlockType.codeBlock) {
      target = format.copyWith(type: BlockType.paragraph, indent: 0);
    } else {
      return false;
    }
    final tx = _TransactionBuilder(this);
    tx.add(SetBlockFormat(block.id, format, target));
    tx.commit(_selection, EditKind.other);
    return true;
  }

  BlockFormat? _formatAfterSplit(_TransactionBuilder tx, DocPosition at) {
    final block = tx.document.paragraph(at.blockId);
    // The next to-do starts unticked.
    if (block.checked) return block.format.copyWith(checked: false);
    if (at.offset != block.length) return null;
    // After a caption, a plain paragraph (not aligned like the picture).
    if (block.type == BlockType.caption) return BlockFormat.paragraph;
    return block.type.isHeading
        ? block.format.copyWith(type: BlockType.paragraph)
        : null;
  }

  static const _markdownPrefixes = {
    '# ': BlockFormat(BlockType.heading1),
    '## ': BlockFormat(BlockType.heading2),
    '### ': BlockFormat(BlockType.heading3),
    '- ': BlockFormat(BlockType.bulletList),
    '* ': BlockFormat(BlockType.bulletList),
    '1. ': BlockFormat(BlockType.numberedList),
    '> ': BlockFormat(BlockType.quote),
    '``` ': BlockFormat(BlockType.codeBlock),
    '[] ': BlockFormat(BlockType.checkList),
    '[ ] ': BlockFormat(BlockType.checkList),
    '[x] ': BlockFormat(BlockType.checkList, 0, BlockAlignment.start, true),
    '[X] ': BlockFormat(BlockType.checkList, 0, BlockAlignment.start, true),
  };

  /// After a space was typed: "# " at the start of a paragraph becomes a
  /// heading, etc. A separate undo step, so undo brings back the "# ".
  /// In a bullet list, "[ ] " makes the item a checklist item (so
  /// "- [ ] " works as in Markdown), keeping its nesting.
  void _applyMarkdownShortcut() {
    final caret = _selection.extent;
    final block = _document.paragraph(caret.blockId);
    final prefix = block.text.substring(0, caret.offset);
    var format = _markdownPrefixes[prefix];
    if (format == null) return;
    if (block.type == BlockType.bulletList &&
        format.type == BlockType.checkList) {
      format = format.copyWith(indent: block.indent);
    } else if (block.type != BlockType.paragraph) {
      return;
    }
    final tx = _TransactionBuilder(this);
    tx.add(DeleteText(block.id, 0, block.content.slice(0, caret.offset)));
    tx.add(
      SetBlockFormat(
        block.id,
        block.format,
        format.copyWith(
          alignment: block.format.alignment,
          direction: block.format.direction,
        ),
      ),
    );
    tx.commit(DocSelection.collapsed(DocPosition(block.id, 0)), EditKind.other);
  }

  /// Enter after "---" alone in a paragraph: the "---" becomes a
  /// horizontal line, and the caret goes on in the (now empty) paragraph
  /// below it. Undo brings back the "---". Returns whether it did.
  bool _dividerShortcut(ParagraphBlock block) {
    final caret = _selection.extent;
    if (!markdownShortcuts ||
        block.type != BlockType.paragraph ||
        block.text != '---' ||
        caret.offset != 3) {
      return false;
    }
    final tx = _TransactionBuilder(this);
    tx.add(DeleteText(block.id, 0, block.content));
    tx.add(
      InsertBlock(
        _document.indexInParent(block.id),
        DividerBlock(id: _newBlockId()),
        cellId: _document.parentOf(block.id),
      ),
    );
    tx.commit(DocSelection.collapsed(DocPosition(block.id, 0)), EditKind.other);
    return true;
  }

  /// Backspace: deletes the selection, or the character before the caret.
  /// At the start of a block: a nested list item is outdented, any other
  /// heading/list/quote/code line becomes a paragraph, and a paragraph is
  /// merged into the block before it.
  ///
  /// Next to an image or table: just after it, the first Backspace selects
  /// it (the second deletes it); an empty line between is removed instead.
  /// At the start of a table cell's first block, nothing happens.
  void deleteBackward() {
    if (!_selection.isCollapsed) return deleteSelection();
    final caret = _selection.extent;
    final current = _document.blockById(caret.blockId);
    if (current is! ParagraphBlock) {
      if (caret.offset == 1) return selectBlock(current.id);
      return _deleteTowardsNeighbour(current, -1);
    }
    final block = current;
    final tx = _TransactionBuilder(this);
    if (caret.offset > 0) {
      final from = previousCharBoundary(block.text, caret.offset);
      tx.add(
        DeleteText(block.id, from, block.content.slice(from, caret.offset)),
      );
      tx.commit(
        DocSelection.collapsed(caret.copyWith(offset: from)),
        EditKind.deleteBackward,
      );
      return;
    }
    // A caption goes on below, like a paragraph: an empty one after its
    // picture is removed.
    if (block.type != BlockType.paragraph && block.type != BlockType.caption) {
      final target = block.type.isList && block.indent > 0
          ? block.format.copyWith(indent: block.indent - 1)
          : block.format.copyWith(type: BlockType.paragraph, indent: 0);
      tx.add(SetBlockFormat(block.id, block.format, target));
      tx.commit(_selection, EditKind.other);
      return;
    }
    // The block before, in the same cell (or at the top level).
    final index = _document.indexInParent(block.id);
    if (index == 0) return;
    final previous = _document.siblingsOf(block.id)[index - 1];
    switch (previous) {
      case ParagraphBlock():
        tx.add(
          MergeBlocks(previous.id, block.id, previous.length, block.format),
        );
        tx.commit(
          DocSelection.collapsed(DocPosition(previous.id, previous.length)),
          EditKind.other,
        );
      case ImageBlock() || TableBlock() || DividerBlock():
        if (block.content.isEmpty) {
          // An empty line after an image or table: remove the line.
          tx.add(
            RemoveBlock(index, block, cellId: _document.parentOf(block.id)),
          );
          tx.commit(
            DocSelection.collapsed(DocPosition(previous.id, 1)),
            EditKind.other,
          );
        } else {
          selectBlock(previous.id);
        }
    }
  }

  /// Alt+Backspace (Ctrl+Backspace off Apple platforms): deletes the
  /// selection, or back to the start of the word before the caret. At the
  /// start of a block, like [deleteBackward].
  void deleteWordBackward() {
    if (!_selection.isCollapsed) return deleteSelection();
    final caret = _selection.extent;
    final block = _document.blockById(caret.blockId);
    if (block is! ParagraphBlock || caret.offset == 0) return deleteBackward();
    final from = previousWordBoundary(block.text, caret.offset);
    final tx = _TransactionBuilder(this);
    tx.add(DeleteText(block.id, from, block.content.slice(from, caret.offset)));
    tx.commit(
      DocSelection.collapsed(caret.copyWith(offset: from)),
      EditKind.other,
    );
  }

  /// Mirror of [deleteWordBackward] (Alt/Ctrl+Delete).
  void deleteWordForward() {
    if (!_selection.isCollapsed) return deleteSelection();
    final caret = _selection.extent;
    final block = _document.blockById(caret.blockId);
    if (block is! ParagraphBlock || caret.offset == block.length) {
      return deleteForward();
    }
    final to = nextWordBoundary(block.text, caret.offset);
    final tx = _TransactionBuilder(this);
    tx.add(
      DeleteText(block.id, caret.offset, block.content.slice(caret.offset, to)),
    );
    tx.commit(DocSelection.collapsed(caret), EditKind.other);
  }

  // ---------------------------------------------------------------------------
  // Copying

  /// The selected content as blocks, for copy and paste: the selected part
  /// of each paragraph (keeping its format and marks), whole images and
  /// tables, and selected table cells as a table of their own. Ids are the
  /// originals; [insertContent] gives pasted blocks new ones. Empty for a
  /// collapsed selection.
  List<Block> get selectedContent {
    if (_selection.isCollapsed) return const [];
    final cells = _document.cellRange(_selection);
    if (cells != null) return [_cellsAsTable(cells)];
    final (start, end) = _document.ordered(_selection);
    // Both ends in one cell, or both at the top level (see
    // Document.normalizeSelection).
    final cellId = _document.parentOf(start.blockId);
    final siblings = _document.blocksIn(cellId);
    final first = _document.indexInParent(start.blockId);
    final last = _document.indexInParent(end.blockId);
    return [
      for (var i = first; i <= last; i++)
        ...switch (siblings[i]) {
          final ParagraphBlock block => [
            ParagraphBlock(
              id: block.id,
              format: block.format,
              content: block.content.slice(
                i == first ? start.offset : 0,
                i == last ? end.offset : block.length,
              ),
            ),
          ],
          // Images and tables only when the selection covers all of them.
          final Block block
              when (i != first || start.offset == 0) &&
                  (i != last || end.offset == 1) =>
            [block],
          _ => const <Block>[],
        },
    ];
  }

  /// The selection as plain text: one line per paragraph, table cells
  /// separated by tabs, images as their description.
  String get selectedText {
    final content = selectedContent;
    return content.isEmpty ? '' : Document(content).toPlainText();
  }

  /// The selection as HTML, for other apps (see [serializeHtml]). Empty
  /// for a collapsed selection.
  String get selectedHtml {
    final content = selectedContent;
    return content.isEmpty ? '' : serializeHtml(Document(content));
  }

  /// Pastes [html] (from another app, a web page, an office suite) at the
  /// selection, as one undo step. It goes through [parseHtml], which keeps
  /// only what the editor supports and drops anything unsafe. HTML with no
  /// content (just markup or white space) changes nothing and returns
  /// false.
  bool insertHtml(String html) {
    final blocks = parseHtml(html).blocks;
    final empty =
        blocks.length == 1 &&
        blocks.single is ParagraphBlock &&
        (blocks.single as ParagraphBlock).content.isEmpty;
    if (empty) return false;
    insertContent(blocks);
    return true;
  }

  /// The selected cells as a table of their own.
  static TableBlock _cellsAsTable(CellRange cells) => cells.table
      .pick(
        [for (var r = cells.firstRow; r <= cells.lastRow; r++) r],
        [for (var c = cells.firstColumn; c <= cells.lastColumn; c++) c],
      )
      .copyWith(headerRow: cells.table.headerRow && cells.firstRow == 0);

  /// Backspace just before an image or table ([direction] -1) or Delete
  /// just after one (+1): an empty line on that side is removed; another
  /// image or table is selected; otherwise the caret just moves into the
  /// neighbouring text.
  void _deleteTowardsNeighbour(Block block, int direction) {
    final siblings = _document.siblingsOf(block.id);
    final index = _document.indexInParent(block.id) + direction;
    if (index < 0 || index >= siblings.length) return;
    final neighbour = siblings[index];
    switch (neighbour) {
      case ImageBlock() || TableBlock() || DividerBlock():
        selectBlock(neighbour.id);
      case ParagraphBlock() when neighbour.content.isEmpty:
        final tx = _TransactionBuilder(this);
        tx.add(
          RemoveBlock(index, neighbour, cellId: _document.parentOf(block.id)),
        );
        tx.commit(_selection, EditKind.other);
      case ParagraphBlock():
        setSelection(
          DocSelection.collapsed(
            DocPosition(neighbour.id, direction < 0 ? neighbour.length : 0),
          ),
        );
    }
  }

  /// Delete key: deletes the character after the caret, or at the end of a
  /// block merges the next block into this one.
  /// Next to an image or table, and in a table cell, the mirror of
  /// [deleteBackward].
  void deleteForward() {
    if (!_selection.isCollapsed) return deleteSelection();
    final caret = _selection.extent;
    final current = _document.blockById(caret.blockId);
    if (current is! ParagraphBlock) {
      if (caret.offset == 0) return selectBlock(current.id);
      return _deleteTowardsNeighbour(current, 1);
    }
    final block = current;
    final tx = _TransactionBuilder(this);
    if (caret.offset < block.length) {
      final to = nextCharBoundary(block.text, caret.offset);
      tx.add(
        DeleteText(
          block.id,
          caret.offset,
          block.content.slice(caret.offset, to),
        ),
      );
      tx.commit(DocSelection.collapsed(caret), EditKind.deleteForward);
      return;
    }
    final siblings = _document.siblingsOf(block.id);
    final index = _document.indexInParent(block.id);
    if (index == siblings.length - 1) return; // Document or cell end.
    final next = siblings[index + 1];
    switch (next) {
      case ParagraphBlock():
        tx.add(MergeBlocks(block.id, next.id, block.length, next.format));
        tx.commit(DocSelection.collapsed(caret), EditKind.other);
      case ImageBlock() || TableBlock() || DividerBlock():
        if (block.content.isEmpty && block.type == BlockType.paragraph) {
          // An empty line before an image or table: remove the line.
          tx.add(
            RemoveBlock(index, block, cellId: _document.parentOf(block.id)),
          );
          tx.commit(
            DocSelection.collapsed(DocPosition(next.id, 0)),
            EditKind.other,
          );
        } else {
          selectBlock(next.id);
        }
    }
  }

  // ---------------------------------------------------------------------------
  // Block formats

  /// The text blocks the selection touches, also inside table cells (a
  /// selected table counts with all its cells).
  List<ParagraphBlock> get selectedBlocks =>
      _selectedLeaves(_selection).whereType<ParagraphBlock>().toList();

  /// The text and image blocks [range] touches, in document order: for
  /// selected cells, all their blocks; for a selected table, all of its.
  List<Block> _selectedLeaves(DocSelection range) {
    final cells = _document.cellRange(range);
    if (cells != null) return [for (final cell in cells.cells) ...cell.blocks];
    final (start, end) = _document.ordered(range);
    int leaf(DocPosition p, {required bool isStart}) {
      final block = _document.blockById(p.blockId);
      if (block is! TableBlock) return _document.leafIndexOf(block.id);
      final first = _document.leafIndexOf(block.cells.first.blocks.first.id);
      final last = _document.leafIndexOf(block.cells.last.blocks.last.id);
      // Before the table (0) or after it (1).
      return isStart
          ? (p.offset == 0 ? first : last + 1)
          : (p.offset == 0 ? first - 1 : last);
    }

    final first = leaf(start, isStart: true);
    final last = leaf(end, isStart: false);
    if (last < first) return const [];
    return _document.leaves.sublist(first, last + 1);
  }

  /// Whether every selected text block is of [type]; false when only
  /// images are selected.
  bool isBlockTypeActive(BlockType type) {
    final blocks = selectedBlocks;
    return blocks.isNotEmpty && blocks.every((b) => b.type == type);
  }

  /// Makes every selected block a [type]. If they all already are (and it
  /// isn't a paragraph), turns them back into paragraphs, so toolbar
  /// buttons toggle. List nesting is kept when switching between list types.
  void setBlockType(BlockType type) {
    final blocks = selectedBlocks;
    final toggleOff =
        type != BlockType.paragraph && blocks.every((b) => b.type == type);
    final tx = _TransactionBuilder(this);
    for (final block in blocks) {
      final target = toggleOff
          ? block.format.copyWith(type: BlockType.paragraph, indent: 0)
          : block.format.copyWith(
              type: type,
              indent: type.isList && block.type.isList ? block.indent : 0,
            );
      if (target != block.format) {
        tx.add(SetBlockFormat(block.id, block.format, target));
      }
    }
    tx.commit(_selection, EditKind.other);
  }

  /// Ticks or unticks checklist item [blockId], or with no id every
  /// selected checklist item: all are ticked unless they all already are.
  /// Returns whether there was an item to change.
  bool toggleChecked([String? blockId]) {
    final items = blockId == null
        ? selectedBlocks.where((b) => b.type == BlockType.checkList).toList()
        : [_document.paragraph(blockId)];
    if (items.isEmpty || items.any((b) => b.type != BlockType.checkList)) {
      return false;
    }
    final checked = !items.every((b) => b.checked);
    final tx = _TransactionBuilder(this);
    for (final block in items) {
      if (block.checked == checked) continue;
      tx.add(
        SetBlockFormat(
          block.id,
          block.format,
          block.format.copyWith(checked: checked),
        ),
      );
    }
    tx.commit(_selection, EditKind.other);
    return true;
  }

  /// The alignment shared by every selected text block, or null when they
  /// differ (or only pictures are selected). Drives the alignment buttons.
  BlockAlignment? get alignment {
    final alignments = selectedBlocks.map((b) => b.format.alignment).toSet();
    return alignments.length == 1 ? alignments.single : null;
  }

  /// Aligns every selected text block (also in selected table cells).
  /// Left in a left-to-right block (right in a right-to-left one) is
  /// stored as [BlockAlignment.start], so it follows the direction.
  void setAlignment(BlockAlignment alignment) {
    final tx = _TransactionBuilder(this);
    for (final block in selectedBlocks) {
      final aligned = alignment.normalizedFor(directionOf(block));
      if (block.format.alignment == aligned) continue;
      tx.add(
        SetBlockFormat(
          block.id,
          block.format,
          block.format.copyWith(alignment: aligned),
        ),
      );
    }
    tx.commit(_selection, EditKind.other);
  }

  /// The direction of blocks that no letter decides (empty, digits only):
  /// the app's, which the editor view sets from the surrounding
  /// `Directionality`. [BlockDirection.ltr] or [BlockDirection.rtl].
  BlockDirection defaultDirection = BlockDirection.ltr;

  /// Which way [block]'s text runs: ltr or rtl.
  BlockDirection directionOf(ParagraphBlock block) =>
      block.directionOr(defaultDirection);

  /// The direction (ltr or rtl) shared by every selected text block, or
  /// null when they differ. Drives the text direction button.
  BlockDirection? get direction {
    final directions = selectedBlocks.map(directionOf).toSet();
    return directions.length == 1 ? directions.single : null;
  }

  /// Sets which way every selected text block runs (also in selected table
  /// cells); [BlockDirection.auto] lets the first letter decide again.
  void setDirection(BlockDirection direction) {
    final tx = _TransactionBuilder(this);
    for (final block in selectedBlocks) {
      if (block.format.direction == direction) continue;
      tx.add(
        SetBlockFormat(
          block.id,
          block.format,
          block.format.copyWith(direction: direction),
        ),
      );
    }
    tx.commit(_selection, EditKind.other);
  }

  /// Switches the selected text blocks between left to right and right to
  /// left (the toolbar button).
  void toggleDirection() => setDirection(
    direction == BlockDirection.rtl ? BlockDirection.ltr : BlockDirection.rtl,
  );

  /// Nests the selected list items one level deeper (Tab). Returns false if
  /// no list item is selected, so the caller can let Tab do something else.
  bool indent() => _changeIndent(1);

  /// Mirror of [indent] (Shift+Tab).
  bool outdent() => _changeIndent(-1);

  bool _changeIndent(int delta) {
    final items = selectedBlocks.where((b) => b.type.isList).toList();
    if (items.isEmpty) return false;
    final tx = _TransactionBuilder(this);
    for (final block in items) {
      final indent = (block.indent + delta).clamp(0, BlockFormat.maxIndent);
      if (indent != block.indent) {
        tx.add(
          SetBlockFormat(
            block.id,
            block.format,
            block.format.copyWith(indent: indent),
          ),
        );
      }
    }
    tx.commit(_selection, EditKind.other);
    return true;
  }

  /// Deletes the selected content, possibly spanning several blocks.
  void deleteSelection() {
    if (_selection.isCollapsed) return;
    final tx = _TransactionBuilder(this);
    final caret = tx.deleteSelection();
    tx.commit(DocSelection.collapsed(caret), EditKind.other);
  }

  /// Replaces text inside a single paragraph. Used by the IME integration,
  /// which reports edits as (range, replacement) within the current block.
  ///
  /// With [composing], the edit is a step of an input method's composition:
  /// all such steps are one undo step until [endComposition].
  void replaceText(
    String blockId,
    int start,
    int end,
    String text, {
    DocSelection? selectionAfter,
    bool composing = false,
  }) {
    final block = _document.paragraph(blockId);
    RangeError.checkValidRange(start, end, block.length);
    // Replacing text (autocorrect, IME conversion) keeps the formatting of
    // what it replaces; plain insertion continues the typing marks.
    final marks = end > start ? block.content.marksOfChar(start) : typingMarks;
    final tx = _TransactionBuilder(this);
    if (end > start) {
      tx.add(DeleteText(blockId, start, block.content.slice(start, end)));
    }
    if (text.isNotEmpty) {
      tx.add(InsertText(blockId, start, InlineText.plain(text, marks)));
    }
    final caret = DocSelection.collapsed(
      DocPosition(blockId, start + text.length),
    );
    final kind = composing
        ? EditKind.composing
        : text.isNotEmpty && end == start
        ? EditKind.typing
        : text.isEmpty && end - start == 1
        ? EditKind.deleteBackward
        : EditKind.other;
    tx.commit(selectionAfter ?? caret, kind);
  }

  // ---------------------------------------------------------------------------
  // Find and replace

  /// Replaces [match] with [replacement], which keeps the formatting of
  /// the match's first character, and selects it. One undo step.
  void replaceMatch(TextMatch match, String replacement) =>
      replaceAllMatches([match], replacement, selectReplaced: true);

  /// Replaces every match in [matches] (from [findText] on the current
  /// document) with [replacement] as one undo step; each replacement keeps
  /// the formatting of its match's first character. The caret goes after
  /// the last one, or with [selectReplaced] (one match), the replacement
  /// is selected.
  void replaceAllMatches(
    List<TextMatch> matches,
    String replacement, {
    bool selectReplaced = false,
  }) {
    if (matches.isEmpty) return;
    for (final m in matches) {
      RangeError.checkValidRange(
        m.start,
        m.end,
        _document.paragraph(m.blockId).length,
      );
    }
    final tx = _TransactionBuilder(this);
    final byBlock = <String, List<TextMatch>>{};
    for (final m in matches) {
      (byBlock[m.blockId] ??= []).add(m);
    }
    // Where the last match in document order ends up.
    var last = matches.first;
    for (final m in matches) {
      if (_document.compare(
            DocPosition(m.blockId, m.start),
            DocPosition(last.blockId, last.start),
          ) >
          0) {
        last = m;
      }
    }
    var lastStart = last.start;
    final ops = <Operation>[];
    for (final MapEntry(key: blockId, value: inBlock) in byBlock.entries) {
      // From the end, so earlier offsets stay right, and the text at each
      // match is still the original (later ones were further on).
      inBlock.sort((a, b) => b.start.compareTo(a.start));
      final content = tx.document.paragraph(blockId).content;
      var shift = 0;
      for (final m in inBlock) {
        final marks = content.marksOfChar(m.start);
        ops.add(DeleteText(blockId, m.start, content.slice(m.start, m.end)));
        if (replacement.isNotEmpty) {
          ops.add(
            InsertText(blockId, m.start, InlineText.plain(replacement, marks)),
          );
        }
        if (blockId == last.blockId && m.start < last.start) {
          shift += replacement.length - (m.end - m.start);
        }
      }
      if (blockId == last.blockId) lastStart = last.start + shift;
    }
    tx.addAll(ops);
    final end = DocPosition(last.blockId, lastStart + replacement.length);
    tx.commit(
      selectReplaced
          ? DocSelection(
              base: DocPosition(last.blockId, lastStart),
              extent: end,
            )
          : DocSelection.collapsed(end),
      EditKind.other,
    );
  }

  // ---------------------------------------------------------------------------
  // Formatting

  /// The marks the next typed text gets: those chosen with the caret
  /// collapsed, else those of the text before the caret (or of the first
  /// selected character). Links are not continued by typing.
  Set<Mark> get typingMarks {
    final pending = _typingMarks;
    if (pending != null) return pending;
    final (start, _) = _document.ordered(_selection);
    final block = _document.blockById(start.blockId);
    if (block is! ParagraphBlock) return const {};
    final content = block.content;
    final marks = !_selection.isCollapsed && start.offset < content.length
        ? content.marksOfChar(start.offset)
        : content.marksAt(start.offset);
    return marks.where((m) => m.type != MarkType.link).toSet();
  }

  /// Whether [type] is on: for a collapsed caret, in [typingMarks]; for a
  /// selection, on every selected character. Drives toolbar button states.
  bool isMarkActive(MarkType type) {
    if (_selection.isCollapsed) {
      if (type == MarkType.link) return linkAtSelection != null;
      return typingMarks.any((m) => m.type == type);
    }
    var sawText = false;
    for (final slice in _selectedSlices(_selection)) {
      for (final run in slice.content.runs) {
        sawText = true;
        if (!run.marks.any((m) => m.type == type)) return false;
      }
    }
    return sawText;
  }

  /// The link at the selection start (or around the caret), if any.
  String? get linkAtSelection {
    final range = _selection.isCollapsed
        ? _linkRangeAround(_selection.extent)
        : _selection;
    if (range == null) return null;
    final (start, _) = _document.ordered(range);
    final block = _document.blockById(start.blockId);
    if (block is! ParagraphBlock) return null;
    final content = block.content;
    if (start.offset >= content.length) return null;
    for (final m in content.marksOfChar(start.offset)) {
      if (m.type == MarkType.link) return m.href;
    }
    return null;
  }

  /// Bold, italic, ... on or off. With a selection, turns [mark] on for all
  /// of it unless every character already has it (then off). With a caret,
  /// toggles it for the text typed next.
  void toggleMark(Mark mark) {
    if (mark.type == MarkType.link) {
      throw ArgumentError('Use setLink for links.');
    }
    // Superscript and subscript replace each other.
    final opposite = _oppositeScript(mark.type);
    if (_selection.isCollapsed) {
      final current = typingMarks;
      _typingMarks = current.any((m) => m.type == mark.type)
          ? current.where((m) => m.type != mark.type).toSet()
          : {...current.where((m) => m.type != opposite), mark};
      _notify();
      return;
    }
    final remove = isMarkActive(mark.type);
    _format(_selection, (c, s, e) {
      if (remove) return c.removeMark(s, e, mark.type);
      final cleared = opposite == null ? c : c.removeMark(s, e, opposite);
      return cleared.addMark(s, e, mark);
    });
  }

  static MarkType? _oppositeScript(MarkType type) => switch (type) {
    MarkType.superscript => MarkType.subscript,
    MarkType.subscript => MarkType.superscript,
    _ => null,
  };

  /// Links the selection to [href], or removes the link if [href] is null.
  /// With a collapsed caret: removing unlinks the whole link around the
  /// caret; adding inserts [href] itself as linked text.
  ///
  /// [href] must already be sanitized (see `sanitizeHref`).
  void setLink(String? href) {
    if (_selection.isCollapsed) {
      if (href == null) {
        final range = _linkRangeAround(_selection.extent);
        if (range != null) {
          _format(range, (c, s, e) => c.removeMark(s, e, MarkType.link));
        }
      } else {
        final tx = _TransactionBuilder(this);
        final caret = tx.textCaret(_selection.extent);
        tx.add(
          InsertText(
            caret.blockId,
            caret.offset,
            InlineText.plain(href, {...typingMarks, Mark.link(href)}),
          ),
        );
        tx.commit(
          DocSelection.collapsed(
            caret.copyWith(offset: caret.offset + href.length),
          ),
          EditKind.other,
        );
      }
      return;
    }
    _format(
      _selection,
      (c, s, e) => href == null
          ? c.removeMark(s, e, MarkType.link)
          : c.addMark(s, e, Mark.link(href)),
    );
  }

  /// Sets a mark that carries a value (font family, font size) on the
  /// selection, replacing any other value of the same type there. With a
  /// collapsed caret it applies to the text typed next, so the rest of the
  /// paragraph keeps its font.
  void applyMark(Mark mark) {
    if (mark.type == MarkType.link) {
      throw ArgumentError('Use setLink for links.');
    }
    final opposite = _oppositeScript(mark.type);
    if (_selection.isCollapsed) {
      _typingMarks = {
        ...typingMarks.where((m) => m.type != mark.type && m.type != opposite),
        mark,
      };
      _notify();
      return;
    }
    _format(_selection, (c, s, e) {
      final cleared = opposite == null ? c : c.removeMark(s, e, opposite);
      return cleared.addMark(s, e, mark);
    });
  }

  /// Removes every mark of [type] from the selection (or from the text typed
  /// next), e.g. back to the default font.
  void removeMarkType(MarkType type) {
    if (_selection.isCollapsed) {
      _typingMarks = typingMarks.where((m) => m.type != type).toSet();
      _notify();
      return;
    }
    _format(_selection, (c, s, e) => c.removeMark(s, e, type));
  }

  /// The [type] mark that applies at the caret (from [typingMarks]) or to
  /// the whole selection. `mixed` is true when the selection has different
  /// values (or some text with and some without), e.g. two fonts; then
  /// `mark` is null. Drives the font pickers.
  ({Mark? mark, bool mixed}) markOfType(MarkType type) {
    if (_selection.isCollapsed) {
      final mark = typingMarks.where((m) => m.type == type).firstOrNull;
      return (mark: mark, mixed: false);
    }
    final found = <Mark?>{};
    for (final slice in _selectedSlices(_selection)) {
      for (final run in slice.content.runs) {
        found.add(run.marks.where((m) => m.type == type).firstOrNull);
      }
    }
    if (found.length > 1) return (mark: null, mixed: true);
    return (mark: found.firstOrNull, mixed: false);
  }

  /// Removes all marks from the selection (or from the next typed text).
  void clearFormatting() {
    if (_selection.isCollapsed) {
      _typingMarks = {};
      _notify();
      return;
    }
    _format(_selection, (c, s, e) => c.mapMarks(s, e, (_) => {}));
  }

  /// Rewrites the formatting of every paragraph part in [range] with
  /// [change] as one undo step. The selection stays where it is.
  void _format(
    DocSelection range,
    InlineText Function(InlineText content, int start, int end) change,
  ) {
    final tx = _TransactionBuilder(this);
    final ops = <Operation>[];
    for (final slice in _selectedSlices(range)) {
      final block = _document.paragraph(slice.blockId);
      final updated = change(
        block.content,
        slice.start,
        slice.end,
      ).slice(slice.start, slice.end);
      if (updated == slice.content) continue;
      ops.add(DeleteText(block.id, slice.start, slice.content));
      ops.add(InsertText(block.id, slice.start, updated));
    }
    tx.addAll(ops);
    tx.commit(_selection, EditKind.other);
  }

  /// The part of each paragraph (also in table cells) covered by [range].
  /// Selected cells and a selected table count with all their text.
  List<_Slice> _selectedSlices(DocSelection range) {
    final wholeCells = _document.cellRange(range) != null;
    final (start, end) = _document.ordered(range);
    return [
      for (final block in _selectedLeaves(range))
        if (block is ParagraphBlock)
          () {
            final from = !wholeCells && block.id == start.blockId
                ? start.offset
                : 0;
            final to = !wholeCells && block.id == end.blockId
                ? end.offset
                : block.length;
            return _Slice(block.id, from, to, block.content.slice(from, to));
          }(),
    ];
  }

  /// The extent of the link touching [position] (the character before it,
  /// else after it), or null.
  DocSelection? _linkRangeAround(DocPosition position) {
    final block = _document.blockById(position.blockId);
    if (block is! ParagraphBlock) return null;
    final content = block.content;
    Mark? linkOf(int i) => i < 0 || i >= content.length
        ? null
        : content
              .marksOfChar(i)
              .where((m) => m.type == MarkType.link)
              .firstOrNull;
    var index = position.offset - 1;
    var link = linkOf(index);
    if (link == null) {
      index = position.offset;
      link = linkOf(index);
    }
    if (link == null) return null;
    var start = index;
    var end = index + 1;
    while (linkOf(start - 1) == link) {
      start--;
    }
    while (linkOf(end) == link) {
      end++;
    }
    return DocSelection(
      base: DocPosition(position.blockId, start),
      extent: DocPosition(position.blockId, end),
    );
  }

  // ---------------------------------------------------------------------------
  // Undo / redo

  bool undo() => _applyHistory(_history.popUndo());

  bool redo() => _applyHistory(_history.popRedo());

  bool _applyHistory(Transaction? t) {
    if (t == null) return false;
    _document = t.apply(_document);
    _selection = t.selectionAfter;
    _typingMarks = null;
    _notify();
    return true;
  }

  // ---------------------------------------------------------------------------
  // Internals

  String _newBlockId() {
    String id;
    do {
      id = 'b${_nextId++}';
    } while (_document.isIdTaken(id));
    return id;
  }

  void _checkSelection(DocSelection selection) {
    for (final p in [selection.base, selection.extent]) {
      if (!_document.isValid(p)) {
        throw ArgumentError('Invalid position $p for $_document.');
      }
    }
  }

  /// [position] moved to the start of the character it is inside of.
  DocPosition _snapped(DocPosition position) {
    final block = _document.blockById(position.blockId);
    if (block is! ParagraphBlock) return position;
    final offset = snapToCharBoundary(block.text, position.offset);
    return offset == position.offset
        ? position
        : position.copyWith(offset: offset);
  }

  DocSelection _moveExtent(DocPosition target, bool extend) => extend
      ? DocSelection(base: _selection.base, extent: target)
      : DocSelection.collapsed(target);

  DocPosition _clampedPosition(int blockIndex, int offset) =>
      _clampedIn(_document.blocks[blockIndex], offset);

  DocPosition _clampedIn(Block block, int offset) {
    final clamped = offset.clamp(0, block.length);
    return DocPosition(block.id, switch (block) {
      ParagraphBlock() => snapToCharBoundary(block.text, clamped),
      ImageBlock() || TableBlock() || DividerBlock() => clamped,
    });
  }

  static DocPosition _endOf(Block block) => DocPosition(block.id, block.length);

  /// The position one step before [p]: the previous character, the end of
  /// the previous block (in the same cell, else in the previous cell), ...
  /// Null at the document start.
  DocPosition? _positionBefore(DocPosition p) {
    final block = _document.blockById(p.blockId);
    if (p.offset > 0) {
      return switch (block) {
        ParagraphBlock() => p.copyWith(
          offset: previousCharBoundary(block.text, p.offset),
        ),
        // From after a table into its last cell.
        TableBlock() => _endOf(block.cells.last.blocks.last),
        ImageBlock() || DividerBlock() => p.copyWith(offset: 0),
      };
    }
    final k = _document.indexInParent(p.blockId);
    if (k > 0) return _endOf(_document.siblingsOf(p.blockId)[k - 1]);
    final cell = _document.cellLocation(p.blockId);
    if (cell == null) return null;
    final table = _document.blocks[cell.tableIndex] as TableBlock;
    final shown = table.cells.toList();
    final ordinal = shown.indexOf(table.cellAt(cell.row, cell.column));
    if (ordinal == 0) return DocPosition(table.id, 0);
    return _endOf(shown[ordinal - 1].blocks.last);
  }

  /// Mirror of [_positionBefore].
  DocPosition? _positionAfter(DocPosition p) {
    final block = _document.blockById(p.blockId);
    if (p.offset < block.length) {
      return switch (block) {
        ParagraphBlock() => p.copyWith(
          offset: nextCharBoundary(block.text, p.offset),
        ),
        // From before a table into its first cell.
        TableBlock() => DocPosition(block.cells.first.blocks.first.id, 0),
        ImageBlock() || DividerBlock() => p.copyWith(offset: 1),
      };
    }
    final siblings = _document.siblingsOf(p.blockId);
    final k = _document.indexInParent(p.blockId);
    if (k < siblings.length - 1) return DocPosition(siblings[k + 1].id, 0);
    final cell = _document.cellLocation(p.blockId);
    if (cell == null) return null;
    final table = _document.blocks[cell.tableIndex] as TableBlock;
    final shown = table.cells.toList();
    final ordinal = shown.indexOf(table.cellAt(cell.row, cell.column));
    if (ordinal == shown.length - 1) return DocPosition(table.id, 1);
    return DocPosition(shown[ordinal + 1].blocks.first.id, 0);
  }
}

/// The part of one paragraph covered by a selection.
class _Slice {
  _Slice(this.blockId, this.start, this.end, this.content);

  final String blockId;
  final int start;
  final int end;
  final InlineText content;
}

/// Builds a transaction step by step, applying each operation as it is added
/// so later steps can look at the intermediate document.
class _TransactionBuilder {
  _TransactionBuilder(this._editor)
    : _document = _editor._document,
      _selectionBefore = _editor._selection;

  final Editor _editor;
  final DocSelection _selectionBefore;
  final List<Operation> _ops = [];
  Document _document;

  /// The document with the operations so far applied.
  Document get document => _document;

  void add(Operation op) {
    _document = op.apply(_document);
    _ops.add(op);
  }

  /// Several operations applied together (see [applyOperations]): for
  /// many paragraphs at once, such as formatting a long selection.
  void addAll(List<Operation> ops) {
    _document = applyOperations(_document, ops);
    _ops.addAll(ops);
  }

  /// Splits the paragraph at [at]; returns the start of the new paragraph.
  /// The new block gets [format], or the split block's format.
  DocPosition split(DocPosition at, [BlockFormat? format]) {
    final id = _editor._newBlockId();
    add(
      SplitBlock(
        at.blockId,
        at.offset,
        id,
        format ?? _document.paragraph(at.blockId).format,
      ),
    );
    return DocPosition(id, 0);
  }

  /// [at] if it is in a paragraph (or table cell). Next to an image or
  /// table, adds an empty paragraph on that side (before it for offset 0,
  /// after it for 1) and returns its start, so text can be typed there.
  DocPosition textCaret(DocPosition at) {
    final block = _document.blockById(at.blockId);
    if (block is ParagraphBlock) return at;
    final line = ParagraphBlock(id: _editor._newBlockId());
    add(
      InsertBlock(
        _document.indexInParent(block.id) + at.offset,
        line,
        cellId: _document.parentOf(block.id),
      ),
    );
    return DocPosition(line.id, 0);
  }

  /// Replaces an image or table with an empty paragraph; returns its start.
  DocPosition replaceWithLine(Block block) {
    final index = _document.indexInParent(block.id);
    final cellId = _document.parentOf(block.id);
    final line = ParagraphBlock(id: _editor._newBlockId());
    // Insert first: a document (or cell) is never empty, even between
    // operations.
    add(InsertBlock(index, line, cellId: cellId));
    add(RemoveBlock(index + 1, block, cellId: cellId));
    return DocPosition(line.id, 0);
  }

  /// Deletes the editor's current selection (if any) and returns where the
  /// caret should go: always in a paragraph or cell, unless the selection
  /// was collapsed (or covered nothing) next to an image or table.
  ///
  /// A selected image or table becomes an empty line, like deleting a
  /// picture that sits on its own line in a word processor; typing then
  /// goes there. Selected table cells (from one cell to another) are
  /// emptied, and the caret goes to the first of them.
  DocPosition deleteSelection() {
    final selection = _selectionBefore;
    if (selection.isCollapsed) return selection.extent;
    final cells = _document.cellRange(selection);
    if (cells != null) return _emptyCells(cells);
    var (start, end) = _document.ordered(selection);

    // Just after an image or table (start) or just before one (end), it is
    // not selected: move that end to the neighbouring block (in the same
    // cell, for an image in a cell).
    if (_document.blockById(start.blockId) is! ParagraphBlock &&
        start.offset == 1) {
      final siblings = _document.siblingsOf(start.blockId);
      start = DocPosition(
        siblings[_document.indexInParent(start.blockId) + 1].id,
        0,
      );
    }
    if (_document.blockById(end.blockId) is! ParagraphBlock &&
        end.offset == 0) {
      final siblings = _document.siblingsOf(end.blockId);
      final previous = siblings[_document.indexInParent(end.blockId) - 1];
      end = DocPosition(previous.id, previous.length);
    }
    if (_document.compare(start, end) >= 0) return start;

    // Selected images and tables at either end become empty lines.
    final startBlock = _document.blockById(start.blockId);
    final endBlock = _document.blockById(end.blockId);
    if (startBlock is! ParagraphBlock) {
      final same = start.blockId == end.blockId;
      start = replaceWithLine(startBlock);
      if (same) return start;
    }
    if (endBlock is! ParagraphBlock) end = replaceWithLine(endBlock);

    if (start.blockId == end.blockId) {
      final content = _document.paragraph(start.blockId).content;
      add(
        DeleteText(
          start.blockId,
          start.offset,
          content.slice(start.offset, end.offset),
        ),
      );
      return start;
    }

    // 1. Delete the head of the last block.
    final last = _document.paragraph(end.blockId);
    if (end.offset > 0) {
      add(DeleteText(last.id, 0, last.content.slice(0, end.offset)));
    }
    // 2. Remove whole blocks (text, images, tables) in between, back to
    //    front so indices stay valid. Both ends are in the same cell, or
    //    both at the top level.
    final cellId = _document.parentOf(start.blockId);
    final startIndex = _document.indexInParent(start.blockId);
    final endIndex = _document.indexInParent(end.blockId);
    for (var i = endIndex - 1; i > startIndex; i--) {
      add(RemoveBlock(i, _document.blocksIn(cellId)[i], cellId: cellId));
    }
    // 3. Delete the tail of the first block.
    final first = _document.paragraph(start.blockId);
    if (start.offset < first.length) {
      add(
        DeleteText(first.id, start.offset, first.content.slice(start.offset)),
      );
    }
    // 4. Join what is left of the first and last blocks.
    add(MergeBlocks(first.id, last.id, start.offset, last.format));
    return start;
  }

  /// Empties the selected [cells] (each keeps one plain, empty paragraph);
  /// returns the start of the first one.
  DocPosition _emptyCells(CellRange cells) {
    final table = cells.table;
    TableBlockCell emptied(TableBlockCell cell) {
      final first = cell.blocks.first;
      // Spans and colour stay; only the content goes.
      return cell.copyWith(
        blocks: [
          ParagraphBlock(
            id: first is ParagraphBlock ? first.id : _editor._newBlockId(),
          ),
        ],
      );
    }

    final after = table.copyWith(
      rows: [
        for (var r = 0; r < table.rowCount; r++)
          [
            for (var c = 0; c < table.columnCount; c++)
              cells.contains(r, c)
                  ? emptied(table.cellAt(r, c))
                  : table.cellAt(r, c),
          ],
      ],
    );
    if (after != table) add(ReplaceBlock(table, after));
    final first = after.cellAt(cells.firstRow, cells.firstColumn);
    return DocPosition(first.blocks.first.id, 0);
  }

  void commit(DocSelection selectionAfter, EditKind kind) {
    if (_ops.isEmpty && selectionAfter == _selectionBefore) return;
    if (_document.isValid(selectionAfter.base) &&
        _document.isValid(selectionAfter.extent)) {
      selectionAfter = _document.normalizeSelection(selectionAfter);
    }
    for (final p in [selectionAfter.base, selectionAfter.extent]) {
      if (!_document.isValid(p)) {
        throw ArgumentError('Selection $selectionAfter is invalid after edit.');
      }
    }
    final editor = _editor;
    editor._document = _document;
    editor._selection = selectionAfter;
    editor._typingMarks = null;
    editor._history.record(
      Transaction(
        operations: _ops,
        selectionBefore: _selectionBefore,
        selectionAfter: selectionAfter,
        kind: kind,
      ),
      editor._clock(),
    );
    editor._notify();
  }
}
