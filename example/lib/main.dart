import 'dart:convert';

import 'package:editor_flutter/editor_flutter.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'sample_image.dart';

void main() => runApp(const ExampleApp());

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Editor demo',
    theme: ThemeData(colorSchemeSeed: Colors.indigo),
    home: const EditorPage(),
  );
}

const _sampleHtml =
    '''
<h1>Editor demo</h1>
<p>Select text and use the toolbar or <em>keyboard shortcuts</em>:
<code>Cmd/Ctrl+B</code>, <code>I</code>, <code>U</code>, <code>Shift+X</code>,
<code>E</code>, <code>K</code>. Links work too:
<a href="https://flutter.dev">flutter.dev</a>.</p>
<h2>Blocks</h2>
<p>Type <code># </code>, <code>- </code>, <code>1. </code> or <code>&gt; </code>
at the start of a line, or use the toolbar:</p>
<ul>
  <li>Bullet lists, <strong>Tab</strong> to nest
    <ul><li>nested item<ol><li>numbered inside</li><li>second</li></ol></li></ul>
  </li>
  <li>Enter on an empty item leaves the list</li>
</ul>
<ol><li>Numbered</li><li>lists</li></ol>
<blockquote><p>A quote can span several lines.</p><p>Like this.</p></blockquote>
<pre><code>// code blocks keep spacing
if (ready) {
  ship();
}</code></pre>
<p>Emoji and flags such as 👩‍💻 🇳🇱 👍🏽 and accented letters count as one character for the arrow keys and Backspace.</p>
<h2>Colours and alignment</h2>
<p>Text can be <span style="color: #c62828">red</span>, <span style="color: #1565c0">blue</span> or <span style="background-color: #fff59d">highlighted</span>, with the two buttons after inline code.</p>
<p style="text-align: center">This line is centered (Cmd/Ctrl+Shift+E).</p>
<p style="text-align: right">This one is right-aligned (Cmd/Ctrl+Shift+R).</p>
<p style="text-align: justify">Justified text spreads each full line across the width of the editor, so both edges line up neatly, like the columns in a newspaper or a printed book.</p>
<h2>Images</h2>
<p>Click a picture to select it: drag its corner to resize it, and use the bar
above it to align, edit or delete it. Insert one with the image button.</p>
<img src="$sampleImageSrc" alt="Green hills under a sunny sky" width="360"
  style="display: block; margin-left: auto; margin-right: auto">
<h2>Tables</h2>
<p>Click a cell to type in it; <strong>Tab</strong> goes to the next cell
(in the last one it adds a row). Use the table button for rows, columns
and borders.</p>
<table border="1" bordercolor="#bfbfbf">
  <thead><tr><th>Feature</th><th>Shortcut</th><th>Notes</th></tr></thead>
  <tbody>
    <tr><td><strong>Bold</strong></td><td><code>Cmd/Ctrl+B</code></td><td>Works in cells too</td></tr>
    <tr><td>Link</td><td><code>Cmd/Ctrl+K</code></td><td><a href="https://flutter.dev">flutter.dev</a></td></tr>
    <tr><td>New paragraph</td><td>Enter</td><td>Stays inside the cell<br>like this</td></tr>
    <tr><td>Picture</td><td>Image button</td><td><p>Pictures fit in cells:</p><img src="$sampleImageSrc" alt="Hills" width="160"></td></tr>
    <tr><td rowspan="2">Merged cells</td><td colspan="2">Select cells, then choose Merge cells in the table menu</td></tr>
    <tr><td>Split cell</td><td>Gives the cells back</td></tr>
    <tr><td>Cell colour</td><td style="background-color: #fff9c4">Table menu</td><td style="background-color: #c8e6c9">Any light colour</td></tr>
  </tbody>
</table>
<h3>Safety</h3>
<p>Unsafe HTML is dropped on load: <script>alert(1)</script>
<a href="javascript:alert(1)">this link</a> lost its href.</p>
''';

class EditorPage extends StatefulWidget {
  const EditorPage({super.key});

  @override
  State<EditorPage> createState() => _EditorPageState();
}

/// Fonts bundled with the app (see pubspec.yaml), which work everywhere,
/// plus the computer's own fonts where Flutter can use them (not the web).
const _bundledFonts = [
  'Abril Fatface',
  'Libre Franklin',
  'Merriweather',
  'Montserrat',
  'Raleway',
  'Roboto Mono',
  'Rubik',
];
final _fontFamilies = [
  ..._bundledFonts,
  if (!kIsWeb) ...EditorToolbar.systemFontFamilies,
]..sort();

class _EditorPageState extends State<EditorPage> {
  final _controller = EditorController.fromHtml(_sampleHtml);
  final _focusNode = FocusNode();

  /// Null until toggled: shown on wide screens only.
  bool? _showHtmlChoice;
  bool get _showHtml =>
      _showHtmlChoice ?? MediaQuery.sizeOf(context).width >= _wideLayout;

  /// Narrower screens (phones) put the HTML panel under the editor.
  static const double _wideLayout = 800;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadHtml() async {
    final text = TextEditingController(text: _controller.toHtml());
    final html = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Load HTML'),
        content: SizedBox(
          width: 600,
          child: TextField(
            controller: text,
            maxLines: 14,
            style: const TextStyle(fontFamily: 'Menlo', fontSize: 12),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, text.text),
            child: const Text('Load'),
          ),
        ],
      ),
    );
    text.dispose();
    if (html == null) return;
    // Replace everything, as one undoable step.
    final editor = _controller.editor;
    editor.selectAll();
    editor.insertContent(parseHtml(html).blocks);
    _focusNode.requestFocus();
  }

  /// For the HTML panel only: embedded pictures are kilobytes of base64,
  /// so show just their start.
  static String _shortenEmbedded(String html) => html.replaceAllMapped(
    RegExp(r'(data:image/[a-z]+;base64,[A-Za-z0-9+/]{24})[A-Za-z0-9+/=]+'),
    (m) => '${m[1]}…',
  );

  /// Insert an image, or edit the selected one, from an address or a file.
  Future<void> _editImage() => showImageDialog(
    context,
    _controller,
    refocus: _focusNode,
    pickImage: _pickImage,
  );

  static const _maxImageBytes = 10 * 1024 * 1024;

  /// Picks a picture file and embeds it in the document as a data URI.
  Future<PickedImage?> _pickImage() async {
    const images = XTypeGroup(
      label: 'Images',
      extensions: ['png', 'jpg', 'jpeg', 'gif', 'webp'],
      mimeTypes: ['image/png', 'image/jpeg', 'image/gif', 'image/webp'],
      uniformTypeIdentifiers: [
        'public.png',
        'public.jpeg',
        'com.compuserve.gif',
        'org.webmproject.webp',
      ],
    );
    final file = await openFile(acceptedTypeGroups: [images]);
    if (file == null) return null;
    final size = await file.length();
    final type = switch (file.name.split('.').last.toLowerCase()) {
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      'gif' => 'image/gif',
      'webp' => 'image/webp',
      _ => file.mimeType,
    };
    if (size > _maxImageBytes || type == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              type == null
                  ? '${file.name} is not a PNG, JPEG, GIF or WebP picture'
                  : '${file.name} is larger than 10 MB',
            ),
          ),
        );
      }
      return null;
    }
    final bytes = await file.readAsBytes();
    return (src: 'data:$type;base64,${base64Encode(bytes)}', name: file.name);
  }

  /// Opens a ⌘/Ctrl-clicked link in the browser (or mail app for mailto:).
  Future<void> _openLink(BuildContext context, String href) async {
    final uri = _linkUri(href);
    final opened =
        uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Can't open link: $href")));
    }
  }

  /// Links are sanitized when made, but check again before opening, and
  /// give scheme-less links like `flutter.dev` an https:// scheme. Relative
  /// links (`/docs`, `#top`) have no page to be relative to here.
  static Uri? _linkUri(String href) {
    final safe = sanitizeHref(href);
    if (safe == null || safe.startsWith('/') || safe.startsWith('#')) {
      return null;
    }
    final uri = Uri.tryParse(safe);
    if (uri == null) return null;
    return uri.hasScheme ? uri : Uri.tryParse('https://$safe');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Editor demo'),
      actions: [
        TextButton.icon(
          onPressed: _loadHtml,
          icon: const Icon(Icons.upload),
          label: const Text('Load HTML'),
        ),
        IconButton(
          key: const ValueKey('read-only-toggle'),
          tooltip: _controller.readOnly
              ? 'Read-only: tap to edit'
              : 'Editable: tap for read-only',
          icon: Icon(_controller.readOnly ? Icons.lock : Icons.lock_open),
          isSelected: _controller.readOnly,
          onPressed: () =>
              setState(() => _controller.readOnly = !_controller.readOnly),
        ),
        IconButton(
          tooltip: _showHtml ? 'Hide HTML' : 'Show HTML',
          icon: Icon(_showHtml ? Icons.code_off : Icons.html),
          onPressed: () => setState(() => _showHtmlChoice = !_showHtml),
        ),
      ],
    ),
    body: Column(
      children: [
        EditorToolbar(
          controller: _controller,
          editorFocusNode: _focusNode,
          fontFamilies: _fontFamilies,
          onImageRequested: _editImage,
          backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        ),
        const Divider(height: 1),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= _wideLayout;
              final editor = EditorView(
                controller: _controller,
                focusNode: _focusNode,
                autofocus: true,
                style: const TextStyle(fontSize: 18, height: 1.4),
                onLinkRequested: () =>
                    showLinkDialog(context, _controller, refocus: _focusNode),
                onLinkTap: (href) => _openLink(context, href),
                onImageRequested: _editImage,
                placeholder: 'Start writing…',
                backgroundColor: Theme.of(
                  context,
                ).colorScheme.surfaceContainerLowest,
              );
              if (!_showHtml) return editor;
              final html = ListenableBuilder(
                listenable: _controller,
                builder: (context, _) => ColoredBox(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(12),
                    child: SelectableText(
                      _shortenEmbedded(_controller.toHtml()),
                      style: const TextStyle(fontFamily: 'Menlo', fontSize: 12),
                    ),
                  ),
                ),
              );
              return wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: editor),
                        const VerticalDivider(width: 1),
                        SizedBox(width: 380, child: html),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 3, child: editor),
                        const Divider(height: 1),
                        Expanded(flex: 2, child: html),
                      ],
                    );
            },
          ),
        ),
      ],
    ),
  );
}
