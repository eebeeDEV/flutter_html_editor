import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The toolbar and editor in a phone-sized screen.
Widget phone(
  PureEditorController controller,
  FocusNode focusNode, {
  bool? collapsible,
}) => MaterialApp(
  home: MediaQuery(
    data: const MediaQueryData(size: Size(390, 844)),
    child: Scaffold(
      body: Column(
        children: [
          PureEditorToolbar(
            controller: controller,
            editorFocusNode: focusNode,
            collapsible: collapsible,
          ),
          Expanded(
            child: PureEditor(
              controller: controller,
              focusNode: focusNode,
              autofocus: true,
            ),
          ),
        ],
      ),
    ),
  ),
);

void main() {
  late PureEditorController controller;
  late FocusNode focusNode;
  setUp(() {
    controller = PureEditorController.fromPlainText('hello');
    focusNode = FocusNode();
  });
  tearDown(() => focusNode.dispose());

  final collapse = find.byKey(const ValueKey('toolbar-collapse'));
  final hideKeyboard = find.byKey(const ValueKey('toolbar-hide-keyboard'));

  testWidgets('collapses to one scrolling row and back', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(phone(controller, focusNode));
    await tester.pump();
    final tall = tester.getSize(find.byType(PureEditorToolbar)).height;

    await tester.tap(collapse);
    await tester.pump();
    expect(find.byKey(const ValueKey('toolbar-row')), findsOneWidget);
    final short = tester.getSize(find.byType(PureEditorToolbar)).height;
    expect(short, lessThan(tall / 2));
    expect(find.byTooltip('Show all tools'), findsOneWidget);
    // Buttons still work from the row, and the editor keeps its focus.
    expect(focusNode.hasFocus, isTrue);

    await tester.tap(collapse);
    await tester.pump();
    expect(find.byKey(const ValueKey('toolbar-row')), findsNothing);
    expect(tester.getSize(find.byType(PureEditorToolbar)).height, tall);
  });

  testWidgets('hide-keyboard button only while the keyboard shows', (
    tester,
  ) async {
    await tester.pumpWidget(phone(controller, focusNode));
    await tester.pump();
    expect(hideKeyboard.hitTestable(), findsNothing);
    final toolbarHeight = tester.getSize(find.byType(PureEditorToolbar)).height;

    // The keyboard opens: the window's bottom inset grows.
    tester.view.viewInsets = const FakeViewPadding(bottom: 600);
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();
    expect(focusNode.hasFocus, isTrue);
    // Its place was kept: the other buttons did not move.
    expect(
      tester.getSize(find.byType(PureEditorToolbar)).height,
      toolbarHeight,
    );
    await tester.tap(hideKeyboard);
    await tester.pump();
    // The editor lets go of focus (closing the keyboard), keeping the
    // selection.
    expect(focusNode.hasFocus, isFalse);
    expect(controller.selection, isNotNull);
  });

  testWidgets('no collapse button on desktops unless asked', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    await tester.pumpWidget(phone(controller, focusNode));
    expect(collapse, findsNothing);
    await tester.pumpWidget(phone(controller, focusNode, collapsible: true));
    expect(collapse, findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('opening the keyboard keeps the caret in view', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    controller = PureEditorController.fromPlainText(
      List.generate(40, (i) => 'line $i').join('\n'),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PureEditor(
            controller: controller,
            focusNode: focusNode,
            autofocus: true,
          ),
        ),
      ),
    );
    await tester.pump();
    // The last paragraph that fits on screen, near the bottom.
    final lines = find.byType(ParagraphBlockView);
    var last = 0;
    for (var i = 0; i < lines.evaluate().length; i++) {
      if (tester.getRect(lines.at(i)).bottom <= 844) last = i;
    }
    expect(tester.getRect(lines.at(last)).top, greaterThan(500));
    controller.editor.setSelection(
      DocSelection.collapsed(DocPosition('p$last', 2)),
    );
    await tester.pump();

    tester.view.viewInsets = const FakeViewPadding(bottom: 400);
    await tester.pump();
    await tester.pump();
    await tester.pump();
    final rect = tester.getRect(
      find.byWidgetPredicate(
        (w) => w is ParagraphBlockView && w.content.text == 'line $last',
      ),
    );
    expect(rect.bottom, lessThanOrEqualTo(844 - 400));
  });

  testWidgets('every tap in the text asks for the keyboard', (tester) async {
    await tester.pumpWidget(phone(controller, focusNode));
    await tester.pump();
    expect(focusNode.hasFocus, isTrue);
    tester.testTextInput.log.clear();

    // Already focused (as after autofocus, which Android may ignore).
    await tester.tapAt(
      tester.getTopLeft(find.byType(ParagraphBlockView)) + const Offset(4, 8),
      kind: PointerDeviceKind.touch,
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      tester.testTextInput.log.map((call) => call.method),
      contains('TextInput.show'),
    );
  });
}
