// Renders the screenshot for pub.dev and the README: the toolbar above a
// document with every kind of text, drawn with real fonts.
//
//   cd example && flutter test tool/screenshot_test.dart
//
// It writes packages/pure_editor/screenshots/editor.png; with
// --dart-define=DARK=true, editor_dark.png in a dark theme.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pure_editor/pure_editor.dart';

import 'package:example/sample_image.dart';

const _html = '''
<h1>PureEditor</h1>
<p>A rich-text editor for Flutter in pure Dart. Text can be <b>bold</b>,
<i>italic</i>, <u>underlined</u>, <s>struck through</s>, <code>code</code>,
a <a href="https://pub.dev">link</a>, <span style="color: #d93025">coloured</span>,
<span style="background-color: #fff59d">highlighted</span>,
<span style="font-family: Merriweather">in another font</span>,
<span style="font-size: 20px">larger</span>, or raised and lowered:
E = mc<sup>2</sup>, H<sub>2</sub>O.</p>
<h2>Lists and checklists</h2>
<ul><li>Bulleted lists<ul><li>nest as deep as you like</li></ul></li></ul>
<ol><li>Numbered lists</li><li>count by themselves</li></ol>
<ul data-type="taskList"><li data-type="taskItem" data-checked="true">Checklists</li>
<li data-type="taskItem" data-checked="false">with boxes to tick</li></ul>
<h3>Quotes, code, tables and pictures</h3>
<blockquote><p>A quote stands out from the text around it.</p></blockquote>
<pre><code>final html = controller.toHtml();</code></pre>
<table><tr><th>Format</th><th>Read</th><th>Write</th></tr>
<tr><td>HTML</td><td>Yes</td><td>Yes</td></tr>
<tr><td>Markdown</td><td>Yes</td><td>Yes</td></tr></table>
<p>שלום עולם! שורות בעברית ובערבית נכתבות מימין לשמאל.</p>
<hr>
''';

/// `--dart-define=DARK=true` draws it in dark mode, as editor_dark.png.
const _dark = bool.fromEnvironment('DARK');

/// On macOS: a font with the nested bullet (◦) and Hebrew, which Roboto
/// lacks. Real apps find them in the system's fonts.
const _fallback = '/System/Library/Fonts/Supplemental/Arial Unicode.ttf';

Future<void> _font(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final path in paths) {
    loader.addFont(
      File(path).readAsBytes().then((b) => ByteData.view(b.buffer)),
    );
  }
  await loader.load();
}

void main() {
  setUpAll(() async {
    final sdk = Platform.environment['FLUTTER_ROOT']!;
    final material = '$sdk/bin/cache/artifacts/material_fonts';
    await _font('Roboto', [
      for (final style in ['Regular', 'Bold', 'Italic', 'BoldItalic', 'Medium'])
        '$material/Roboto-$style.ttf',
    ]);
    await _font('MaterialIcons', ['$material/MaterialIcons-Regular.otf']);
    await _font('Roboto Mono', [
      'assets/fonts/robotomono/RobotoMono-Regular.ttf',
    ]);
    await _font('Merriweather', [
      'assets/fonts/merriweather/Merriweather-Regular.ttf',
    ]);
    if (File(_fallback).existsSync()) await _font('Fallback', [_fallback]);
  });

  testWidgets('screenshot', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    tester.view
      ..physicalSize = const Size(1700, 1720)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final document = Document([
      ...parseHtml(_html).blocks,
      const ImageBlock(
        id: 'picture',
        src: sampleImageSrc,
        alt: 'A landscape',
        width: 240,
      ),
      ParagraphBlock(
        id: 'caption',
        text: 'Pictures with captions',
        format: const BlockFormat(BlockType.caption, 0, BlockAlignment.center),
      ),
    ]);
    final controller = PureEditorController(document: document);
    addTearDown(controller.dispose);
    final boundary = GlobalKey();

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorSchemeSeed: Colors.indigo,
          brightness: _dark ? Brightness.dark : Brightness.light,
          fontFamily: 'Roboto',
          fontFamilyFallback: const ['Fallback'],
        ),
        home: RepaintBoundary(
          key: boundary,
          child: Scaffold(
            body: Column(
              children: [
                PureEditorToolbar(
                  controller: controller,
                  collapsible: false,
                  fontFamilies: const ['Merriweather', 'Roboto'],
                ),
                const Divider(height: 1),
                Expanded(
                  child: PureEditor(
                    controller: controller,
                    autofocus: true,
                    padding: const EdgeInsets.fromLTRB(32, 20, 32, 20),
                    styles: const PureEditorStyles(
                      codeFontFamily: 'Roboto Mono',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // The picture decodes outside the fake clock.
    await tester.runAsync(() async {
      await precacheImage(
        defaultPureEditorImageProvider(sampleImageSrc)!,
        tester.element(find.byType(PureEditor)),
      );
    });
    // "bold" selected: the Bold button shows as pressed.
    final paragraph = document.blocks[1] as ParagraphBlock;
    final at = paragraph.text.indexOf('bold');
    controller.editor.setSelection(
      DocSelection(
        base: DocPosition(paragraph.id, at),
        extent: DocPosition(paragraph.id, at + 4),
      ),
    );
    await tester.pumpAndSettle();

    final file = File(
      '../packages/pure_editor/screenshots/editor${_dark ? '_dark' : ''}.png',
    );
    await tester.runAsync(() async {
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await render.toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync(png!.buffer.asUint8List());
    });
    debugDefaultTargetPlatformOverride = null;
  });
}
