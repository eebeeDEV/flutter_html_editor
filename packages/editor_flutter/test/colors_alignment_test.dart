import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late PureEditorController controller;
  late FocusNode focus;

  Future<void> pumpEditor(WidgetTester tester, String html) async {
    controller = PureEditorController.fromHtml(html);
    focus = FocusNode();
    addTearDown(focus.dispose);
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              PureEditorToolbar(
                controller: controller,
                editorFocusNode: focus,
                collapsible: false,
              ),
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

  String id(int i) => controller.document.blocks[i].id;

  void select(int block, int from, int to) => controller.editor.setSelection(
    DocSelection(
      base: DocPosition(id(block), from),
      extent: DocPosition(id(block), to),
    ),
  );

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }

  String html() => controller.toHtml().trim();

  testWidgets('text colour and highlight from the toolbar', (tester) async {
    await pumpEditor(tester, '<p>hello world</p>');
    select(0, 0, 5);
    await tester.pump();

    await tapKey(tester, 'toolbar-text-color');
    await tapKey(tester, 'color-swatch-c62828');
    expect(html(), '<p><span style="color: #c62828">hello</span> world</p>');

    await tapKey(tester, 'toolbar-highlight');
    await tapKey(tester, 'color-swatch-fff59d');
    expect(
      html(),
      '<p><span style="color: #c62828"><span style="background-color: '
      '#fff59d">hello</span></span> world</p>',
    );

    // The current colour is marked in the menu; Default removes it.
    await tapKey(tester, 'toolbar-text-color');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('color-swatch-c62828')),
        matching: find.byIcon(Icons.check),
      ),
      findsOneWidget,
    );
    await tapKey(tester, 'color-default');
    expect(
      html(),
      '<p><span style="background-color: #fff59d">hello</span> world</p>',
    );
    expect(focus.hasFocus, isTrue);
  });

  testWidgets('the colour bar under the button shows the current colour', (
    tester,
  ) async {
    await pumpEditor(
      tester,
      '<p><span style="color:#1565c0">blue</span> plain</p>',
    );
    Color? bar() {
      final container = tester.widget<Container>(
        find.descendant(
          of: find.byKey(const ValueKey('toolbar-text-color')),
          matching: find.byWidgetPredicate(
            (w) => w is Container && w.decoration is BoxDecoration,
          ),
        ),
      );
      return (container.decoration! as BoxDecoration).color;
    }

    controller.editor.setSelection(
      DocSelection.collapsed(DocPosition(id(0), 2)),
    );
    await tester.pump();
    expect(bar(), const Color(0xFF1565C0));
    controller.editor.setSelection(
      DocSelection.collapsed(DocPosition(id(0), 8)),
    );
    await tester.pump();
    expect(bar(), isNot(const Color(0xFF1565C0)));
  });

  testWidgets('alignment from the menu and the shortcuts', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    await pumpEditor(tester, '<p>one</p><p>two</p>');
    select(0, 1, 1);
    await tester.pump();

    await tapKey(tester, 'toolbar-align');
    await tapKey(tester, 'align-center');
    expect(html(), '<p style="text-align: center">one</p>\n<p>two</p>');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('toolbar-align')),
        matching: find.byIcon(Icons.format_align_center),
      ),
      findsOneWidget,
    );

    controller.editor.setSelection(
      DocSelection(base: DocPosition(id(0), 0), extent: DocPosition(id(1), 1)),
    );
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pump();
    expect(
      html(),
      '<p style="text-align: right">one</p>\n'
      '<p style="text-align: right">two</p>',
    );
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('aligned lines and the caret use the block width', (
    tester,
  ) async {
    await pumpEditor(
      tester,
      '<p>left</p><p style="text-align:center">mid</p>'
      '<p style="text-align:right">end</p>',
    );
    PureEditorBlockBox box(int i) => tester
        .renderObjectList<RenderParagraphBlock>(find.byType(ParagraphBlockView))
        .elementAt(i);
    final width = (box(0) as RenderBox).size.width;

    expect(box(0).caretRect(0).left, lessThan(5));
    final mid = box(1).caretRect(0).left;
    expect(mid, greaterThan(width / 2 - 40));
    expect(mid, lessThan(width / 2));
    expect(box(2).caretRect(3).left, greaterThan(width - 10));

    // A click in the middle of the centered line lands in its text.
    expect(box(1).offsetAt(Offset(width / 2, 5)), inInclusiveRange(1, 2));
  });
}
