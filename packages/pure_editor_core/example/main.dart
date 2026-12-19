// Converting and cleaning HTML and Markdown without Flutter:
// dart run example/main.dart
import 'package:pure_editor_core/pure_editor_core.dart';

void main() {
  // HTML to Markdown.
  final document = parseHtml(
    '<h1>Shopping</h1><ul><li><b>Milk</b></li><li>Bread</li></ul>',
  );
  print(serializeMarkdown(document));

  // Markdown to HTML.
  print(
    serializeHtml(
      parseMarkdown('Some *emphasis* and a [link](https://dart.dev).'),
    ),
  );

  // Untrusted HTML comes out clean: the script and the handler are gone.
  print(
    serializeHtml(
      parseHtml('<p onclick="steal()">Hi<script>evil()</script></p>'),
    ),
  );

  // Editing with undo.
  final editor = Editor(document: parseHtml('<p>Hello</p>'));
  editor.selectAll();
  editor.toggleMark(Mark.bold);
  print(serializeHtml(editor.document)); // <p><strong>Hello</strong></p>
  editor.undo();
  print(serializeHtml(editor.document)); // <p>Hello</p>
}
