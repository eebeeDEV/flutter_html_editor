// Checks that every ```dart block in the packages' READMEs compiles.
//
//   cd example && dart run tool/check_readme_snippets.dart
//
// Each block becomes a file of its own, after the imports and the few
// names the READMEs take as given (`controller`, `context`, an upload
// function), and the analyzer reads them all.
import 'dart:io';

const _flutterPreamble = '''
// ignore_for_file: unused_element, unused_local_variable, unused_import
import 'dart:typed_data';

import 'package:pure_editor/pure_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

late BuildContext context;
const storedHtml = '<p>Saved</p>';
const token = 'secret';
void saveDraft(String html) {}
void openUrl(String href) {}
Future<String?> askForLink(BuildContext context) async => null;
Future<({String name, Uint8List bytes})?> pickImageFile() async => null;
Future<String> uploadImage(Uint8List bytes) async => 'https://example.com/a.png';
''';

const _givenController = 'late PureEditorController controller;\n';

const _givenNoteEditor = '''
class NoteEditor extends StatelessWidget {
  const NoteEditor({super.key});
  @override
  Widget build(BuildContext context) => const SizedBox();
}
''';

const _corePreamble = '''
// ignore_for_file: unused_element, unused_local_variable, unused_import
import 'package:pure_editor_core/pure_editor_core.dart';
''';

void main() {
  final root = File.fromUri(Platform.script).parent.parent.parent;
  final out = Directory('${root.path}/example/.dart_tool/readme_snippets');
  if (out.existsSync()) out.deleteSync(recursive: true);
  out.createSync(recursive: true);

  var count = 0;
  for (final (package, preamble) in [
    ('pure_editor', _flutterPreamble),
    ('pure_editor_core', _corePreamble),
  ]) {
    final readme = File('${root.path}/packages/$package/README.md');
    final blocks = RegExp(
      r'```dart\n(.*?)```',
      dotAll: true,
    ).allMatches(readme.readAsStringSync());
    var i = 0;
    for (final block in blocks) {
      final code = block.group(1)!;
      final given = StringBuffer(preamble);
      if (package == 'pure_editor') {
        if (!RegExp(r'^final controller\b', multiLine: true).hasMatch(code)) {
          given.write(_givenController);
        }
        if (!code.contains('class NoteEditor ')) given.write(_givenNoteEditor);
      }
      File(
        '${out.path}/${package}_${(++i).toString().padLeft(2, '0')}.dart',
      ).writeAsStringSync('$given\n$code');
      count++;
    }
  }
  stdout.writeln('$count snippets; analyzing…');
  final result = Process.runSync('flutter', [
    'analyze',
    out.path,
  ], workingDirectory: '${root.path}/example');
  stdout.write(result.stdout);
  stderr.write(result.stderr);
  exit(result.exitCode);
}
