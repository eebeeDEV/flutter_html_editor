import 'block.dart';
import 'document.dart';
import 'inline_text.dart';

/// The smallest unit of change to a [Document].
///
/// Every operation carries enough data to build its exact [inverse], which is
/// what makes undo/redo work: undoing an edit means applying the inverses of
/// its operations in reverse order.
///
/// [apply] checks its preconditions and throws a [StateError] if the document
/// does not match, so a bug shows up where it happens instead of silently
/// corrupting the document.
///
/// Formatting has no operation of its own: it is a [DeleteText] of the old
/// formatted text followed by an [InsertText] of the same text with new
/// marks, which keeps undo exact with only two text operations.
sealed class Operation {
  const Operation();

  Document apply(Document document);

  Operation get inverse;
}

/// An operation that changes one paragraph's text or format and nothing
/// else, so several can be applied together (see [applyOperations]).
sealed class ParagraphOperation extends Operation {
  const ParagraphOperation();

  String get blockId;

  /// [block] (paragraph [blockId]) with this operation applied.
  ParagraphBlock applyTo(ParagraphBlock block);

  @override
  Document apply(Document document) =>
      document.replaceBlock(applyTo(document.paragraph(blockId)));
}

/// Applies [operations] in order. Runs of [ParagraphOperation]s are
/// applied to their paragraphs first and put in the document together,
/// so formatting thousands of paragraphs builds one document, not
/// thousands.
Document applyOperations(Document document, Iterable<Operation> operations) {
  final pending = <String, ParagraphBlock>{};
  void flush() {
    if (pending.isEmpty) return;
    document = document.replaceBlocks(pending.values);
    pending.clear();
  }

  for (final op in operations) {
    if (op is ParagraphOperation) {
      final block = pending[op.blockId] ?? document.paragraph(op.blockId);
      pending[op.blockId] = op.applyTo(block);
    } else {
      flush();
      document = op.apply(document);
    }
  }
  flush();
  return document;
}

/// Inserts formatted [content] into paragraph [blockId] at [offset].
final class InsertText extends ParagraphOperation {
  const InsertText(this.blockId, this.offset, this.content);

  @override
  final String blockId;
  final int offset;
  final InlineText content;

  /// The inserted text without formatting.
  String get text => content.text;

  @override
  ParagraphBlock applyTo(ParagraphBlock block) {
    _checkOffset(offset, block);
    return block.copyWith(
      content: block.content.replaceRange(offset, offset, content),
    );
  }

  @override
  Operation get inverse => DeleteText(blockId, offset, content);

  @override
  String toString() => 'InsertText($blockId:$offset, $content)';
}

/// Deletes [content] from paragraph [blockId] at [offset].
///
/// Stores the deleted text with its formatting (not just its length) so the
/// inverse can restore it, and so [apply] can verify it is deleting what it
/// expects.
final class DeleteText extends ParagraphOperation {
  const DeleteText(this.blockId, this.offset, this.content);

  @override
  final String blockId;
  final int offset;
  final InlineText content;

  String get text => content.text;

  @override
  ParagraphBlock applyTo(ParagraphBlock block) {
    _checkOffset(offset, block);
    final end = offset + content.length;
    if (end > block.length || block.content.slice(offset, end) != content) {
      throw StateError(
        'DeleteText: $content not found at $blockId:$offset in '
        '${block.content}.',
      );
    }
    return block.copyWith(
      content: block.content.replaceRange(offset, end, InlineText.empty),
    );
  }

  @override
  Operation get inverse => InsertText(blockId, offset, content);

  @override
  String toString() => 'DeleteText($blockId:$offset, $content)';
}

/// Splits paragraph [blockId] at [offset]; the text after [offset] moves into
/// a new block [newBlockId] with [newFormat], directly after it.
final class SplitBlock extends Operation {
  const SplitBlock(this.blockId, this.offset, this.newBlockId, this.newFormat);

  final String blockId;
  final int offset;
  final String newBlockId;
  final BlockFormat newFormat;

  @override
  Document apply(Document document) {
    final block = document.paragraph(blockId);
    _checkOffset(offset, block);
    if (document.contains(newBlockId)) {
      throw StateError('SplitBlock: id "$newBlockId" already exists.');
    }
    // In a table cell, the new paragraph stays in that cell.
    final cellId = document.parentOf(blockId);
    final index = document.indexInParent(blockId);
    return document
        .replaceBlock(block.copyWith(content: block.content.slice(0, offset)))
        .insertBlock(
          index + 1,
          ParagraphBlock(
            id: newBlockId,
            content: block.content.slice(offset),
            format: newFormat,
          ),
          cellId: cellId,
        );
  }

  @override
  Operation get inverse => MergeBlocks(blockId, newBlockId, offset, newFormat);

  @override
  String toString() => 'SplitBlock($blockId:$offset → $newBlockId $newFormat)';
}

/// Appends paragraph [sourceId] to the paragraph directly before it,
/// [targetId], and removes [sourceId].
///
/// The merged block keeps the target's format. [joinOffset] (the target's
/// length before the merge) and [sourceFormat] are recorded so the inverse
/// can recreate the source exactly.
final class MergeBlocks extends Operation {
  const MergeBlocks(
    this.targetId,
    this.sourceId,
    this.joinOffset,
    this.sourceFormat,
  );

  final String targetId;
  final String sourceId;
  final int joinOffset;
  final BlockFormat sourceFormat;

  @override
  Document apply(Document document) {
    final target = document.paragraph(targetId);
    final source = document.paragraph(sourceId);
    final cellId = document.parentOf(targetId);
    final targetIndex = document.indexInParent(targetId);
    if (document.parentOf(sourceId) != cellId ||
        document.indexInParent(sourceId) != targetIndex + 1) {
      throw StateError('MergeBlocks: $sourceId does not follow $targetId.');
    }
    if (target.length != joinOffset) {
      throw StateError(
        'MergeBlocks: $targetId has length ${target.length}, '
        'expected $joinOffset.',
      );
    }
    if (source.format != sourceFormat) {
      throw StateError(
        'MergeBlocks: $sourceId is ${source.format}, expected $sourceFormat.',
      );
    }
    return document
        .replaceBlock(target.copyWith(content: target.content + source.content))
        .removeBlockAt(targetIndex + 1, cellId: cellId);
  }

  @override
  Operation get inverse =>
      SplitBlock(targetId, joinOffset, sourceId, sourceFormat);

  @override
  String toString() => 'MergeBlocks($sourceId → $targetId:$joinOffset)';
}

/// Changes paragraph [blockId]'s format from [before] to [after]: heading,
/// list item, quote, list nesting level, ...
final class SetBlockFormat extends ParagraphOperation {
  const SetBlockFormat(this.blockId, this.before, this.after);

  @override
  final String blockId;
  final BlockFormat before;
  final BlockFormat after;

  @override
  ParagraphBlock applyTo(ParagraphBlock block) {
    if (block.format != before) {
      throw StateError(
        'SetBlockFormat: $blockId is ${block.format}, expected $before.',
      );
    }
    return block.copyWith(format: after);
  }

  @override
  Operation get inverse => SetBlockFormat(blockId, after, before);

  @override
  String toString() => 'SetBlockFormat($blockId, $before → $after)';
}

/// Replaces [before] with [after], which has the same id: resizing,
/// aligning or editing an image, for example.
final class ReplaceBlock extends Operation {
  ReplaceBlock(this.before, this.after) {
    if (before.id != after.id) {
      throw ArgumentError(
        'ReplaceBlock: ids differ (${before.id}, ${after.id}).',
      );
    }
  }

  final Block before;
  final Block after;

  @override
  Document apply(Document document) {
    if (document.blockById(before.id) != before) {
      throw StateError('ReplaceBlock: ${before.id} is not $before.');
    }
    return document.replaceBlock(after);
  }

  @override
  Operation get inverse => ReplaceBlock(after, before);

  @override
  String toString() => 'ReplaceBlock($before → $after)';
}

/// Inserts [block] at [index] among the top-level blocks, or among the
/// blocks of table cell [cellId].
final class InsertBlock extends Operation {
  const InsertBlock(this.index, this.block, {this.cellId});

  final int index;
  final Block block;
  final String? cellId;

  @override
  Document apply(Document document) {
    if (document.contains(block.id)) {
      throw StateError('InsertBlock: id "${block.id}" already exists.');
    }
    return document.insertBlock(index, block, cellId: cellId);
  }

  @override
  Operation get inverse => RemoveBlock(index, block, cellId: cellId);

  @override
  String toString() =>
      'InsertBlock(${cellId == null ? '' : '$cellId:'}$index, $block)';
}

/// Removes [block], which must be at [index] (among the top-level blocks,
/// or among the blocks of table cell [cellId]) and equal to [block].
final class RemoveBlock extends Operation {
  const RemoveBlock(this.index, this.block, {this.cellId});

  final int index;
  final Block block;
  final String? cellId;

  @override
  Document apply(Document document) {
    final list = document.blocksIn(cellId);
    if (index >= list.length || list[index] != block) {
      throw StateError('RemoveBlock: $block is not at index $index.');
    }
    return document.removeBlockAt(index, cellId: cellId);
  }

  @override
  Operation get inverse => InsertBlock(index, block, cellId: cellId);

  @override
  String toString() =>
      'RemoveBlock(${cellId == null ? '' : '$cellId:'}$index, $block)';
}

void _checkOffset(int offset, ParagraphBlock block) {
  if (offset < 0 || offset > block.length) {
    throw StateError(
      'Offset $offset is outside block ${block.id} (length ${block.length}).',
    );
  }
}
