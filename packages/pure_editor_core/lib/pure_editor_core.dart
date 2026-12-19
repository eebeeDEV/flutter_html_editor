/// Pure-Dart core of the editor: document model, operations, selection,
/// undo/redo, HTML import/export. No Flutter imports, so it can be
/// unit-tested with plain `dart test` and reused outside Flutter.
library;

export 'src/block.dart';
export 'src/document.dart';
export 'src/editor.dart';
export 'src/find.dart';
export 'src/history.dart';
export 'src/html/entities.dart' show decodeEntities;
export 'src/html/html_parser.dart';
export 'src/html/html_serializer.dart';
export 'src/html/sanitize.dart';
export 'src/inline_text.dart';
export 'src/markdown/markdown_parser.dart';
export 'src/markdown/markdown_serializer.dart';
export 'src/operation.dart';
export 'src/position.dart';
export 'src/grapheme.dart';
export 'src/text_boundaries.dart';
export 'src/transaction.dart';
