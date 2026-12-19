import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show TextRange;

/// Find and replace for one [Editor]: the search, its matches, and which
/// one is current. The editor view draws the matches and shows a find bar
/// while [isOpen]; a toolbar or app can drive it too.
///
/// The current match is the one the editor's selection covers: going to a
/// match selects it, so it can be typed over, copied or formatted.
class FindController extends ChangeNotifier {
  FindController(this.editor) {
    editor.addListener(_onEditorChanged);
  }

  final Editor editor;

  bool _isOpen = false;
  bool _showReplace = false;
  String _query = '';
  bool _matchCase = false;
  bool _wholeWord = false;

  /// The find bar is shown.
  bool get isOpen => _isOpen;

  /// The find bar shows its replace row.
  bool get showReplace => _showReplace;

  String get query => _query;
  bool get matchCase => _matchCase;
  bool get wholeWord => _wholeWord;

  Document? _searched;
  List<TextMatch> _matches = const [];
  Map<String, List<TextRange>> _byBlock = const {};

  /// Every match of [query] in the current document, in document order;
  /// none while the find bar is closed.
  List<TextMatch> get matches {
    _refresh();
    return _matches;
  }

  /// The matches in paragraph [blockId], for drawing.
  List<TextRange> matchesIn(String blockId) {
    _refresh();
    return _byBlock[blockId] ?? const [];
  }

  /// Index in [matches] of the match the selection covers, if any.
  int? get currentIndex {
    final all = matches;
    if (all.isEmpty) return null;
    final (start, end) = editor.document.ordered(editor.selection);
    if (start.blockId != end.blockId) return null;
    for (var i = 0; i < all.length; i++) {
      final m = all[i];
      if (m.blockId == start.blockId &&
          m.start == start.offset &&
          m.end == end.offset) {
        return i;
      }
    }
    return null;
  }

  /// Counts up each time a match is gone to, so the view can scroll it
  /// into view (even when it is far off and not laid out yet).
  int get revealRequest => _revealRequest;
  int _revealRequest = 0;

  void _refresh() {
    final document = editor.document;
    if (identical(document, _searched)) return;
    _searched = document;
    _matches = _isOpen
        ? findText(
            document,
            _query,
            matchCase: _matchCase,
            wholeWord: _wholeWord,
          )
        : const [];
    final byBlock = <String, List<TextRange>>{};
    for (final m in _matches) {
      (byBlock[m.blockId] ??= []).add(TextRange(start: m.start, end: m.end));
    }
    _byBlock = byBlock;
  }

  void _research() {
    _searched = null;
    notifyListeners();
  }

  Document? _lastDocument;
  DocSelection? _lastSelection;

  void _onEditorChanged() {
    if (!_isOpen) return;
    // Only a changed document or selection changes what is drawn or
    // counted ("3 of 12").
    if (identical(editor.document, _lastDocument) &&
        editor.selection == _lastSelection) {
      return;
    }
    _lastDocument = editor.document;
    _lastSelection = editor.selection;
    notifyListeners();
  }

  /// Shows the find bar (with its replace row if [replace]). A selection
  /// within one line becomes the search.
  void open({bool replace = false}) {
    final (start, end) = editor.document.ordered(editor.selection);
    if (!editor.selection.isCollapsed && start.blockId == end.blockId) {
      final selected = editor.selectedText;
      if (selected.isNotEmpty && !selected.contains('\n')) _query = selected;
    }
    _isOpen = true;
    if (replace) _showReplace = true;
    _openRequest++;
    _research();
  }

  /// Counts up each time [open] is called, so the find bar can take the
  /// keyboard focus (also when it was open already).
  int get openRequest => _openRequest;
  int _openRequest = 0;

  /// Hides the find bar and its highlights; the selection stays.
  void close() {
    if (!_isOpen) return;
    _isOpen = false;
    _showReplace = false;
    _research();
  }

  set showReplace(bool value) {
    if (_showReplace == value) return;
    _showReplace = value;
    notifyListeners();
  }

  /// Searches for [value], and goes to the first match at or after the
  /// selection (as typing in the find bar does).
  set query(String value) {
    if (_query == value) return;
    _query = value;
    _research();
    _goFromSelection();
  }

  set matchCase(bool value) {
    if (_matchCase == value) return;
    _matchCase = value;
    _research();
    _goFromSelection();
  }

  set wholeWord(bool value) {
    if (_wholeWord == value) return;
    _wholeWord = value;
    _research();
    _goFromSelection();
  }

  void _goFromSelection() {
    final all = matches;
    if (all.isEmpty) return;
    final (start, _) = editor.document.ordered(editor.selection);
    final i = all.indexWhere((m) => _compare(m, start) >= 0);
    _goTo(i < 0 ? 0 : i);
  }

  int _compare(TextMatch m, DocPosition p) =>
      editor.document.compare(DocPosition(m.blockId, m.start), p);

  /// Selects the next match after the selection (after the last, the
  /// first). Returns false if there is none.
  bool next() {
    final all = matches;
    if (all.isEmpty) return false;
    final current = currentIndex;
    if (current != null) return _goTo((current + 1) % all.length);
    final (start, _) = editor.document.ordered(editor.selection);
    final i = all.indexWhere((m) => _compare(m, start) >= 0);
    return _goTo(i < 0 ? 0 : i);
  }

  /// Selects the match before the selection (before the first, the last).
  bool previous() {
    final all = matches;
    if (all.isEmpty) return false;
    final current = currentIndex;
    if (current != null) {
      return _goTo((current - 1 + all.length) % all.length);
    }
    final (start, _) = editor.document.ordered(editor.selection);
    final i = all.lastIndexWhere((m) => _compare(m, start) < 0);
    return _goTo(i < 0 ? all.length - 1 : i);
  }

  bool _goTo(int index) {
    editor.setSelection(matches[index].selection);
    _revealRequest++;
    notifyListeners();
    return true;
  }

  /// Replaces the current match with [replacement] and goes to the next
  /// one. Without a current match, goes to the next match first (so a
  /// first press shows what will be replaced). Returns false if there is
  /// nothing to replace.
  bool replace(String replacement) {
    final current = currentIndex;
    if (current == null) return next();
    final match = matches[current];
    editor.replaceMatch(match, replacement);
    // The caret after the replacement, so the next match is after it.
    final (_, end) = editor.document.ordered(editor.selection);
    editor.setSelection(DocSelection.collapsed(end));
    if (matches.isNotEmpty) {
      next();
    } else {
      _revealRequest++;
      notifyListeners();
    }
    return true;
  }

  /// Replaces every match with [replacement], as one undo step. Returns
  /// how many were replaced.
  int replaceAll(String replacement) {
    final all = matches;
    if (all.isEmpty) return 0;
    editor.replaceAllMatches(all, replacement);
    _revealRequest++;
    notifyListeners();
    return all.length;
  }

  @override
  void dispose() {
    editor.removeListener(_onEditorChanged);
    super.dispose();
  }
}
