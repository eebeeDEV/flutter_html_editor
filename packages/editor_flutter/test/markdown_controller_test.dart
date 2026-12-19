import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a controller from Markdown, and back to Markdown', () {
    final controller = PureEditorController.fromMarkdown(
      '# Notes\n\nSome **bold** text.\n',
    );
    addTearDown(controller.dispose);
    expect(
      controller.toHtml(),
      '<h1>Notes</h1>\n<p>Some <strong>bold</strong> text.</p>\n',
    );
    expect(controller.toMarkdown(), '# Notes\n\nSome **bold** text.\n');
    controller.editor.setSelection(
      DocSelection(
        base: DocPosition(controller.document.blocks[1].id, 0),
        extent: DocPosition(controller.document.blocks[1].id, 4),
      ),
    );
    controller.editor.toggleMark(Mark.underline);
    expect(controller.toMarkdown(), '# Notes\n\nSome **bold** text.\n');
    expect(
      controller.toMarkdown(keepHtml: true),
      '# Notes\n\n<u>Some</u> **bold** text.\n',
    );
  });
}
