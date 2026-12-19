# PureEditor core

The pure-Dart heart of PureEditor: the document model, editing commands
with undo, and HTML and Markdown reading and writing. It has no Flutter
imports, so it also runs on a server or in a command-line tool. The
Flutter editor (`editor_flutter`) builds on it.

Each example below shows one feature.

## Converting

### HTML to Markdown

```dart
String toMarkdown(String html) => serializeMarkdown(parseHtml(html));
```

### Markdown to HTML

```dart
String toHtml(String markdown) => serializeHtml(parseMarkdown(markdown));
```

### Keeping what Markdown can't say

Underline, colours, alignment and text direction stay as HTML tags.

```dart
String toRichMarkdown(String html) =>
    serializeMarkdown(parseHtml(html), keepHtml: true);
```

## Cleaning HTML

### Safe HTML from anywhere

`parseHtml` keeps only what the editor knows: text, formatting, links,
headings, lists, quotes, code, tables, pictures and lines. Scripts,
styles, event handlers and `javascript:` links are dropped, so writing it
back gives clean HTML.

```dart
String clean(String untrusted) => serializeHtml(parseHtml(untrusted));
```

### Checking a link or picture address

`null` means the address is not safe to use.

```dart
final String? href = sanitizeHref('javascript:alert(1)'); // null
final String? src = sanitizeImageSrc('https://example.com/cat.png');
```

## Building a document

### Paragraphs and headings

```dart
final document = Document([
  ParagraphBlock(
    id: 'title',
    text: 'Shopping',
    format: const BlockFormat(BlockType.heading1),
  ),
  ParagraphBlock(id: 'intro', text: 'For the weekend:'),
]);
```

### Formatted text

```dart
final paragraph = ParagraphBlock(
  id: 'p1',
  content: InlineText([
    TextRun('Read the '),
    TextRun('manual', {const Mark.link('https://dart.dev'), Mark.bold}),
    TextRun(' first.'),
  ]),
);
```

### Lists and checklists

```dart
final items = [
  ParagraphBlock(
    id: 'milk',
    text: 'Milk',
    format: const BlockFormat(BlockType.checkList, 0, BlockAlignment.start, true),
  ),
  ParagraphBlock(
    id: 'bread',
    text: 'Bread',
    format: const BlockFormat(BlockType.bulletList),
  ),
];
```

### Pictures and lines

```dart
final blocks = [
  const ImageBlock(id: 'cat', src: 'https://example.com/cat.png', alt: 'A cat'),
  const DividerBlock(id: 'line'),
];
```

### Tables

```dart
var next = 0;
final table = TableBlock.empty(3, 2, headerRow: true, newId: () => 't${next++}');
```

## Editing

### Commands with undo

`Editor` is what the Flutter editor uses underneath; it works on its own.

```dart
String editAndUndo() {
  final editor = Editor(document: parseHtml('<p>Hello</p>'));
  editor.selectAll();
  editor.toggleMark(Mark.bold);
  editor.undo();
  return serializeHtml(editor.document); // <p>Hello</p>
}
```
