// A complete editor screen: the toolbar above the editor. The demo app in
// the repository shows every feature:
// https://github.com/eebeeDEV/flutter_html_editor/tree/main/example
import 'package:flutter/material.dart';
import 'package:pure_editor/pure_editor.dart';

void main() => runApp(const MaterialApp(home: NoteEditor()));

class NoteEditor extends StatefulWidget {
  const NoteEditor({super.key});

  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> {
  final controller = PureEditorController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Note'),
        actions: [
          IconButton(
            icon: const Icon(Icons.code),
            tooltip: 'Show HTML',
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) =>
                  AlertDialog(content: SelectableText(controller.toHtml())),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          PureEditorToolbar(controller: controller),
          Expanded(
            child: PureEditor(
              controller: controller,
              autofocus: true,
              placeholder: 'Write something…',
            ),
          ),
        ],
      ),
    );
  }
}
