import 'package:editor_core/editor_core.dart';
import 'package:flutter/foundation.dart';

import 'find_controller.dart';

/// Connects an [Editor] from `editor_core` to Flutter's [ChangeNotifier], so
/// widgets (the editor view, a toolbar, an undo button) can listen to it.
///
/// All commands live on [editor]; this class adds no editing logic.
class EditorController extends ChangeNotifier {
  EditorController({Document? document}) : editor = Editor(document: document) {
    editor.addListener(notifyListeners);
  }

  factory EditorController.fromPlainText(String text) {
    var next = 0;
    return EditorController(
      document: Document.fromPlainText(text, newId: () => 'p${next++}'),
    );
  }

  /// Parses (and sanitizes) [html]; see `parseHtml`.
  factory EditorController.fromHtml(String html) =>
      EditorController(document: parseHtml(html));

  final Editor editor;

  /// Find and replace in this editor's document.
  late final FindController find = FindController(editor);

  /// The current document as HTML; see `serializeHtml`.
  String toHtml() => serializeHtml(editor.document);

  Document get document => editor.document;
  DocSelection get selection => editor.selection;

  @override
  void dispose() {
    editor.removeListener(notifyListeners);
    find.dispose();
    super.dispose();
  }
}
