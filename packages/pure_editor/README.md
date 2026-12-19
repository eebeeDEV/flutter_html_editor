# PureEditor for Flutter

A rich-text editor for Flutter that reads and writes HTML and Markdown,
written in pure Dart: no web view, no other editor package. It runs on
Android, iOS, the web, macOS, Windows and Linux.

![The toolbar above a document with headings, formatting, lists, checklists, a quote, code, a table, right-to-left text and a picture](https://raw.githubusercontent.com/eebeeDEV/flutter_html_editor/main/packages/pure_editor/screenshots/editor.png)

The same document in a dark theme:

![The same document in a dark theme](https://raw.githubusercontent.com/eebeeDEV/flutter_html_editor/main/packages/pure_editor/screenshots/editor_dark.png)

Each example below shows one feature. In them, `controller` is your
`PureEditorController` and `context` is a `BuildContext`.

## Getting started

```dart
class NoteEditor extends StatefulWidget {
  const NoteEditor({super.key});

  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> {
  final controller = PureEditorController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        PureEditorToolbar(
          controller: controller,
          // The fonts in the font picker: declared in pubspec.yaml (below).
          fontFamilies: const ['Merriweather', 'Roboto Mono'],
        ),
        Expanded(child: PureEditor(controller: controller)),
      ],
    );
  }
}
```

### Fonts

Every name in `fontFamilies` must be a font the app ships: declared under
`fonts:` in the app's `pubspec.yaml`, with exactly the same `family` name,
and its files in the app's folder. Flutter can't use the fonts installed
on the computer on the web, and a name it can't find is drawn in the
default font, so the picker would show a font that doesn't look any
different.

```yaml
flutter:
  fonts:
    - family: Merriweather
      fonts:
        - asset: assets/fonts/Merriweather-Regular.ttf
        - asset: assets/fonts/Merriweather-Bold.ttf
          weight: 700
    - family: Roboto Mono
      fonts:
        - asset: assets/fonts/RobotoMono-Regular.ttf
```

Without `fontFamilies`, the picker offers common computer fonts (Arial,
Georgia, Verdana…) on desktops, where they are usually installed, and is
hidden on the web. An empty list hides it everywhere.

## Loading and saving

### Load HTML

```dart
final controller = PureEditorController.fromHtml(
  '<h1>Title</h1><p>Some <b>bold</b> text.</p>',
);
```

### Load Markdown or plain text

```dart
final fromMarkdown = PureEditorController.fromMarkdown('# Title\n\n**Bold**');
final fromText = PureEditorController.fromPlainText('First line\nSecond');
```

### Save as HTML

```dart
final String html = controller.toHtml();
```

### Save as Markdown

`keepHtml: true` keeps what Markdown can't say (underline, colours,
alignment) as HTML tags.

```dart
final String markdown = controller.toMarkdown(keepHtml: true);
```

### Save while typing

The controller tells its listeners about every change.

```dart
void autosave(PureEditorController controller) {
  controller.addListener(() => saveDraft(controller.toHtml()));
}
```

## Showing a document

### Read-only

Text can still be selected, copied and searched, and a click opens a link.

```dart
final viewer = PureEditor(
  controller: PureEditorController.fromHtml(storedHtml, readOnly: true),
);
```

### Switch between viewing and editing

```dart
void startEditing() => controller.readOnly = false;
```

### Placeholder

Shown while the document is empty.

```dart
final editor = PureEditor(
  controller: controller,
  placeholder: 'Write your message…',
);
```

## Changing the document from code

### Formatting

Works on the selection, or on what is typed next.

```dart
void makeBold() => controller.editor.toggleMark(Mark.bold);
```

### Colours

Colours are `0xRRGGBB`.

```dart
void markRed() {
  controller.editor.applyMark(const Mark.textColor(0xD93025));
  controller.editor.applyMark(const Mark.highlight(0xFFF59D));
}
```

### Headings, lists and quotes

```dart
void makeHeading() => controller.editor.setBlockType(BlockType.heading1);
```

### Typing text

```dart
void sign() => controller.editor.insertText('Kind regards,\nAnna');
```

### Links

`null` removes the link.

```dart
void link() => controller.editor.setLink('https://flutter.dev');
```

### Tables, pictures and lines

```dart
void insertThings() {
  controller.editor.insertTable(3, 4, headerRow: true);
  controller.editor.insertImage('https://example.com/cat.png', alt: 'A cat');
  controller.editor.insertDivider();
}
```

### Undo and redo

```dart
void undo() => controller.editor.undo();
```

### What is selected

```dart
bool get boldSelected => controller.editor.isMarkActive(MarkType.bold);
```

## Pictures

### Where pictures come from

The editor loads web addresses and `data:` URIs. Give your own
`imageProvider` for anything else, such as app assets or a login header.

```dart
final editor = PureEditor(
  controller: controller,
  imageProvider: (src) => src.startsWith('assets/')
      ? AssetImage(src)
      : NetworkImage(src, headers: {'Authorization': 'Bearer $token'}),
);
```

### Adding pictures from files

The toolbar's picture button opens a dialog for a web address. Give it
`pickImage` to offer files too; return the picture's `src`, for instance
after uploading it.

```dart
final toolbar = PureEditorToolbar(
  controller: controller,
  onImageRequested: () => showImageDialog(
    context,
    controller,
    pickImage: () async {
      final file = await pickImageFile();
      if (file == null) return null;
      return (src: await uploadImage(file.bytes), name: file.name);
    },
  ),
);
```

### Editing a picture

Double-clicking a picture (or its Edit button) calls `onImageRequested`.

```dart
final editor = PureEditor(
  controller: controller,
  onImageRequested: () => showImageDialog(context, controller),
);
```

### Pictures dropped on the editor

Dropped pictures are stored in the document as `data:` URIs. Upload them
instead and return the address; `null` leaves the picture out.

```dart
final editor = PureEditor(
  controller: controller,
  maxDroppedImageBytes: 5 * 1024 * 1024,
  onImageDropped: (file) => uploadImage(file.bytes),
);
```

### Not taking dropped pictures

```dart
final editor = PureEditor(controller: controller, dropImages: false);
```

## Links

### Opening links

Cmd-click (macOS, iOS) or Ctrl-click opens a link; read-only, a plain
click. The editor doesn't open it itself.

```dart
final editor = PureEditor(
  controller: controller,
  onLinkTap: (href) => openUrl(href),
);
```

### Your own link dialog

Called on Cmd/Ctrl+K.

```dart
final editor = PureEditor(
  controller: controller,
  onLinkRequested: () async {
    final href = await askForLink(context);
    if (href != null) controller.editor.setLink(href);
  },
);
```

## The toolbar

### Choosing the tools

Leave a tool out to hide it; `separator` draws a line between groups.

```dart
final toolbar = PureEditorToolbar(
  controller: controller,
  items: const [
    PureEditorTool.undo,
    PureEditorTool.redo,
    PureEditorTool.separator,
    PureEditorTool.bold,
    PureEditorTool.italic,
    PureEditorTool.link,
  ],
);
```

### Adding your own button

```dart
final toolbar = PureEditorToolbar(
  controller: controller,
  items: [
    ...PureEditorToolbar.defaultItems,
    PureEditorToolbarButton(
      icon: const Icon(Icons.save),
      tooltip: 'Save',
      onPressed: (controller) => saveDraft(controller.toHtml()),
    ),
  ],
);
```

### Adding your own widget

```dart
final toolbar = PureEditorToolbar(
  controller: controller,
  items: [
    ...PureEditorToolbar.defaultItems,
    PureEditorToolbarWidget(
      (context, controller) => Text('${controller.toHtml().length} chars'),
    ),
  ],
);
```

### Other icons

```dart
final toolbar = PureEditorToolbar(
  controller: controller,
  icons: const PureEditorToolbarIcons(
    bold: Icon(Icons.format_bold_outlined),
    italic: Icon(Icons.format_italic_outlined),
  ),
);
```

### Colours and font sizes on offer

```dart
final toolbar = PureEditorToolbar(
  controller: controller,
  fontSizes: const [12, 16, 24],
  textColors: const [Colors.black, Colors.red, Colors.blue],
  highlightColors: const [Colors.yellow, Colors.lightGreen],
);
```

### One row that folds out

On phones the toolbar shows one row with a button for the rest.

```dart
final toolbar = PureEditorToolbar(
  controller: controller,
  collapsible: true,
  initiallyCollapsed: true,
);
```

### Toolbar below the editor

Share a focus node, so the editor gets the keyboard back after a dialog.

```dart
final focusNode = FocusNode();

Widget editorWithToolbarBelow() => Column(
  children: [
    Expanded(child: PureEditor(controller: controller, focusNode: focusNode)),
    PureEditorToolbar(controller: controller, editorFocusNode: focusNode),
  ],
);
```

## Look

### Light and dark themes

The editor follows the app's theme: the text, caret and selection take
its colours, and so do the toolbar, menus, find bar and dialogs. Links,
quotes, captions and checkboxes follow the text colour, and highlighted
text stays readable, so dark mode needs nothing extra.

```dart
final app = MaterialApp(
  theme: ThemeData(colorSchemeSeed: Colors.indigo),
  darkTheme: ThemeData(
    colorSchemeSeed: Colors.indigo,
    brightness: Brightness.dark,
  ),
  home: const NoteEditor(),
);
```

### Your brand's colours

Take them from the theme, so they change with it.

```dart
Widget brandedEditor(BuildContext context) {
  final colors = Theme.of(context).colorScheme;
  return PureEditor(
    controller: controller,
    styles: PureEditorStyles(
      linkColor: colors.primary,
      checkedColor: colors.primary,
      quoteBorderColor: colors.primary,
    ),
  );
}
```

### Text, spacing and colours

```dart
final editor = PureEditor(
  controller: controller,
  style: const TextStyle(fontSize: 16, height: 1.5),
  padding: const EdgeInsets.all(24),
  paragraphSpacing: 12,
  backgroundColor: Colors.white,
  caretColor: Colors.teal,
  selectionColor: Colors.teal.withValues(alpha: 0.3),
);
```

### Headings, links, quotes, code and checklists

```dart
final editor = PureEditor(
  controller: controller,
  styles: const PureEditorStyles(
    headingScales: [1.8, 1.4, 1.2],
    linkColor: Colors.teal,
    quoteBorderColor: Colors.teal,
    codeFontFamily: 'Courier',
    checkedColor: Colors.teal,
  ),
);
```

## Languages

### The built-in translations

English, Dutch, French, German, Spanish and Italian, picked by the app's
locale.

```dart
final app = MaterialApp(
  localizationsDelegates: const [
    PureEditorStrings.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ],
  supportedLocales: const [Locale('en'), Locale('nl'), Locale('fr')],
  home: const NoteEditor(),
);
```

### Changing a few texts

For a whole new language, implement `PureEditorStrings`: the compiler
lists every text still missing.

```dart
class MyStrings extends PureEditorStringsEn {
  const MyStrings();

  @override
  String get bold => 'Strong';
}

final scoped = PureEditorStringsScope(
  strings: const MyStrings(),
  child: const NoteEditor(),
);
```

### Right-to-left apps

Hebrew and Arabic lines run right to left by themselves; in a
right-to-left app, empty lines do too.

```dart
final rtlEditor = Directionality(
  textDirection: TextDirection.rtl,
  child: PureEditor(controller: controller),
);
```

### Setting a line's direction

```dart
void rightToLeft() => controller.editor.setDirection(BlockDirection.rtl);
```

### Screen readers

```dart
final editor = PureEditor(controller: controller, semanticsLabel: 'Message');
```

## Slash menu

### Your own commands

Typing "/" opens a menu of blocks; add your own after them.

```dart
final editor = PureEditor(
  controller: controller,
  slashCommands: [
    PureEditorSlashCommand(
      label: 'Date',
      icon: const Icon(Icons.today),
      keywords: const ['today'],
      onSelected: (controller) =>
          controller.editor.insertText(DateTime.now().toString()),
    ),
  ],
);
```

### Turning it off

```dart
final editor = PureEditor(controller: controller, slashMenu: false);
```

## Find and replace

### From code

```dart
void replaceColour() {
  controller.find
    ..open(replace: true)
    ..query = 'color';
  controller.find.replaceAll('colour');
}
```

### Your own find bar

The shortcuts and the highlighted matches stay; draw your own bar from
`controller.find`.

```dart
final editor = PureEditor(controller: controller, showFindBar: false);
```

## Working without Flutter

The document model, HTML and Markdown live in `pure_editor_core`, which is
pure Dart: see its README to convert or clean HTML on a server.
