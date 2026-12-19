import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<PureEditorController> pump(
  WidgetTester tester, {
  List<PureEditorToolbarItem> items = PureEditorToolbar.defaultItems,
  PureEditorToolbarIcons icons = const PureEditorToolbarIcons(),
  bool readOnly = false,
}) async {
  final controller = PureEditorController(
    document: Document([ParagraphBlock(id: 'a', text: 'hello')]),
    readOnly: readOnly,
  );
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            PureEditorToolbar(
              controller: controller,
              items: items,
              icons: icons,
              fontFamilies: const [],
              collapsible: false,
            ),
            Expanded(
              child: PureEditor(
                controller: controller,
                imageProvider: (_) => null,
              ),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pump();
  return controller;
}

Finder get separators => find.descendant(
  of: find.byType(PureEditorToolbar),
  matching: find.byType(VerticalDivider),
);

void main() {
  testWidgets('only the chosen tools show, in the given order', (tester) async {
    await pump(
      tester,
      items: const [
        PureEditorTool.italic,
        PureEditorTool.separator,
        PureEditorTool.bold,
      ],
    );
    expect(find.byTooltip('Undo (Ctrl+Z)'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(PureEditorToolbar),
        matching: find.byType(IconButton),
      ),
      findsNWidgets(2),
    );
    final italic = tester.getCenter(find.byIcon(Icons.format_italic));
    final bold = tester.getCenter(find.byIcon(Icons.format_bold));
    expect(italic.dx, lessThan(bold.dx));
    expect(separators, findsOneWidget);
  });

  testWidgets('separators at the ends or next to each other are dropped', (
    tester,
  ) async {
    await pump(
      tester,
      items: const [
        PureEditorTool.separator,
        PureEditorTool.bold,
        PureEditorTool.separator,
        PureEditorTool.fontFamily, // hidden: no fonts
        PureEditorTool.separator,
        PureEditorTool.italic,
        PureEditorTool.separator,
      ],
    );
    expect(separators, findsOneWidget);
  });

  testWidgets('custom icons replace the built-in ones', (tester) async {
    await pump(
      tester,
      icons: const PureEditorToolbarIcons(
        bold: Icon(Icons.star),
        alignLeft: Icon(Icons.home),
        textColor: Text('A'),
      ),
    );
    expect(find.byIcon(Icons.format_bold), findsNothing);
    expect(find.byIcon(Icons.star), findsOneWidget);
    // The alignment button shows the current alignment's icon.
    expect(find.byIcon(Icons.home), findsOneWidget);
    expect(find.text('A'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.star));
    await tester.pump();
  });

  testWidgets('a custom button: pressed, active and enabled', (tester) async {
    var saved = 0;
    final c = await pump(
      tester,
      items: [
        PureEditorTool.bold,
        PureEditorToolbarButton(
          key: const ValueKey('wrap'),
          icon: const Icon(Icons.wrap_text),
          tooltip: 'Make it a quote',
          onPressed: (c) => c.editor.setBlockType(BlockType.quote),
          isActive: (c) => c.editor.isBlockTypeActive(BlockType.quote),
          isEnabled: (c) => c.editor.selectedBlocks.isNotEmpty,
        ),
        PureEditorToolbarButton(
          icon: const Icon(Icons.save),
          tooltip: 'Save',
          onPressed: (_) => saved++,
          enabledWhenReadOnly: true,
        ),
        PureEditorToolbarWidget(
          (context, c) => Text('${c.editor.document.length} blocks'),
        ),
      ],
    );
    c.editor.setSelection(const DocSelection.collapsed(DocPosition('a', 1)));
    await tester.pump();
    IconButton wrap() => tester.widget<IconButton>(
      find
          .descendant(
            of: find.byKey(const ValueKey('wrap')),
            matching: find.byType(IconButton),
          )
          .first,
    );
    expect(wrap().isSelected, isFalse);
    await tester.tap(find.byTooltip('Make it a quote'));
    await tester.pump();
    expect(c.document.paragraph('a').type, BlockType.quote);
    expect(wrap().isSelected, isTrue);
    await tester.tap(find.byTooltip('Save'));
    expect(saved, 1);
    expect(find.text('1 blocks'), findsOneWidget);
  });

  testWidgets('read-only: custom buttons are greyed unless kept', (
    tester,
  ) async {
    final pressed = <String>[];
    await pump(
      tester,
      readOnly: true,
      items: [
        PureEditorToolbarButton(
          icon: const Icon(Icons.edit),
          tooltip: 'Edit',
          onPressed: (_) => pressed.add('edit'),
        ),
        PureEditorToolbarButton(
          icon: const Icon(Icons.print),
          tooltip: 'Print',
          onPressed: (_) => pressed.add('print'),
          enabledWhenReadOnly: true,
        ),
      ],
    );
    await tester.tap(find.byIcon(Icons.edit), warnIfMissed: false);
    await tester.tap(find.byIcon(Icons.print));
    expect(pressed, ['print']);
  });
}
