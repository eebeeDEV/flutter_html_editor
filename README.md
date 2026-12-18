# html_editor

A rich-text / HTML editor for Flutter, built without third-party editor packages.

```
packages/
  editor_core/      pure Dart, zero runtime deps: document model, formatting,
                    operations, selection, undo/redo, HTML parse/serialize
  editor_flutter/   Flutter widget: custom render objects, caret, selection,
                    keyboard + IME input
example/            demo app
```

It is a Dart pub workspace: run `flutter pub get` once at the root.

## Commands

```bash
cd packages/editor_core && dart test           # core unit tests
cd packages/editor_flutter && flutter test      # widget tests
flutter analyze                                 # whole workspace
cd example && flutter run -d macos              # or windows, linux, chrome, ...
```

## Design in one paragraph

Every change is an `Operation` (`InsertText`, `DeleteText`, `SplitBlock`,
`MergeBlocks`, `InsertBlock`, `RemoveBlock`) that knows its exact inverse.
User commands on `Editor` build a `Transaction` (operations + selection
before/after); `UndoHistory` stores transactions and groups fast typing per
word. Blocks have stable ids, so positions are `(blockId, offset)`.
`EditorView` renders each block with its own `RenderBox` over a
`TextPainter`, keeps one editor-wide selection, and talks to the platform IME
through a single `DeltaTextInputClient`, exposing only the caret's paragraph
to it.

## Milestones

1. ✅ Core: paragraphs, typing, delete, split/merge, cross-block selection
   delete, undo/redo with grouping, tests
2. ✅ Widget: rendering, caret blink, click/drag/shift-click selection,
   arrows (layout-aware up/down), Enter/Backspace/Delete, Cmd/Ctrl+Z/Y/A,
   IME deltas with composing underline
3. ✅ Inline formatting: bold, italic, underline, strikethrough, code, links
   (text is stored as runs with marks); shortcuts and `EditorToolbar`;
   `parseHtml` (doubles as the sanitizer) and `serializeHtml`;
   `Editor.insertContent` for inserting formatted paragraphs
4. ✅ Block types: headings 1–3, bulleted/numbered lists with nesting
   (Tab/Shift+Tab), quotes, code blocks; Enter/Backspace list rules,
   markdown shortcuts (`# `, `- `, `1. `, `> `, ```` ``` ````), toolbar and
   shortcuts, nested-list HTML in and out
5. ✅ Images: `ImageBlock` (src, alt, width, left/center/right), caret
   before/after an image, Enter/Backspace/Delete around it, click to select,
   drag the corner to resize, image bar (align, edit, delete),
   `showImageDialog` (address or `pickImage` file → embedded data URI),
   `<img>` in and out of HTML with only safe sources (http(s), relative,
   raster `data:image/…`; no SVG); custom loading via `imageProvider`
6. ✅ Tables: `TableBlock` whose cells (`TableBlockCell`) hold their own
   paragraphs (any format) and images; click/arrows/Tab between cells (Tab
   in the last cell adds a row), cell-range selection, toolbar size picker
   and table menu (rows, columns, header row, delete), drag column borders
   or the right edge to resize, `<table>` in and out of HTML
   (thead/tbody/th, `<colgroup>` widths, colspan padded, nested tables
   flattened)
7. ✅ Clipboard and touch: Cmd/Ctrl+C/X/V and a right-click menu (Cut,
   Copy, Paste, Select all); copying puts plain text on the system
   clipboard and pasting it back into an editor keeps formatting, pictures
   and tables (selected cells paste as a table). Word, line and document
   movement and deletion the way each platform does it (Alt or Ctrl+arrows,
   Cmd+arrows, Home/End, Ctrl+Home/End, Alt/Cmd/Ctrl+Backspace). Touch:
   long press selects a word, double tap a word, triple tap the paragraph;
   draggable selection handles and the platform's selection toolbar; tap
   the caret for Paste. Soft-keyboard Backspace at a paragraph start
   joins it to the one before. On phones the toolbar has a button to
   collapse it to one row that scrolls sideways, and one to hide the
   keyboard; the caret stays in view when the keyboard opens.

## Known gaps

- Desktop-first: only tested in widget tests and on macOS so far.
- Touch: no handle for a collapsed caret (tap to move it); dragging a
  handle does not scroll the editor; resizing pictures and table columns
  is easiest with a mouse.
- Rich paste only works between editors in the same app: other apps get
  (and give) plain text. No HTML on the system clipboard yet.
- On the web, pasting goes through the browser (Cmd/Ctrl+V); the menu's
  Paste asks the browser to read the clipboard, which it may refuse.
- Word movement treats letters, digits and `_` as word characters; it does
  not use the platform's word-break rules (for example for Thai or
  Japanese). Line keys use the text layout.
- Grapheme clusters (flags, ZWJ emoji, combining accents) are not yet treated
  as one character; surrogate pairs are.
- IME composition steps are recorded in undo history individually.
- Up/down and hit-testing only see paragraphs currently laid out by the list.
- Tables: no merged cells or cell styling; no tables inside tables;
  tables are written as plain HTML without borders. Column widths are
  pixels: percentage widths in loaded HTML only count when the table has
  a pixel width. Lists inside quotes are
  flattened. Images inside lists, quotes or text lines become their own
  block (no inline images, no captions or text wrapping around images).
- Embedded images are stored in the HTML as base64, so large pictures make
  large documents; apps can upload files and insert URLs instead.
- On the web, pictures from servers without CORS headers are shown with a
  browser `<img>` element.
- Links open with ⌘/Ctrl-click through `onLinkTap`.
