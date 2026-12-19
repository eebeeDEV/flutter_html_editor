import '../block.dart';
import '../document.dart';
import '../html/html_serializer.dart';
import '../inline_text.dart';

/// Converts a [Document] to Markdown (CommonMark, with GitHub's tables and
/// `~~strikethrough~~`).
///
/// Markdown has headings, paragraphs, bold, italic, strikethrough, inline
/// code, links, lists, quotes, code blocks, pictures and simple tables.
/// What it can't write (underline, colours, fonts, sizes, alignment, a
/// picture's width and placement, captions, table styling, merged cells,
/// empty lines) is left out, unless [keepHtml] is set: then it is written
/// as HTML inside the Markdown, which Markdown allows, so it all comes back
/// in [parseMarkdown] (other Markdown apps show it as they can).
///
/// Bold, italic and strikethrough are written as `**`, `*` and `~~`, or as
/// `<strong>`, `<em>` and `<del>` where Markdown wouldn't read the
/// asterisks as formatting (in "a**"b"**c", say).
String serializeMarkdown(Document document, {bool keepHtml = false}) {
  final out = _BlockWriter(keepHtml);
  out.blocks(document.blocks);
  return out.result();
}

class _BlockWriter {
  _BlockWriter(this.keepHtml);

  final bool keepHtml;
  final _chunks = <String>[];

  /// The last chunk was a list item: the next one joins it without a
  /// blank line (a "tight" list).
  bool _inList = false;

  /// The kind of the top-level list being written.
  BlockType? _listType;

  String result() {
    final text = _chunks.join();
    return text.isEmpty ? '' : '${text.trimRight()}\n';
  }

  void _block(String markdown) {
    if (_chunks.isNotEmpty) _chunks.add('\n\n');
    _chunks.add(markdown);
    _inList = false;
    _listType = null;
  }

  void _html(List<Block> blocks) =>
      _block(serializeHtml(Document(blocks)).trimRight());

  void blocks(List<Block> blocks) {
    final ordinals = listOrdinals(blocks);
    // Content indentation of each open list level, for nested items.
    final listIndents = <int>[];
    var i = 0;
    while (i < blocks.length) {
      final block = blocks[i];
      if (block is! ParagraphBlock || !block.type.isList) listIndents.clear();
      switch (block) {
        case ImageBlock():
          final next = i + 1 < blocks.length ? blocks[i + 1] : null;
          final caption =
              next is ParagraphBlock && next.type == BlockType.caption
              ? next
              : null;
          if (keepHtml &&
              (caption != null ||
                  block.width != null ||
                  block.align != ImageAlign.left)) {
            _html([block, ?caption]);
            i += caption == null ? 1 : 2;
            continue;
          }
          _block(_image(block));
        case TableBlock():
          if (keepHtml && !_plainTable(block)) {
            _html([block]);
          } else {
            _block(_table(block));
          }
        case DividerBlock():
          _block('---');
        case ParagraphBlock():
          if (keepHtml && _needsHtml(block)) {
            // Quote and code lines go as one group, as in HTML.
            var end = i + 1;
            if (block.type == BlockType.quote ||
                block.type == BlockType.codeBlock ||
                block.type.isList) {
              while (end < blocks.length &&
                  blocks[end] is ParagraphBlock &&
                  (blocks[end] as ParagraphBlock).type == block.type) {
                end++;
              }
            }
            _html(blocks.sublist(i, end));
            i = end;
            continue;
          }
          switch (block.type) {
            case BlockType.codeBlock:
              var end = i + 1;
              while (end < blocks.length &&
                  blocks[end] is ParagraphBlock &&
                  (blocks[end] as ParagraphBlock).type == BlockType.codeBlock) {
                end++;
              }
              _block(
                _fence([
                  for (final b in blocks.sublist(i, end))
                    (b as ParagraphBlock).text,
                ]),
              );
              i = end;
              continue;
            case BlockType.quote:
              var end = i + 1;
              while (end < blocks.length &&
                  blocks[end] is ParagraphBlock &&
                  (blocks[end] as ParagraphBlock).type == BlockType.quote) {
                end++;
              }
              final lines = [
                for (final b in blocks.sublist(i, end))
                  if ((b as ParagraphBlock).content.isNotEmpty)
                    _inline(b.content),
              ];
              if (lines.isNotEmpty) {
                _block(
                  lines
                      .map((l) => l.split('\n').map((x) => '> $x').join('\n'))
                      .join('\n>\n'),
                );
              }
              i = end;
              continue;
            case BlockType.bulletList ||
                BlockType.numberedList ||
                BlockType.checkList:
              _listItem(block, ordinals[i] ?? 1, listIndents);
            case BlockType.heading1 || BlockType.heading2 || BlockType.heading3:
              final level = block.type.index - BlockType.heading1.index + 1;
              final text = _inline(block.content).replaceAll('\\\n', ' ');
              if (text.isNotEmpty) _block('${'#' * level} $text');
            case BlockType.paragraph || BlockType.caption:
              if (block.content.isEmpty) {
                // Markdown has no empty paragraphs.
                if (keepHtml) _block('<p><br></p>');
              } else {
                _block(_inline(block.content));
              }
          }
      }
      i++;
    }
  }

  void _listItem(ParagraphBlock block, int ordinal, List<int> indents) {
    final level = block.indent;
    // Deeper than the open levels (skipped levels): as deep as possible.
    while (indents.length > level + 1) {
      indents.removeLast();
    }
    final start = level == 0 || indents.isEmpty
        ? 0
        : indents[(level - 1).clamp(0, indents.length - 1)];
    final marker = switch (block.type) {
      BlockType.numberedList => '$ordinal. ',
      _ => '- ',
    };
    // A checklist item's box is part of its text, after the marker.
    final box = block.type != BlockType.checkList
        ? ''
        : block.checked
        ? '[x] '
        : '[ ] ';
    final contentIndent = start + marker.length;
    if (indents.length > level) {
      indents[level] = contentIndent;
    } else {
      indents.add(contentIndent);
    }
    final text = _inline(block.content);
    final lines = text.split('\n');
    final item = StringBuffer('${' ' * start}$marker$box${lines.first}');
    for (final line in lines.skip(1)) {
      item.write('\n${' ' * contentIndent}$line');
    }
    // A list of the other kind right after one: a blank line between,
    // for people reading the Markdown.
    final sameList =
        !(level == 0 && _listType != null && _listType != block.type);
    if (level == 0) _listType = block.type;
    if (_inList && sameList) {
      _chunks.add('\n${item.toString().trimRight()}');
    } else {
      _block(item.toString().trimRight());
    }
    _inList = true;
  }

  /// Whether a text block has something only HTML can say.
  bool _needsHtml(ParagraphBlock block) =>
      (block.format.alignment != BlockAlignment.start ||
          block.format.direction != BlockDirection.auto) &&
      block.type != BlockType.codeBlock;

  String _inline(InlineText content) =>
      serializeInlineMarkdown(content, keepHtml: keepHtml);

  String _image(ImageBlock image) =>
      '![${_escapeText(image.alt, lineStart: false)}](${_url(image.src)})';

  /// A table Markdown can write as it is: a header row, no merged cells,
  /// one plain line per cell, default look.
  bool _plainTable(TableBlock table) {
    if (!table.headerRow ||
        table.columnWidths != null ||
        table.cellPadding != null ||
        table.cornerRadius != 0 ||
        table.borderWidth != 1 ||
        table.borderColor != TableBlock.defaultBorderColor) {
      return false;
    }
    for (var c = 0; c < table.columnCount; c++) {
      if (_columnAlign(table, c) == null) return false;
    }
    for (final cell in table.allCells) {
      if (cell.isMerged ||
          cell.background != null ||
          cell.verticalAlign != CellVerticalAlign.top) {
        return false;
      }
      if (cell.blocks case [ParagraphBlock(:final type, :final content)]) {
        if (type != BlockType.paragraph || content.text.contains('\n')) {
          return false;
        }
      } else {
        return false;
      }
    }
    return true;
  }

  /// The alignment all of column [c]'s text shares; null if it differs.
  BlockAlignment? _columnAlign(TableBlock table, int c) {
    BlockAlignment? align;
    for (var r = 0; r < table.rowCount; r++) {
      if (table.isCovered(r, c)) continue;
      for (final block in table.cellAt(r, c).blocks) {
        if (block is! ParagraphBlock) continue;
        final a = switch (block.format.alignment) {
          BlockAlignment.justify || BlockAlignment.left => BlockAlignment.start,
          final other => other,
        };
        if (align != null && a != align) return null;
        align = a;
      }
    }
    return align ?? BlockAlignment.start;
  }

  /// A GitHub table: the first row is its header (Markdown tables always
  /// have one). Covered cells of merged ones are empty; a cell's lines
  /// and pictures are joined into one line.
  String _table(TableBlock table) {
    String cellText(int r, int c) {
      if (table.isCovered(r, c)) return '';
      final parts = <String>[];
      for (final block in table.cellAt(r, c).blocks) {
        switch (block) {
          case ParagraphBlock(:final content):
            final text = _inline(content);
            if (text.isNotEmpty) parts.add(text);
          case ImageBlock():
            parts.add(_image(block));
          case TableBlock() || DividerBlock():
            break;
        }
      }
      return parts
          .join(keepHtml ? '<br>' : ' ')
          .replaceAll('\\\n', keepHtml ? '<br>' : ' ')
          .replaceAll('|', r'\|');
    }

    String row(int r) {
      final cells = [
        for (var c = 0; c < table.columnCount; c++) '| ${cellText(r, c)} ',
      ];
      return '${cells.join()}|';
    }

    final out = StringBuffer(row(0));
    out.write('\n');
    for (var c = 0; c < table.columnCount; c++) {
      out.write(switch (_columnAlign(table, c)) {
        BlockAlignment.center => '| :---: ',
        BlockAlignment.right => '| ---: ',
        _ => '| --- ',
      });
    }
    out.write('|');
    for (var r = 1; r < table.rowCount; r++) {
      out.write('\n${row(r)}');
    }
    return out.toString();
  }
}

/// A fenced code block, its fence longer than any run of backticks in it.
String _fence(List<String> lines) {
  final text = lines.join('\n');
  var longest = 0;
  for (final m in RegExp('`+').allMatches(text)) {
    if (m[0]!.length > longest) longest = m[0]!.length;
  }
  final fence = '`' * (longest < 3 ? 3 : longest + 1);
  return '$fence\n$text\n$fence';
}

/// A link or picture address: spaces and brackets percent-encoded, so it
/// can go in `(...)` as it is.
String _url(String href) => href
    .replaceAll(' ', '%20')
    .replaceAll('(', '%28')
    .replaceAll(')', '%29')
    .replaceAll('<', '%3C')
    .replaceAll('>', '%3E');

// ---------------------------------------------------------------------------
// Inline

/// Writes [content] as inline Markdown (see [serializeMarkdown]). Line
/// breaks inside it become hard breaks: a backslash at the line's end.
String serializeInlineMarkdown(InlineText content, {bool keepHtml = false}) {
  final tokens = _tokens(content, keepHtml);
  _moveSpacesOut(tokens);
  return _write(tokens);
}

/// Outermost first, as in HTML; code innermost (its text is literal).
const _markOrder = [
  MarkType.link,
  MarkType.fontFamily,
  MarkType.fontSize,
  MarkType.textColor,
  MarkType.highlight,
  MarkType.underline,
  MarkType.bold,
  MarkType.italic,
  MarkType.strikethrough,
  MarkType.superscript,
  MarkType.subscript,
  MarkType.code,
];

sealed class _Token {}

class _Text extends _Token {
  _Text(this.text, {this.code = false});
  String text;
  final bool code;
}

class _Open extends _Token {
  _Open(this.mark);
  final Mark mark;
  late _Close close;

  /// Written as an HTML tag rather than Markdown delimiters.
  bool asHtml = false;

  /// Bold and italic as `__` and `_` rather than `**` and `*`.
  bool underscores = false;

  String get delimiter {
    final d = _delimiter(mark.type);
    return underscores ? d.replaceAll('*', '_') : d;
  }
}

class _Close extends _Token {
  _Close(this.open);
  final _Open open;
}

bool _markdownMark(MarkType type) =>
    type == MarkType.bold ||
    type == MarkType.italic ||
    type == MarkType.strikethrough;

/// The runs as text and open/close tokens, properly nested (like the HTML
/// writer's tags). Marks Markdown can't write are left out unless
/// [keepHtml].
List<_Token> _tokens(InlineText content, bool keepHtml) {
  final tokens = <_Token>[];
  final open = <_Open>[];
  bool wanted(Mark m) =>
      keepHtml ||
      _markdownMark(m.type) ||
      m.type == MarkType.link ||
      m.type == MarkType.code;
  for (final run in content.runs) {
    final marks = [
      for (final type in _markOrder)
        ...run.marks.where((m) => m.type == type && wanted(m)),
    ];
    // Marks already open stay open, outside any new ones, as far as they
    // all go on: "*a **b** c*" rather than closing and reopening.
    var keep = 0;
    while (keep < open.length && marks.contains(open[keep].mark)) {
      keep++;
    }
    final opensMore = marks.length > keep;
    // Code stays innermost: its text is literal.
    final code = open
        .take(keep)
        .toList()
        .indexWhere((o) => o.mark.type == MarkType.code);
    if (opensMore && code != -1) keep = code;
    while (open.length > keep) {
      final o = open.removeLast();
      tokens.add(o.close = _Close(o));
    }
    final stillOpen = {for (final o in open) o.mark};
    for (final mark in marks.where((m) => !stillOpen.contains(m))) {
      final o = _Open(mark);
      tokens.add(o);
      open.add(o);
    }
    tokens.add(_Text(run.text, code: run.marks.contains(Mark.code)));
  }
  while (open.isNotEmpty) {
    final o = open.removeLast();
    tokens.add(o.close = _Close(o));
  }
  return tokens;
}

/// Markdown doesn't read `** bold**` as bold: spaces just inside bold,
/// italic or strikethrough move just outside it.
void _moveSpacesOut(List<_Token> tokens) {
  for (var i = 0; i < tokens.length; i++) {
    final t = tokens[i];
    if (t is _Open && _markdownMark(t.mark.type)) {
      final next = i + 1 < tokens.length ? tokens[i + 1] : null;
      if (next is _Text && !next.code) {
        final spaces = next.text.length - next.text.trimLeft().length;
        if (spaces > 0) {
          tokens.insert(i, _Text(next.text.substring(0, spaces)));
          next.text = next.text.substring(spaces);
          i++;
        }
      }
    }
  }
  for (var i = tokens.length - 1; i >= 0; i--) {
    final t = tokens[i];
    if (t is _Close && _markdownMark(t.open.mark.type)) {
      final previous = i > 0 ? tokens[i - 1] : null;
      if (previous is _Text && !previous.code) {
        final trimmed = previous.text.trimRight();
        final spaces = previous.text.length - trimmed.length;
        if (spaces > 0) {
          tokens.insert(i + 1, _Text(previous.text.substring(trimmed.length)));
          previous.text = trimmed;
        }
      }
    }
  }
  tokens.removeWhere((t) => t is _Text && t.text.isEmpty);
  // A mark around nothing (only spaces were in it) is dropped.
  for (var i = 0; i + 1 < tokens.length; i++) {
    if (tokens[i] case _Open(:final close) when tokens[i + 1] == close) {
      tokens.removeRange(i, i + 2);
      i = i > 0 ? i - 2 : -1;
    }
  }
}

String _delimiter(MarkType type) => switch (type) {
  MarkType.bold => '**',
  MarkType.italic => '*',
  _ => '~~',
};

String _htmlTag(MarkType type) => switch (type) {
  MarkType.bold => 'strong',
  MarkType.italic => 'em',
  _ => 'del',
};

bool _isSpace(String? c) => c == null || c.trim().isEmpty;

final _punctuation = RegExp(r'''[!-/:-@\[-`{-~\p{P}\p{S}]''', unicode: true);

bool _isPunctuation(String? c) => c != null && _punctuation.hasMatch(c);

String _write(List<_Token> tokens) {
  // The text characters each delimiter would touch, to check Markdown's
  // rules for where `*` and `~~` open and close.
  String? charBefore(int i) {
    for (var j = i - 1; j >= 0; j--) {
      final t = tokens[j];
      if (t is _Text) return t.text[t.text.length - 1];
      if (t is _Open && t.mark.type == MarkType.code) return '`';
      if (t is _Close && t.open.mark.type == MarkType.code) return '`';
      if (t is _Open || t is _Close) {
        final mark = t is _Open ? t.mark : (t as _Close).open.mark;
        if (_markdownMark(mark.type)) {
          final open = t is _Open ? t : (t as _Close).open;
          return open.asHtml ? '>' : open.delimiter[0];
        }
        if (mark.type == MarkType.link) return t is _Open ? '[' : ')';
        return '>'; // An HTML tag.
      }
    }
    return null;
  }

  String? charAfter(int i) {
    for (var j = i + 1; j < tokens.length; j++) {
      final t = tokens[j];
      if (t is _Text) return t.text[0];
      if (t is _Open || t is _Close) {
        final mark = t is _Open ? t.mark : (t as _Close).open.mark;
        if (mark.type == MarkType.code) return '`';
        if (_markdownMark(mark.type)) {
          final open = t is _Open ? t : (t as _Close).open;
          return open.asHtml ? '>' : open.delimiter[0];
        }
        if (mark.type == MarkType.link) return t is _Open ? '[' : ']';
        return '<';
      }
    }
    return null;
  }

  for (var i = 0; i < tokens.length; i++) {
    final t = tokens[i];
    if (t is! _Open || !_markdownMark(t.mark.type)) continue;
    final j = tokens.indexOf(t.close, i);
    final before = charBefore(i);
    final first = charAfter(i);
    final last = charBefore(j);
    final after = charAfter(j);

    // Markdown's rules for where a run of the delimiter's character can
    // open and close; and it must not run together with the same
    // character (that would make one longer run).
    bool works(String c) {
      final leftFlanking =
          !_isSpace(first) &&
          (!_isPunctuation(first) ||
              _isSpace(before) ||
              _isPunctuation(before));
      final closesFlanking =
          !_isSpace(last) &&
          (!_isPunctuation(last) || _isSpace(after) || _isPunctuation(after));
      if (!leftFlanking || !closesFlanking) return false;
      if (before == c || first == c || last == c || after == c) return false;
      if (c == '_') {
        // `_` doesn't work inside words.
        final openRight =
            !_isSpace(before) &&
            (!_isPunctuation(before) ||
                _isSpace(first) ||
                _isPunctuation(first));
        final closeLeft =
            !_isSpace(after) &&
            (!_isPunctuation(after) || _isSpace(last) || _isPunctuation(last));
        if (openRight && !_isPunctuation(before)) return false;
        if (closeLeft && !_isPunctuation(after)) return false;
      }
      return true;
    }

    final main = _delimiter(t.mark.type)[0];
    if (works(main)) continue;
    if (main == '*' && works('_')) {
      t.underscores = true;
    } else {
      t.asHtml = true;
    }
  }

  final out = StringBuffer();
  var lineStart = true;
  for (final t in tokens) {
    switch (t) {
      case _Text(:final text, :final code):
        if (code) {
          out.write(_codeSpan(text));
        } else {
          final lines = text.split('\n');
          for (final (k, line) in lines.indexed) {
            if (k > 0) {
              out.write('\\\n');
              lineStart = true;
            }
            out.write(_escapeText(line, lineStart: lineStart));
            if (line.isNotEmpty) lineStart = false;
          }
          continue;
        }
      case _Open(:final mark):
        out.write(switch (mark.type) {
          MarkType.code => '',
          MarkType.link => '[',
          MarkType.bold || MarkType.italic || MarkType.strikethrough =>
            t.asHtml ? '<${_htmlTag(mark.type)}>' : t.delimiter,
          _ => _htmlOpen(mark),
        });
      case _Close(:final open):
        final mark = open.mark;
        out.write(switch (mark.type) {
          MarkType.code => '',
          MarkType.link => '](${_url(mark.href ?? '')})',
          MarkType.bold || MarkType.italic || MarkType.strikethrough =>
            open.asHtml ? '</${_htmlTag(mark.type)}>' : open.delimiter,
          _ => _htmlClose(mark),
        });
    }
    lineStart = false;
  }
  return out.toString();
}

/// The HTML writer's tag for a mark Markdown has no syntax for.
String _htmlOpen(Mark mark) {
  final html = serializeInlineHtml(InlineText.plain('\u0000', {mark}));
  return html.substring(0, html.indexOf('\u0000'));
}

String _htmlClose(Mark mark) {
  final html = serializeInlineHtml(InlineText.plain('\u0000', {mark}));
  return html.substring(html.indexOf('\u0000') + 1);
}

/// Inline code: a backtick run longer than any inside it, padded with a
/// space where the text starts or ends with a backtick (or a space).
String _codeSpan(String text) {
  var longest = 0;
  for (final m in RegExp('`+').allMatches(text)) {
    if (m[0]!.length > longest) longest = m[0]!.length;
  }
  final ticks = '`' * (longest + 1);
  final pad =
      text.startsWith('`') ||
          text.endsWith('`') ||
          (text.startsWith(' ') && text.endsWith(' ') && text.trim().isNotEmpty)
      ? ' '
      : '';
  return '$ticks$pad${text.replaceAll('\n', ' ')}$pad$ticks';
}

final _entityLike = RegExp(
  r'&(#[0-9]+|#[xX][0-9a-fA-F]+|[A-Za-z][A-Za-z0-9]*);',
);
final _orderedStart = RegExp(r'^(\d{1,9})([.)])');

/// Escapes what Markdown would read as formatting. At a line's start
/// ([lineStart]) also what would start a heading, list, quote, rule or
/// code block there.
String _escapeText(String text, {required bool lineStart}) {
  final out = StringBuffer();
  var start = 0;
  if (lineStart) {
    // Leading spaces would be dropped, or (four) make a code block.
    final trimmed = text.trimLeft();
    start = text.length - trimmed.length;
    final ordered = _orderedStart.firstMatch(trimmed);
    if (ordered != null) {
      out.write('${ordered[1]}\\${ordered[2]}');
      start += ordered[0]!.length;
    } else if (trimmed.isNotEmpty && '#>-+=|'.contains(trimmed[0])) {
      out.write('\\${trimmed[0]}');
      start++;
    }
  }
  for (var i = start; i < text.length; i++) {
    final c = text[i];
    switch (c) {
      case r'\' || '`' || '*' || '[' || ']' || '<' || '~':
        out.write('\\$c');
      case '_':
        // Inside a word it can't make italics: snake_case stays readable.
        final before = i > 0 ? text[i - 1] : '';
        final after = i + 1 < text.length ? text[i + 1] : '';
        final word = RegExp(r'[\p{L}\p{N}]', unicode: true);
        out.write(word.hasMatch(before) && word.hasMatch(after) ? '_' : r'\_');
      case '&':
        out.write(_entityLike.matchAsPrefix(text, i) != null ? r'\&' : '&');
      case '!':
        // Before an escaped bracket it can't start a picture anyway.
        out.write('!');
      default:
        out.write(c);
    }
  }
  return out.toString();
}
