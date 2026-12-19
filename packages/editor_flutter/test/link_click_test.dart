import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'mouse_selection_test.dart' show at, click;

void main() {
  late PureEditorController controller;
  late List<String> opened;

  // "go to " + link "flutter.dev" (6..17) + " now"
  Future<void> pumpEditor(WidgetTester tester) async {
    controller = PureEditorController.fromHtml(
      '<p>go to <a href="https://flutter.dev">flutter.dev</a> now</p>',
    );
    opened = [];
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: DefaultTextStyle(
          style: const TextStyle(fontSize: 16, color: Color(0xFF000000)),
          child: PureEditor(controller: controller, onLinkTap: opened.add),
        ),
      ),
    );
  }

  /// Middle of the character at [index] (between its two boundaries).
  Offset charCenter(WidgetTester tester, int index) =>
      (at(tester, 0, index) + at(tester, 0, index + 1)) / 2;

  Future<void> withModifier(
    WidgetTester tester,
    LogicalKeyboardKey key,
    Future<void> Function() body,
  ) async {
    await tester.sendKeyDownEvent(key);
    await body();
    await tester.sendKeyUpEvent(key);
  }

  LogicalKeyboardKey platformModifier() => switch (defaultTargetPlatform) {
    TargetPlatform.macOS || TargetPlatform.iOS => LogicalKeyboardKey.metaLeft,
    _ => LogicalKeyboardKey.controlLeft,
  };

  testWidgets('a plain click on a link only places the caret', (tester) async {
    await pumpEditor(tester);
    await click(tester, at(tester, 0, 9));
    expect(opened, isEmpty);
    expect(
      controller.selection,
      const DocSelection.collapsed(DocPosition('h0', 9)),
    );
  });

  testWidgets(
    'the platform key + click opens the link',
    (tester) async {
      await pumpEditor(tester);
      final before = controller.selection;
      await withModifier(tester, platformModifier(), () async {
        await click(tester, charCenter(tester, 8));
      });
      expect(opened, ['https://flutter.dev']);
      expect(controller.selection, before); // caret didn't move
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.macOS,
      TargetPlatform.windows,
      TargetPlatform.linux,
    }),
  );

  testWidgets(
    'the other key (Ctrl on macOS) does not open links',
    (tester) async {
      await pumpEditor(tester);
      await withModifier(tester, LogicalKeyboardKey.controlLeft, () async {
        await click(tester, charCenter(tester, 8));
      });
      expect(opened, isEmpty);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets('the platform key + click on normal text places the caret', (
    tester,
  ) async {
    await pumpEditor(tester);
    await withModifier(tester, platformModifier(), () async {
      await click(tester, charCenter(tester, 2)); // "t" of "to"
    });
    expect(opened, isEmpty);
    expect(controller.selection.extent.offset, anyOf(2, 3));
  });

  testWidgets('clicking past the end of the line is not a link click', (
    tester,
  ) async {
    controller = PureEditorController.fromHtml(
      '<p><a href="https://a.b">x</a></p>',
    );
    opened = [];
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: DefaultTextStyle(
          style: const TextStyle(fontSize: 16, color: Color(0xFF000000)),
          child: PureEditor(controller: controller, onLinkTap: opened.add),
        ),
      ),
    );
    await withModifier(tester, platformModifier(), () async {
      await click(tester, at(tester, 0, 1) + const Offset(200, 0));
    });
    expect(opened, isEmpty);
  });

  testWidgets('the pointer is a hand over a link while the key is held', (
    tester,
  ) async {
    await pumpEditor(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(charCenter(tester, 8));
    await tester.pump();

    MouseCursor cursor() =>
        RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1)!;
    expect(cursor(), SystemMouseCursors.text);

    await tester.sendKeyDownEvent(platformModifier());
    await tester.pump();
    expect(cursor(), SystemMouseCursors.click);

    await tester.sendKeyUpEvent(platformModifier());
    await tester.pump();
    expect(cursor(), SystemMouseCursors.text);
  });
}
