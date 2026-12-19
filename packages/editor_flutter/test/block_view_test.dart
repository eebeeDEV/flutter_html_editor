import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget host(PureEditorController controller) => MaterialApp(
  home: Scaffold(
    body: Column(
      children: [
        PureEditorToolbar(controller: controller),
        Expanded(child: PureEditor(controller: controller, autofocus: true)),
      ],
    ),
  ),
);

List<BlockFormat> formats(PureEditorController c) => [
  for (final b in c.document.blocks) (b as ParagraphBlock).format,
];

Future<void> withPrimary(
  WidgetTester tester,
  Future<void> Function() action, {
  bool shift = false,
  bool alt = false,
}) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  if (alt) await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
  await action();
  if (alt) await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
}

void main() {
  testWidgets('renders list markers with numbering and nesting', (
    tester,
  ) async {
    final controller = PureEditorController.fromHtml(
      '<ol><li>a</li><li>b<ol><li>x</li></ol></li></ol><ul><li>c</li></ul>',
    );
    await tester.pumpWidget(host(controller));
    expect(find.text('1.'), findsOneWidget);
    expect(find.text('2.'), findsOneWidget);
    expect(find.text('a.'), findsOneWidget); // nested numbered: letters
    expect(find.text('•'), findsOneWidget);
  });

  testWidgets('headings render larger than paragraphs', (tester) async {
    final controller = PureEditorController.fromHtml(
      '<h1>Big</h1><p>small</p>',
    );
    await tester.pumpWidget(host(controller));
    final heading = tester.renderObject<RenderParagraphBlock>(
      find.byType(ParagraphBlockView).first,
    );
    final paragraph = tester.renderObject<RenderParagraphBlock>(
      find.byType(ParagraphBlockView).last,
    );
    expect(heading.size.height, greaterThan(paragraph.size.height));
  });

  testWidgets('Tab / Shift+Tab nest list items; Tab elsewhere is ignored', (
    tester,
  ) async {
    final controller = PureEditorController.fromHtml(
      '<ul><li>a</li></ul><p>p</p>',
    );
    await tester.pumpWidget(host(controller));
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(
      formats(controller).first,
      const BlockFormat(BlockType.bulletList, 1),
    );

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(formats(controller).first, const BlockFormat(BlockType.bulletList));

    controller.editor.setSelection(
      DocSelection.collapsed(controller.document.end),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    expect(formats(controller).last, BlockFormat.paragraph);
  });

  testWidgets('block shortcuts', (tester) async {
    final controller = PureEditorController.fromPlainText('text');
    await tester.pumpWidget(host(controller));
    await tester.pump();

    await withPrimary(
      tester,
      () => tester.sendKeyEvent(LogicalKeyboardKey.digit8),
      shift: true,
    );
    expect(formats(controller), [const BlockFormat(BlockType.bulletList)]);

    await withPrimary(
      tester,
      () => tester.sendKeyEvent(LogicalKeyboardKey.digit2),
      alt: true,
    );
    expect(formats(controller), [const BlockFormat(BlockType.heading2)]);

    await withPrimary(
      tester,
      () => tester.sendKeyEvent(LogicalKeyboardKey.digit0),
      alt: true,
    );
    expect(formats(controller), [BlockFormat.paragraph]);
  });

  testWidgets('toolbar: list button, indent buttons, text style menu', (
    tester,
  ) async {
    final controller = PureEditorController.fromPlainText('item');
    await tester.pumpWidget(host(controller));
    await tester.pump();
    IconButton button(IconData icon) =>
        tester.widget<IconButton>(find.widgetWithIcon(IconButton, icon));

    expect(button(Icons.format_indent_increase).onPressed, isNull);
    await tester.tap(
      find.widgetWithIcon(IconButton, Icons.format_list_numbered),
    );
    await tester.pump();
    expect(formats(controller), [const BlockFormat(BlockType.numberedList)]);
    expect(button(Icons.format_list_numbered).isSelected, isTrue);

    await tester.tap(
      find.widgetWithIcon(IconButton, Icons.format_indent_increase),
    );
    await tester.pump();
    expect(formats(controller).single.indent, 1);

    await tester.tap(find.byType(PopupMenuButton<BlockType>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Heading 1').last);
    await tester.pumpAndSettle();
    expect(formats(controller), [const BlockFormat(BlockType.heading1)]);
    expect(find.text('Heading 1'), findsOneWidget); // menu label updated
  });
}
