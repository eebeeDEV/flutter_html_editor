import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'editor_view_test.dart' show sendDelta;

void main() {
  late PureEditorController controller;
  late FocusNode focus;

  Future<void> pumpEditor(WidgetTester tester, String text) async {
    controller = PureEditorController.fromPlainText(text);
    focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              PureEditorToolbar(controller: controller, editorFocusNode: focus),
              Expanded(
                child: PureEditor(
                  controller: controller,
                  focusNode: focus,
                  autofocus: true,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> pick(WidgetTester tester, String tooltip, String item) async {
    await tester.tap(find.byTooltip(tooltip));
    await tester.pumpAndSettle();
    await tester.tap(find.text(item).last);
    await tester.pumpAndSettle();
  }

  String html() => controller.toHtml().trim();

  testWidgets('with a caret, the font applies only to the text typed next', (
    tester,
  ) async {
    await pumpEditor(tester, 'hello world');
    controller.editor.setSelection(
      const DocSelection.collapsed(DocPosition('p0', 5)),
    );
    await tester.pump();

    await pick(tester, 'Font', 'Georgia');
    expect(html(), '<p>hello world</p>'); // paragraph unchanged
    expect(find.byTooltip('Font'), findsOneWidget);
    expect(find.text('Georgia'), findsOneWidget); // picker shows the choice

    var text = 'hello world';
    var at = 5;
    for (final ch in ' new'.split('')) {
      await sendDelta(
        tester,
        oldText: text,
        start: at,
        end: at,
        text: ch,
        caret: at + 1,
      );
      text = text.replaceRange(at, at, ch);
      at++;
    }
    expect(
      html(),
      '<p>hello<span style="font-family: Georgia"> new</span> world</p>',
    );
  });

  testWidgets('with a selection, only the selected word changes', (
    tester,
  ) async {
    await pumpEditor(tester, 'one two three');
    controller.editor.setSelection(
      const DocSelection(
        base: DocPosition('p0', 4),
        extent: DocPosition('p0', 7),
      ),
    );
    await tester.pump();

    await pick(tester, 'Font size', '24');
    expect(html(), '<p>one <span style="font-size: 24px">two</span> three</p>');

    // The selection is kept, so "Default" undoes it.
    await pick(tester, 'Font size', 'Default');
    expect(html(), '<p>one two three</p>');
  });

  testWidgets('the font is rendered on the text', (tester) async {
    await pumpEditor(tester, 'ab');
    controller.editor.setSelection(
      const DocSelection(
        base: DocPosition('p0', 1),
        extent: DocPosition('p0', 2),
      ),
    );
    controller.editor.applyMark(const Mark.fontSize(30));
    controller.editor.applyMark(const Mark.fontFamily('Georgia'));
    await tester.pump();

    final content =
        (controller.document.blocks.single as ParagraphBlock).content;
    final span = const PureEditorStyles().buildSpan(content, const TextStyle());
    final spans = <TextSpan>[];
    span.visitChildren((s) {
      spans.add(s as TextSpan);
      return true;
    });
    expect(spans.first.style, isNull);
    expect(spans.last.style!.fontSize, 30);
    expect(spans.last.style!.fontFamily, 'Georgia');
  });
}
