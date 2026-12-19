# PureEditor

A rich-text / HTML editor for Flutter, written in pure Dart: no
third-party editor packages, no web view. Apps use `PureEditor`,
`PureEditorController` and `PureEditorToolbar` from the `pure_editor`
package, which builds on the pure-Dart `pure_editor_core`.

![The toolbar above a document with every kind of text](packages/pure_editor/screenshots/editor.png)

The same document in a dark theme:

![The same document in a dark theme](packages/pure_editor/screenshots/editor_dark.png)

```
packages/
  pure_editor_core/   pure Dart, zero runtime deps: document model,
                      formatting, operations, selection, undo/redo, HTML and
                      Markdown parse/serialize
  pure_editor/        Flutter widget: custom render objects, caret,
                      selection, keyboard + IME input
example/              demo app
```

It is a Dart pub workspace: run `flutter pub get` once at the root.

How to use it, one small example per feature:
[pure_editor](packages/pure_editor/README.md) (the widget) and
[pure_editor_core](packages/pure_editor_core/README.md) (pure Dart: converting and
cleaning HTML and Markdown, building documents).

## Commands

```bash
cd packages/pure_editor_core && dart test           # core unit tests
cd packages/pure_editor && flutter test      # widget tests
cd packages/pure_editor_core && dart run tool/benchmark.dart  # long-document timings
flutter analyze                                 # whole workspace
cd example && flutter run -d macos              # or windows, linux, chrome, ...
cd example && dart run tool/check_readme_snippets.dart  # README examples compile
cd example && flutter test tool/screenshot_test.dart    # redraws the screenshot
```

## Design in one paragraph

Every change is an `Operation` (`InsertText`, `DeleteText`, `SplitBlock`,
`MergeBlocks`, `InsertBlock`, `RemoveBlock`) that knows its exact inverse.
User commands on `Editor` build a `Transaction` (operations + selection
before/after); `UndoHistory` stores transactions and groups fast typing per
word. Blocks have stable ids, so positions are `(blockId, offset)`.
`PureEditor` renders each block with its own `RenderBox` over a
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
   (text is stored as runs with marks); shortcuts and `PureEditorToolbar`;
   `parseHtml` (doubles as the sanitizer) and `serializeHtml`;
   `Editor.insertContent` for inserting formatted paragraphs
4. ✅ Block types: headings 1–3, bulleted/numbered lists with nesting
   (Tab/Shift+Tab), quotes, code blocks; Enter/Backspace list rules,
   markdown shortcuts (`# `, `- `, `1. `, `> `, ```` ``` ````), toolbar and
   shortcuts, nested-list HTML in and out
5. ✅ Images: `ImageBlock` (src, alt, width, left/center/right), caret
   before/after an image, Enter/Backspace/Delete around it, click to select,
   drag the corner to resize, image bar (align, wrap text, caption, edit,
   delete),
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
   Copy, Paste, Select all). Copying puts plain text and HTML on the
   system clipboard, so mail, office suites and browsers keep the
   formatting; pasting HTML from them (Google Docs, Word, web pages) goes
   through the HTML parser, which keeps what the editor supports and drops
   anything unsafe. Between editors, formatting, pictures and tables come
   back exactly (selected cells paste as a table). The HTML clipboard is a
   small plugin in `pure_editor` (`RichClipboard`): native code for
   macOS, iOS and Android, the browser's clipboard events on the web. Word, line and document
   movement and deletion the way each platform does it (Alt or Ctrl+arrows,
   Cmd+arrows, Home/End, Ctrl+Home/End, Alt/Cmd/Ctrl+Backspace). Touch:
   long press selects a word, double tap a word, triple tap the paragraph;
   draggable selection handles and the platform's selection toolbar; tap
   the caret for Paste. Soft-keyboard Backspace at a paragraph start
   joins it to the one before. On phones the toolbar has a button to
   collapse it to one row that scrolls sideways, and one to hide the
   keyboard; the caret stays in view when the keyboard opens.
8. ✅ Colours and alignment: text colour and highlight marks
   (`Mark.textColor`, `Mark.highlight`, 0xRRGGBB) with swatch pickers in
   the toolbar (`textColors`, `highlightColors`); paragraph alignment
   (left, center, right, justify) in `BlockFormat.alignment`, from the
   toolbar's alignment menu or Cmd/Ctrl+Shift+L/E/R/J, kept when a block
   changes type or indent. HTML: `<span style="color / background-color">`
   and `style="text-align"` out; in, also `<font color>`, `<mark>`, the
   `background` shorthand, `rgb()`/named colours and class rules. Black
   text and white backgrounds in pasted HTML count as no colour (Google
   Docs sets them on everything).
9. ✅ Merged table cells: `TableBlockCell.rowSpan` and `columnSpan`. The
   cells a merged cell covers stay in the grid (rows stay rectangular)
   but are hidden: they hold no positions, and `TableBlock.cells` skips
   them. Merge cells and Split cell in the table menu (`Editor.mergeCells`,
   `splitCells`); merging joins the cells' contents. Selections, Tab,
   arrow keys and inserting or deleting rows and columns work around
   merged cells, and copying cells keeps them. HTML `rowspan` and
   `colspan` in and out, placed the way browsers do. The table is drawn
   by its own grid render object, since Flutter's `Table` has no spans.
10. ✅ Cell colours: `TableBlockCell.background` (0xRRGGBB), set for the
    caret's cell or the selected cells from the table menu's Cell colour
    swatches (`Editor.setCellBackground`, `PureEditorToolbar.cellColors`).
    Kept when cells are emptied, merged (the first cell's colour), split
    (the freed cells share it) and copied. HTML: `background-color` on
    `<td>`/`<th>`; in, also `bgcolor`, the `background` shorthand, class
    rules and a row's colour for its cells; white counts as none.
11. ✅ Text handling: the caret, Backspace, Delete and selections treat a
    user-perceived character as one (Unicode grapheme clusters, UAX #29):
    flags, emoji with skin tones, ZWJ sequences and keycaps, letters with
    combining accents, Hangul jamo, CR LF. The core does it itself
    (`grapheme.dart`, its table generated from Unicode 15.1 data). An input
    method's composition (Chinese, Japanese, Korean, dead-key accents) is
    one undo step per committed word (`EditKind.composing`).
12. ✅ Touch: a tap puts a round handle under the caret to drag it with a
    finger (a tap on it opens Paste / Select all; typing or a mouse hides
    it). Dragging a selection or caret handle, a long-press selection or
    a mouse selection near the editor's top or bottom edge scrolls it,
    faster the closer it gets. On phones and tablets the picture's resize
    corner and table column borders have finger-sized grab areas; a
    sideways drag near a border resizes the columns, while a tap still
    places the caret and an up or down drag still scrolls.
13. ✅ Find and replace: ⌘F / Ctrl+F (or the toolbar's search button)
    opens a find bar over the editor; a selected word becomes the search.
    Every match is highlighted (also in table cells) and "3 of 12" counts
    them; Enter / Shift+Enter or ⌘G / ⇧⌘G go to the next or previous one
    (selecting it, scrolling to it however far), with match case and whole
    word toggles. ⌥⌘F / Ctrl+H shows the replace row: Replace (keeps the
    match's formatting, then goes on) and Replace all (one undo step).
    Escape closes it. In the core: `findText`, `Editor.replaceMatch` and
    `Editor.replaceAllMatches`; in Flutter: `controller.find`
    (`FindController`) and `FindBar`.
14. ✅ Read-only and placeholder: `controller.readOnly` (or
    `PureEditorController(readOnly: true)`) keeps the document from being
    changed by the user: no typing, paste, cut, undo, formatting, replace,
    or resizing of pictures and table columns, no caret and no phone
    keyboard. Selecting, copying, arrow keys and Find still work, a plain
    click or tap opens a link, and the toolbar greys out everything but
    Find. The app can still change the document through `editor`.
    `PureEditor(placeholder: 'Write…')` shows a grey hint while the
    document is empty (`placeholderStyle` to restyle it).
15. ✅ Table borders: each table has lines of a width (none, thin,
    medium, thick), a colour and rounded outer corners (none, 4, 8, 12 or
    16px), set from the table menu's Borders item
    (`Editor.setTableBorder`, one undo step). New tables get thin light
    grey lines; a table without lines shows faint dashed guides while
    editing (not when read-only, not in the HTML). HTML: `border` on every
    cell with `border-collapse: collapse`; in, also a cell's or table's
    `border` shorthand and longhands (Word's `solid windowtext 1pt`
    included) and the old `border` / `bordercolor` attributes. Rounded
    tables are written with `border-collapse: separate`, each cell drawing
    its own lines and the corner cells rounded; Outlook on Windows and Word
    show them with square corners.
16. ✅ Whole rows and columns: a click just left of a table's row (or
    in the first few pixels of it) selects the row, just above a column
    the column; drag along the edge or Shift-click for more, a finger tap
    works too. The pointer becomes an arrow there (the system's resize
    arrows: Flutter can't show custom pointers). Also
    `Editor.selectTableRows` and `selectTableColumns`.
17. ✅ Windows clipboard: copy and paste carry HTML ("HTML Format")
    as well as text, so formatting comes in from Word, browsers and other
    apps and goes out to them. Called from Dart through `dart:ffi` (no
    plugin, no package). Not yet tried on a real Windows machine.
18. ✅ Cell padding: each table has one padding for its cells, set from
    the table menu's Cell padding item (Default, None, 4, 8, 12 or 16px;
    `Editor.setTableCellPadding`, one undo step). Default is the editor's
    own (`PureEditorStyles.tableCellPadding`) and writes nothing to the HTML;
    otherwise every cell gets `padding`. In, a cell's `padding` (its
    largest side, in px, pt, em, cm…) or the table's `cellpadding`.
19. ✅ Vertical alignment: each cell's content sits at the top, middle
    or bottom when its row is taller, set from the table menu for the
    caret's cell or all selected cells (`Editor.setCellVerticalAlign`, one
    undo step). HTML: `vertical-align` on cells that aren't top; in, also
    `valign` and a row's alignment for its cells.
20. ✅ Long documents: edits that touch many paragraphs (formatting a long
    selection, Replace all, their undo) apply in one go, and a paragraph
    edit no longer rebuilds the document's lookups. At 10,000 paragraphs:
    bold over everything 30 ms (was 34 s), a keystroke 0.04 ms in the
    core. The view scrolls to a caret or match that is far off
    (Ctrl+End, Find, arrows after scrolling away), and Page Up/Down move
    by a screen (Shift selects).
21. ✅ Image captions: a `caption` line under a picture (smaller, grey,
    aligned like the picture and following it when it is realigned),
    added or reached with the image bar's Caption button
    (`Editor.editCaption`, `captionOf`) or the text style menu. Enter at
    its end goes on with a normal paragraph; Backspace in an empty one
    removes it. Written and read as
    `<figure><img><figcaption>…</figcaption></figure>`.
22. ✅ Text flowing around pictures: `ImageAlign.floatLeft` and
    `floatRight` (the image bar's two "Wrap text" buttons). The text
    blocks after the picture (and its caption) run beside it, then on at
    full width below it; tables and other pictures go below it. Written
    as CSS `float` (on the `<figure>` when there is a caption); `float`
    and the old `align="left|right"` are read back.
23. ✅ Drag and drop: selected text or a picture can be dragged elsewhere
    in the document (with Alt/Option held, copied); a caret shows where
    it will go, and it is one undo step (`Editor.moveSelectionTo`).
    Pictures (PNG, JPEG, GIF, WebP, recognised by their bytes) can be
    dropped onto the editor from outside the app, in a browser, on macOS
    and on Windows; they are embedded as `data:` URIs, or the app gives
    their address with `PureEditor.onImageDropped` (to upload them, say).
    `dropImages: false` turns it off; `maxDroppedImageBytes` limits size
    (10 MB). The image bar is now placed with
    `OverlayPortal.overlayChildLayoutBuilder` (its tooltips work again).
24. ✅ Markdown in and out: `parseMarkdown` / `PureEditorController.fromMarkdown`
    read CommonMark with GitHub's tables, `~~strikethrough~~` and bare
    `https://` links (the Markdown becomes HTML, read by `parseHtml`, so
    HTML inside it is kept and made safe). `serializeMarkdown` /
    `controller.toMarkdown()` write it back: what Markdown has no syntax
    for (underline, colours, fonts, alignment, picture size and
    placement, captions, table styling, merged cells) is left out, or
    with `keepHtml: true` written as HTML inside the Markdown, which
    reads back to the same document. The demo's code panel switches
    between HTML and Markdown, and Load takes either.
25. ✅ Translatable texts: every text the editor shows (toolbar, menus,
    find bar, picture bar, link and image dialogs) comes from
    `PureEditorStrings`, English by default; Dutch, French, German, Spanish
    and Italian built in. Add
    `PureEditorStrings.delegate` to the app's `localizationsDelegates` to
    follow its locale, or put an `PureEditorStringsScope` with the app's own
    class above the editor: extend `PureEditorStringsEn` to change a few
    texts, or implement `PureEditorStrings` for a whole language (the compiler
    lists what's missing). The demo has a language menu.
26. ✅ Checklists and horizontal lines: a checklist item has a box that
    a click or tap ticks (not while read-only), or Cmd/Ctrl+Enter at the
    caret; ticked items are greyed and struck through
    (`PureEditorStyles.checkedItemStyle`). Toolbar buttons for both;
    typing `[] ` or `[x] ` (or `- [ ] `) starts a checklist, and `---`
    then Enter makes a line, as in Word. HTML writes TipTap-style
    `data-type="taskList"` lists with real checkboxes and reads TipTap,
    GitHub, Quill and plain `<input type="checkbox">` lists; Markdown
    reads and writes `- [ ]` / `- [x]` and `---`. Lines are `<hr>`, take
    the caret before or after them like pictures, and are styled with
    `dividerColor` and `dividerThickness`.
27. ✅ Custom toolbar: `PureEditorToolbar.items` picks which tools show
    and in what order (`PureEditorTool.bold`, `PureEditorTool.separator`,
    …; `PureEditorToolbar.defaultItems` is the full set), and takes the
    app's own `PureEditorToolbarButton`s (icon, tooltip, `onPressed`,
    `isActive`, `isEnabled`, `enabledWhenReadOnly`) and
    `PureEditorToolbarWidget`s (any widget, rebuilt as the document
    changes). `PureEditorToolbar.icons` takes a `PureEditorToolbarIcons`
    with only the icons to change; any widget works as an icon.

    ```dart
    PureEditorToolbar(
      controller: controller,
      items: [
        ...PureEditorToolbar.defaultItems,
        PureEditorTool.separator,
        PureEditorToolbarButton(
          icon: const Icon(Icons.save_outlined),
          tooltip: 'Save',
          onPressed: (controller) => save(controller.toHtml()),
          enabledWhenReadOnly: true,
        ),
      ],
      icons: const PureEditorToolbarIcons(bold: Icon(MyIcons.bold)),
    )
    ```
28. ✅ Screen readers (VoiceOver, TalkBack, Narrator, NVDA, browsers),
    with Flutter's own semantics, no packages: each paragraph is an
    editable text (plain text while read-only) with the caret and
    selection where it has them, and the actions screen readers use (move
    by character or word, select, copy, cut, paste); headings carry their
    level, list items their bullet or number, checklist boxes are
    checkboxes a screen reader can tick, pictures read their alt text and
    lines are announced. `PureEditor.semanticsLabel` names the editor.
    The toolbar's dropdowns read their value, swatches say which is
    chosen, and the table size grid can be grown and shrunk step by step.
29. ✅ Superscript and subscript (x², H₂O): toolbar buttons and
    Cmd/Ctrl+. and Cmd/Ctrl+, (as in Google Docs); each replaces the other.
    HTML `<sup>` and `<sub>`, and Google Docs' and Word's
    `vertical-align: super/sub` spans when pasted; Markdown keeps them as
    HTML with `keepHtml`. Drawn smaller and raised or lowered
    (`PureEditorStyles.scriptScale`, `superscriptRise`, `subscriptDrop`).
30. ✅ Slash menu: "/" at the start of a line or after a space opens a
    menu of blocks next to the caret (text, headings, lists, checklist,
    quote, code block, superscript and subscript for the text typed next,
    table, picture, line); typing filters it (also by
    keywords such as `h2`, `ul`, `todo`, `hr`), the arrows move, Enter or
    Tab picks, Escape closes; click or tap works too. `PureEditor`'s
    `slashMenu: false` turns it off and `slashCommands` adds the app's own
    `PureEditorSlashCommand`s.
31. ✅ Right-to-left text (Hebrew, Arabic): each paragraph runs its own
    way, decided by its first letter or set with the toolbar's direction
    button (or "/rtl"); empty lines follow the app's `Directionality`.
    Right-to-left lines start at the right, with list markers, checkboxes,
    nesting and quote bars mirrored, and the arrow keys move the way the
    text runs. HTML `dir` (also inherited from a `<div dir="rtl">`) and CSS
    `direction` are read; `dir="rtl"`/`"ltr"` is written, and `dir="auto"`
    for right-to-left text that sets nothing. The default alignment is now
    `BlockAlignment.start` (the side the text starts on); `left` and `right`
    are explicit.

## Known gaps

- Screen readers: checked with Flutter's semantics tests and in a
  browser's accessibility tree, not yet with VoiceOver, TalkBack or NVDA
  themselves. Formatting (bold, colours, links) and table structure
  aren't announced. In a browser, headings are headings while the caret
  is elsewhere and become text areas while edited. If any text field
  took the keyboard before the browser's screen reader layer was turned
  on, typing doesn't reach the editor on that page (a limit of
  Flutter's web engine, the same for every text field).

- Desktop-first: only tested in widget tests and on macOS so far.
- Linux has no native clipboard code yet: it copies and pastes plain
  text (rich paste still works between editors in the app).
- On the web, Cmd/Ctrl+C/X/V carry HTML through the browser's clipboard
  events; the menu's Copy and Paste ask the browser's clipboard API
  instead, which may ask for permission or fall back to plain text.
- In the iOS Simulator, text copied on the Mac arrives as plain text:
  the simulator's clipboard sync only passes plain text. Copies made
  inside iOS (or on a real device) keep their formatting.
- Pasted HTML that starts with a paragraph joins it to the one at the
  caret (as typed text would); a pasted heading's level is then lost.
- Word movement treats letters, digits and `_` as word characters; it does
  not use the platform's word-break rules (for example for Thai or
  Japanese). Line keys use the text layout.
- Indic conjuncts joined by a virama (rule GB9c of UAX #29) are still
  several characters to the caret and Backspace; the emoji list behind ZWJ
  sequences is approximate. Backspace removes a whole accented letter,
  not just its accent.
- Jumping far through a very long document (Ctrl+End, dragging the
  scrollbar) lays out every paragraph on the way, as Flutter's lists do:
  about 0.3 s for 1,000 paragraphs and 2.7 s for 10,000 in debug test
  runs (release builds are faster).
- Code blocks are always left-aligned. Colours are plain RGB: no
  transparency, and the default text colour follows the editor's style.
- Tables: one border width, colour and corner radius for the whole table
  (not per cell, side or corner; solid lines only); one padding for all
  of a table's cells and sides; no tables inside tables. Cells with no
  vertical alignment are drawn at the top, as in Word, while browsers
  centre them; the editor only writes `vertical-align` for middle and
  bottom. Column widths are
  pixels: percentage widths in loaded HTML only count when the table has
  a pixel width. Lists inside quotes are
  flattened. Images inside lists, quotes or text lines become their own
  block (no inline images). Text flows around a picture for at most 30
  text blocks after it, and only at the top level (a picture in a table
  cell that floats is shown at its side, without the flow); the text
  after those blocks starts below the picture, where a browser would
  keep it flowing.
- Drag and drop inside the editor works with a mouse; on touch screens
  a press on the selection selects instead. Dropping files from outside:
  on Windows the drop caret isn't shown while dragging (Windows only
  reports the drop), the Windows code is untested, and an app running as
  administrator gets no drops from Explorer. Linux, iOS and Android take
  no drops. In a browser, the drop position assumes the app fills the
  page.
- Markdown: reading follows CommonMark's rules for what people write,
  not every corner of the specification (link titles over several lines,
  tabs inside lines, list items that start with a blank line and then
  code). Code block languages and link titles are dropped (the editor
  has neither). Without `keepHtml`, a table always gets the first row as
  its header (Markdown tables need one), and a cell's lines and pictures
  join into one line.
- Translations: right-to-left languages (Arabic, Hebrew) are untested,
  and the keyboard shortcuts in tooltips are named as on an English
  keyboard (Shift, Tab, Enter, Esc).
- Embedded images are stored in the HTML as base64, so large pictures make
  large documents; apps can upload files and insert URLs instead.
- On the web, pictures from servers without CORS headers are shown with a
  browser `<img>` element.
- Links open with ⌘/Ctrl-click through `onLinkTap`.
- Find matches plain text within one paragraph: no regular expressions,
  no matches across a line break, and accents count (e ≠ é).
