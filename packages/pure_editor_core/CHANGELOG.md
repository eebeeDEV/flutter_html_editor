## 0.1.0

First release.

* The document model of PureEditor: paragraphs, headings, lists,
  checklists, quotes, code blocks, pictures, tables and lines, with
  formatting marks and right-to-left text.
* `Editor`: editing commands with undo and redo, working on their own
  without Flutter.
* HTML in and out (`parseHtml`, `serializeHtml`), keeping only what the
  editor knows, so untrusted HTML comes out clean.
* Markdown in and out (`parseMarkdown`, `serializeMarkdown`), CommonMark
  with GitHub's tables and checklists.
