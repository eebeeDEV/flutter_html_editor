import 'package:editor_flutter/editor_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// An app that changes one English text.
class _Ours extends PureEditorStringsEn {
  const _Ours();

  @override
  String get bold => 'Strong';

  @override
  String get addLink => 'New link';
}

Widget _app(
  PureEditorController controller, {
  Locale? locale,
  Widget Function(Widget child)? wrap,
}) {
  final page = Scaffold(
    body: Column(
      children: [
        PureEditorToolbar(controller: controller),
        Expanded(child: PureEditor(controller: controller)),
      ],
    ),
  );
  return MaterialApp(
    locale: locale,
    supportedLocales: [
      for (final code in PureEditorStrings.builtIn.keys) Locale(code),
    ],
    localizationsDelegates: const [
      PureEditorStrings.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: wrap == null ? page : wrap(page),
  );
}

void main() {
  test('every built-in language has every text, translated', () {
    // The compiler checks that each class has them all; here, that none
    // is empty, the numbers show, and it isn't still English by mistake.
    const en = PureEditorStringsEn();
    expect(
      PureEditorStrings.builtIn.keys,
      containsAll(['en', 'nl', 'fr', 'de', 'es', 'it']),
    );
    for (final MapEntry(key: code, value: s)
        in PureEditorStrings.builtIn.entries) {
      final texts = [
        s.bold,
        s.insertTable,
        s.addLink,
        s.imageDescription,
        s.noResults,
        s.cancel,
        s.wrapTextPictureLeft,
        s.mergeCells,
      ];
      expect(texts, everyElement(isNotEmpty), reason: code);
      expect(s.heading(2), contains('2'), reason: code);
      expect(s.tableSize(3, 4), allOf(contains('3'), contains('4')));
      expect(s.matchPosition(2, 5), allOf(contains('2'), contains('5')));
      expect(s.replaced(7), contains('7'), reason: code);
      expect(s.roundCorners(8), contains('8'), reason: code);
      if (code != 'en') {
        expect(s.insertTable, isNot(en.insertTable), reason: code);
        expect(s.mergeCells, isNot(en.mergeCells), reason: code);
        expect(s.imageDescription, isNot(en.imageDescription), reason: code);
      }
    }
  });

  testWidgets('each built-in language reaches the toolbar', (tester) async {
    for (final MapEntry(key: code, value: s)
        in PureEditorStrings.builtIn.entries) {
      final controller = PureEditorController.fromPlainText('x');
      await tester.pumpWidget(_app(controller, locale: Locale(code)));
      await tester.pumpAndSettle();
      expect(find.byTooltip(s.insertTable), findsOneWidget, reason: code);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    }
  });

  testWidgets('English without any setup', (tester) async {
    final controller = PureEditorController.fromPlainText('Hello');
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PureEditorToolbar(controller: controller)),
      ),
    );
    expect(find.byTooltip('Insert table'), findsOneWidget);
    expect(find.text('Normal text'), findsOneWidget);
  });

  testWidgets('Dutch from the app locale, dialogs too', (tester) async {
    final controller = PureEditorController.fromPlainText('Hallo');
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller, locale: const Locale('nl')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Tabel invoegen'), findsOneWidget);
    expect(find.text('Normale tekst'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is Tooltip && (w.message ?? '').startsWith('Vet ('),
      ),
      findsOneWidget,
    );

    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is Tooltip && (w.message ?? '').startsWith('Link ('),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Link toevoegen'), findsOneWidget);
    expect(find.text('Annuleren'), findsOneWidget);
    await tester.tap(find.text('Toepassen'));
    await tester.pumpAndSettle();
    expect(find.text('Vul een adres in'), findsOneWidget);
    await tester.tap(find.text('Annuleren'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Afbeelding invoegen'));
    await tester.pumpAndSettle();
    expect(find.text('Adres van de afbeelding'), findsOneWidget);
    expect(find.text('Invoegen'), findsOneWidget);
  });

  testWidgets('a locale the editor lacks falls back to English', (
    tester,
  ) async {
    final controller = PureEditorController.fromPlainText('Olá');
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('pt'),
        supportedLocales: const [Locale('pt')],
        localizationsDelegates: const [
          PureEditorStrings.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(body: PureEditorToolbar(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Insert table'), findsOneWidget);
  });

  testWidgets('an app\'s own texts through the scope, dialogs too', (
    tester,
  ) async {
    final controller = PureEditorController.fromPlainText('Hello');
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(
        controller,
        locale: const Locale('nl'),
        wrap: (child) =>
            PureEditorStringsScope(strings: const _Ours(), child: child),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate(
        (w) => w is Tooltip && (w.message ?? '').startsWith('Strong ('),
      ),
      findsOneWidget,
    );
    // The scope wins over the app's Dutch; the rest is English.
    expect(find.byTooltip('Insert table'), findsOneWidget);
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is Tooltip && (w.message ?? '').startsWith('Link ('),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('New link'), findsOneWidget);
  });
}
