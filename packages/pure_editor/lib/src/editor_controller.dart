import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:flutter/foundation.dart';

import 'find_controller.dart';

/// Connects an [Editor] from `pure_editor_core` to Flutter's [ChangeNotifier], so
/// widgets (the editor view, a toolbar, an undo button) can listen to it.
///
/// All commands live on [editor]; this class adds no editing logic.
class PureEditorController extends ChangeNotifier {
  PureEditorController({Document? document, this._readOnly = false})
    : editor = Editor(document: document) {
    editor.addListener(notifyListeners);
  }

  factory PureEditorController.fromPlainText(String text) {
    var next = 0;
    return PureEditorController(
      document: Document.fromPlainText(text, newId: () => 'p${next++}'),
    );
  }

  /// Parses (and sanitizes) [html]; see `parseHtml`.
  factory PureEditorController.fromHtml(String html, {bool readOnly = false}) =>
      PureEditorController(document: parseHtml(html), readOnly: readOnly);

  /// Reads [markdown] (CommonMark with GitHub's tables); see
  /// `parseMarkdown`.
  factory PureEditorController.fromMarkdown(
    String markdown, {
    bool readOnly = false,
  }) => PureEditorController(
    document: parseMarkdown(markdown),
    readOnly: readOnly,
  );

  final Editor editor;

  /// Whether the user can change the document. Read-only, the editor
  /// still shows it with its formatting; text can be selected, copied and
  /// searched, and a plain click or tap opens a link (through
  /// `PureEditor.onLinkTap`). Typing, pasting, cutting, undo, formatting,
  /// replace and resizing pictures or table columns are off, no caret is
  /// drawn, and phones show no keyboard. An [PureEditorToolbar] greys out its
  /// formatting buttons.
  ///
  /// It only guards the user's input: the app can still change the
  /// document through [editor].
  bool get readOnly => _readOnly;
  bool _readOnly;
  set readOnly(bool value) {
    if (_readOnly == value) return;
    _readOnly = value;
    if (value) find.showReplace = false;
    notifyListeners();
  }

  /// Find and replace in this editor's document.
  late final FindController find = FindController(editor);

  /// The current document as HTML; see `serializeHtml`.
  String toHtml() => serializeHtml(editor.document);

  /// The current document as Markdown; see `serializeMarkdown`. What
  /// Markdown can't say (colours, alignment, a picture's size, ...) is
  /// left out, or with [keepHtml] written as HTML inside the Markdown.
  String toMarkdown({bool keepHtml = false}) =>
      serializeMarkdown(editor.document, keepHtml: keepHtml);

  Document get document => editor.document;
  DocSelection get selection => editor.selection;

  @override
  void dispose() {
    editor.removeListener(notifyListeners);
    find.dispose();
    super.dispose();
  }
}
