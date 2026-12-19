import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A 1×1 PNG.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

void main() {
  late PureEditorController controller;

  Future<void> pumpEditor(
    WidgetTester tester, {
    bool readOnly = false,
    FutureOr<String?> Function(DroppedFile)? onImageDropped,
    int maxBytes = 10 * 1024 * 1024,
  }) async {
    controller = PureEditorController(
      document: Document([
        ParagraphBlock(id: 'a', text: 'Hello world'),
        ParagraphBlock(id: 'b', text: 'Second line'),
      ]),
      readOnly: readOnly,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              const SizedBox(height: 100, child: Text('Above')),
              Expanded(
                child: PureEditor(
                  controller: controller,
                  imageProvider: (_) => null,
                  onImageDropped: onImageDropped,
                  maxDroppedImageBytes: maxBytes,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Finder paragraph(String id) => find.byWidgetPredicate(
    (w) => w is ParagraphBlockView && w.key.toString().endsWith(' $id]'),
  );

  Offset caretAt(WidgetTester tester, String id, int offset) {
    final box = tester.renderObject<RenderParagraphBlock>(paragraph(id));
    return box.localToGlobal(box.caretRect(offset).center);
  }

  List<String> texts() => [
    for (final b in controller.document.blocks)
      switch (b) {
        ParagraphBlock() => b.text,
        ImageBlock() => '[${b.src.split(',').first}]',
        _ => '?',
      },
  ];

  DroppedFile file(String name, [Uint8List? bytes]) =>
      DroppedFile(name: name, bytes: bytes ?? _png);

  test('recognises pictures by their bytes', () {
    expect(imageTypeOf(_png), 'image/png');
    expect(
      imageTypeOf(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0])),
      'image/jpeg',
    );
    expect(
      imageTypeOf(Uint8List.fromList(utf8.encode('GIF89a...'))),
      'image/gif',
    );
    expect(
      imageTypeOf(
        Uint8List.fromList(utf8.encode('RIFF\x00\x00\x00\x00WEBPVP8 ')),
      ),
      'image/webp',
    );
    expect(imageTypeOf(Uint8List.fromList(utf8.encode('hello'))), isNull);
    // The name doesn't count.
    expect(file('notes.png', Uint8List.fromList([1, 2, 3])).imageType, isNull);
  });

  testWidgets('a file dragged over shows where it will go; leaving hides it', (
    tester,
  ) async {
    await pumpEditor(tester);
    debugSimulateFileDrop(position: caretAt(tester, 'b', 6));
    await tester.pump();
    final view = tester.widget<ParagraphBlockView>(paragraph('b'));
    expect(view.caretOffset, 6);
    expect(view.showCaret, isTrue);
    debugSimulateFileDrop();
    await tester.pump();
    expect(
      tester.widget<ParagraphBlockView>(paragraph('b')).showCaret,
      isFalse,
    );
  });

  testWidgets('dropped pictures go in where dropped, selected', (tester) async {
    await pumpEditor(tester);
    final at = caretAt(tester, 'a', 5);
    debugSimulateFileDrop(position: at);
    await tester.pump();
    debugSimulateFileDrop(
      position: at,
      files: [
        file('one.png'),
        file('notes.txt', utf8.encode('hi')),
        file('two.png'),
      ],
    );
    await tester.pump();
    expect(texts(), [
      'Hello',
      '[data:image/png;base64]',
      '[data:image/png;base64]',
      ' world',
      'Second line',
    ]);
    final image = controller.document.blocks[1] as ImageBlock;
    expect(image.src, 'data:image/png;base64,${base64Encode(_png)}');
    expect(controller.editor.selection.base, DocPosition(image.id, 0));
    // No drop caret is left behind.
    expect(
      tester.widget<ParagraphBlockView>(paragraph('a')).showCaret,
      isFalse,
    );
    controller.editor.undo();
    expect(texts(), ['Hello world', 'Second line']);
  });

  testWidgets('the app can give the picture its address', (tester) async {
    final names = <String>[];
    await pumpEditor(
      tester,
      onImageDropped: (file) async {
        names.add(file.name);
        return file.name == 'skip.png' ? null : 'https://cdn.test/${file.name}';
      },
    );
    debugSimulateFileDrop(
      position: caretAt(tester, 'b', 11),
      files: [file('cat.png'), file('skip.png')],
    );
    await tester.pumpAndSettle();
    expect(names, ['cat.png', 'skip.png']);
    expect(texts(), [
      'Hello world',
      'Second line',
      '[https://cdn.test/cat.png]',
      '',
    ]);
  });

  testWidgets('leaves out large files, other files, drops elsewhere', (
    tester,
  ) async {
    await pumpEditor(tester, maxBytes: 20);
    final before = texts();
    // Too large.
    debugSimulateFileDrop(
      position: caretAt(tester, 'a', 5),
      files: [file('a.png')],
    );
    // Not a picture.
    debugSimulateFileDrop(
      position: caretAt(tester, 'a', 5),
      files: [file('a.txt', utf8.encode('hello'))],
    );
    // Not on the editor.
    debugSimulateFileDrop(
      position: tester.getCenter(find.text('Above')),
      files: [file('a.gif', utf8.encode('GIF89a'))],
    );
    await tester.pump();
    expect(texts(), before);
  });

  testWidgets('read-only takes no drops', (tester) async {
    await pumpEditor(tester, readOnly: true);
    final at = caretAt(tester, 'a', 5);
    debugSimulateFileDrop(position: at);
    await tester.pump();
    expect(
      tester.widget<ParagraphBlockView>(paragraph('a')).showCaret,
      isFalse,
    );
    debugSimulateFileDrop(position: at, files: [file('a.png')]);
    await tester.pump();
    expect(texts(), ['Hello world', 'Second line']);
  });
}
