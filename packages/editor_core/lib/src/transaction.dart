import 'document.dart';
import 'operation.dart';
import 'position.dart';

/// What kind of user action produced a [Transaction]. Used to group
/// consecutive edits of the same kind into a single undo step.
enum EditKind {
  typing,
  deleteBackward,
  deleteForward,

  /// A step of an input method's composition (Chinese, Japanese, Korean,
  /// dead-key accents): all steps up to the committed text are one undo
  /// step, however long the user takes.
  composing,

  /// Never merged with neighbours: newline, paste, formatting, ...
  other,
}

/// One user-visible edit: a list of operations plus the selection before and
/// after, so undo can put the caret back where it was.
final class Transaction {
  Transaction({
    required List<Operation> operations,
    required this.selectionBefore,
    required this.selectionAfter,
    this.kind = EditKind.other,
  }) : operations = List.unmodifiable(operations);

  final List<Operation> operations;
  final DocSelection selectionBefore;
  final DocSelection selectionAfter;
  final EditKind kind;

  bool get isEmpty => operations.isEmpty;

  Document apply(Document document) =>
      operations.fold(document, (doc, op) => op.apply(doc));

  Transaction get inverse => Transaction(
    operations: [for (final op in operations.reversed) op.inverse],
    selectionBefore: selectionAfter,
    selectionAfter: selectionBefore,
    kind: kind,
  );

  /// This transaction followed by [next], as one.
  Transaction followedBy(Transaction next) => Transaction(
    operations: [...operations, ...next.operations],
    selectionBefore: selectionBefore,
    selectionAfter: next.selectionAfter,
    kind: kind,
  );

  @override
  String toString() => 'Transaction($kind, $operations)';
}
