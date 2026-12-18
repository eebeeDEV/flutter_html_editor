import 'operation.dart';
import 'transaction.dart';

/// Undo/redo stacks with grouping of consecutive typing or deleting.
///
/// Typing "hello" quickly produces five transactions but one undo step. A new
/// group starts when the kind of edit changes, when the caret moved in
/// between, after a pause longer than [groupWindow], after [breakGroup], or
/// when a word ends (typing a space after a non-space), like most editors.
final class UndoHistory {
  UndoHistory({
    this.groupWindow = const Duration(seconds: 1),
    this.maxDepth = 500,
  });

  final Duration groupWindow;
  final int maxDepth;

  final List<Transaction> _undo = [];
  final List<Transaction> _redo = [];
  DateTime? _lastRecordedAt;
  bool _groupBroken = true;

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  /// Records a transaction that was just applied.
  void record(Transaction transaction, DateTime now) {
    if (transaction.isEmpty) return;
    _redo.clear();

    final last = _undo.isEmpty ? null : _undo.last;
    if (last != null && _canMerge(last, transaction, now)) {
      _undo[_undo.length - 1] = last.followedBy(transaction);
    } else {
      _undo.add(transaction);
      if (_undo.length > maxDepth) _undo.removeAt(0);
    }
    _lastRecordedAt = now;
    _groupBroken = false;
  }

  /// Ends the current group; the next edit starts a new undo step.
  void breakGroup() => _groupBroken = true;

  /// The transaction to apply to undo the last step, or null.
  Transaction? popUndo() {
    if (_undo.isEmpty) return null;
    final t = _undo.removeLast();
    _redo.add(t);
    _groupBroken = true;
    return t.inverse;
  }

  /// The transaction to apply to redo the last undone step, or null.
  Transaction? popRedo() {
    if (_redo.isEmpty) return null;
    final t = _redo.removeLast();
    _undo.add(t);
    _groupBroken = true;
    return t;
  }

  void clear() {
    _undo.clear();
    _redo.clear();
    _groupBroken = true;
  }

  bool _canMerge(Transaction last, Transaction next, DateTime now) {
    if (_groupBroken) return false;
    if (next.kind == EditKind.other || next.kind != last.kind) return false;
    if (last.selectionAfter != next.selectionBefore) return false;
    final lastAt = _lastRecordedAt;
    if (lastAt == null || now.difference(lastAt) > groupWindow) return false;
    if (next.kind == EditKind.typing && _startsNewWord(last, next)) {
      return false;
    }
    return true;
  }
}

/// True when [next] types whitespace right after [last] typed a non-space,
/// so each word becomes its own undo step.
bool _startsNewWord(Transaction last, Transaction next) {
  final lastText = _typedText(last);
  final nextText = _typedText(next);
  if (lastText.isEmpty || nextText.isEmpty) return false;
  return _isSpace(nextText.codeUnitAt(0)) &&
      !_isSpace(lastText.codeUnitAt(lastText.length - 1));
}

String _typedText(Transaction t) {
  final buffer = StringBuffer();
  for (final op in t.operations) {
    // Only insertions count; deleting a replaced selection doesn't.
    if (op is InsertText) buffer.write(op.text);
  }
  return buffer.toString();
}

bool _isSpace(int c) => c == 0x20 || c == 0x09 || c == 0x0A || c == 0xA0;
