import '../document.dart';
import '../html/html_parser.dart';

/// Reads Markdown into a [Document]: CommonMark (headings, emphasis, code,
/// links, pictures, lists, quotes, rules, HTML) with GitHub's tables,
/// `~~strikethrough~~` and bare `https://` links.
///
/// The Markdown becomes HTML ([markdownToHtml]), read as [parseHtml] reads
/// it: HTML inside the Markdown is kept (and made safe) the same way.
Document parseMarkdown(String markdown, {String Function()? newId}) =>
    parseHtml(markdownToHtml(markdown), newId: newId);

/// Markdown to HTML. Follows CommonMark's rules for the common cases;
/// some rare corners (link titles over several lines, tabs inside
/// lines, list items starting with a blank line and then code) are read
/// more simply.
String markdownToHtml(String markdown) {
  final lines = markdown
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .split('\n')
      .map(_expandTabs)
      .toList();
  final refs = <String, _Ref>{};
  final blocks = _BlockParser(refs).parse(lines);
  final out = StringBuffer();
  for (final block in blocks) {
    _render(out, block, refs, tight: false);
  }
  return out.toString();
}

/// Tabs at the start of a line, as spaces to the next multiple of 4.
String _expandTabs(String line) {
  if (!line.contains('\t')) return line;
  final out = StringBuffer();
  var column = 0;
  var i = 0;
  for (; i < line.length; i++) {
    final c = line[i];
    if (c == '\t') {
      final spaces = 4 - column % 4;
      out.write(' ' * spaces);
      column += spaces;
    } else if (c == ' ') {
      out.write(' ');
      column++;
    } else {
      break;
    }
  }
  out.write(line.substring(i));
  return out.toString();
}

// ---------------------------------------------------------------------------
// Blocks

sealed class _Block {}

class _Paragraph extends _Block {
  _Paragraph(this.text);
  final String text;
}

class _Heading extends _Block {
  _Heading(this.level, this.text);
  final int level;
  final String text;
}

class _Code extends _Block {
  _Code(this.text);
  final String text;
}

class _Quote extends _Block {
  _Quote(this.children);
  final List<_Block> children;
}

class _ListBlock extends _Block {
  _ListBlock({required this.ordered, required this.start});
  final bool ordered;
  final int start;
  final items = <List<_Block>>[];
  bool tight = true;
}

class _Html extends _Block {
  _Html(this.html);
  final String html;
}

class _Rule extends _Block {}

class _Table extends _Block {
  _Table(this.aligns, this.header, this.rows);
  final List<String?> aligns;
  final List<String> header;
  final List<List<String>> rows;
}

class _Ref {
  _Ref(this.url, this.title);
  final String url;
  final String? title;
}

int _indent(String line) => line.length - line.trimLeft().length;
bool _blank(String line) => line.trim().isEmpty;

final _fenceOpen = RegExp(r'^ {0,3}(`{3,}|~{3,})(.*)$');
final _atx = RegExp(r'^ {0,3}(#{1,6})(?:[ \t]+(.*)|[ \t]*)$');
final _rule = RegExp(r'^ {0,3}([-*_])[ \t]*(?:\1[ \t]*){2,}$');
final _setext = RegExp(r'^ {0,3}(=+|-+)[ \t]*$');
final _listItem = RegExp(r'^( {0,3})([-+*]|(\d{1,9})([.)]))(?:([ \t]+)(.*)|$)');
final _tableDelimiter = RegExp(
  r'^ {0,3}\|?[ \t]*:?-+:?[ \t]*(\|[ \t]*:?-+:?[ \t]*)*\|?[ \t]*$',
);
final _refDefinition = RegExp(
  r'''^ {0,3}\[((?:[^\[\]\\]|\\.){1,999})\]:[ \t]*(<[^<>\n]*>|\S+)(?:[ \t]+("(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'|\((?:[^()\\]|\\.)*\)))?[ \t]*$''',
);

/// Block tags that start an HTML block (CommonMark's kind 6).
const _htmlBlockTags = {
  'address', 'article', 'aside', 'blockquote', 'body', 'caption', //
  'center', 'col', 'colgroup', 'dd', 'details', 'dialog', 'dir', 'div',
  'dl', 'dt', 'fieldset', 'figcaption', 'figure', 'footer', 'form',
  'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'head', 'header', 'hr', 'html',
  'legend', 'li', 'main', 'menu', 'nav', 'ol', 'p', 'section', 'summary',
  'table', 'tbody', 'td', 'tfoot', 'th', 'thead', 'title', 'tr', 'ul',
};

final _htmlBlockStart = RegExp(
  r'^ {0,3}<(/?)([A-Za-z][A-Za-z0-9-]*)(\s|/?>|$)',
);
final _htmlRawStart = RegExp(
  r'^ {0,3}<(script|pre|style|textarea)(\s|>|$)',
  caseSensitive: false,
);

/// A complete tag alone on its line (CommonMark's kind 7).
final _htmlLoneTag = RegExp(
  r'''^ {0,3}(?:<[A-Za-z][A-Za-z0-9-]*(?:\s+[A-Za-z_:][\w.:-]*(?:\s*=\s*(?:[^\s"'=<>`]+|'[^']*'|"[^"]*"))?)*\s*/?>|</[A-Za-z][A-Za-z0-9-]*\s*>)[ \t]*$''',
);

/// Which kind of HTML block [line] starts, if any: 1 (raw), 2 (comment),
/// 6 (block tag) or 7 (a lone tag, which can't interrupt a paragraph).
int? _htmlKind(String line) {
  if (_htmlRawStart.hasMatch(line)) return 1;
  if (RegExp(r'^ {0,3}<!--').hasMatch(line)) return 2;
  final m = _htmlBlockStart.firstMatch(line);
  if (m != null && _htmlBlockTags.contains(m[2]!.toLowerCase())) return 6;
  if (_htmlLoneTag.hasMatch(line)) return 7;
  return null;
}

class _BlockParser {
  _BlockParser(this.refs);

  final Map<String, _Ref> refs;

  /// Whether [line] starts a block that ends a paragraph before it.
  bool _interrupts(String line) {
    if (_indent(line) > 3) return false;
    if (_fenceOpen.hasMatch(line) ||
        _atx.hasMatch(line) ||
        _rule.hasMatch(line) ||
        line.trimLeft().startsWith('>')) {
      return true;
    }
    final kind = _htmlKind(line);
    if (kind != null && kind != 7) return true;
    final item = _listItem.firstMatch(line);
    if (item != null && (item[6] ?? '').trim().isNotEmpty) {
      // A numbered list interrupts text only when it starts at 1.
      return item[3] == null || int.parse(item[3]!) == 1;
    }
    return false;
  }

  List<_Block> parse(List<String> lines) {
    final blocks = <_Block>[];
    var i = 0;
    while (i < lines.length) {
      final line = lines[i];
      if (_blank(line)) {
        i++;
        continue;
      }
      // Indented code.
      if (_indent(line) >= 4) {
        final code = <String>[];
        while (i < lines.length &&
            (_blank(lines[i]) || _indent(lines[i]) >= 4)) {
          code.add(lines[i].length >= 4 ? lines[i].substring(4) : '');
          i++;
        }
        while (code.isNotEmpty && _blank(code.last)) {
          code.removeLast();
        }
        blocks.add(_Code(code.join('\n')));
        continue;
      }
      // Fenced code.
      final fence = _fenceOpen.firstMatch(line);
      if (fence != null && !(fence[1]![0] == '`' && fence[2]!.contains('`'))) {
        final marker = fence[1]!;
        final indent = _indent(line);
        final close = RegExp(
          '^ {0,3}${RegExp.escape(marker[0])}{${marker.length},}[ \\t]*\$',
        );
        final code = <String>[];
        i++;
        while (i < lines.length && !close.hasMatch(lines[i])) {
          final l = lines[i];
          final strip = _indent(l) < indent ? _indent(l) : indent;
          code.add(l.substring(strip));
          i++;
        }
        i++; // The closing fence (or the end).
        blocks.add(_Code(code.join('\n')));
        continue;
      }
      final atx = _atx.firstMatch(line);
      if (atx != null) {
        var text = (atx[2] ?? '').trim();
        text = text.replaceFirst(RegExp(r'(^|[ \t]+)#+[ \t]*$'), '');
        blocks.add(_Heading(atx[1]!.length, text.trim()));
        i++;
        continue;
      }
      if (_rule.hasMatch(line)) {
        blocks.add(_Rule());
        i++;
        continue;
      }
      if (line.trimLeft().startsWith('>')) {
        final inner = <String>[];
        var paragraphOpen = false;
        while (i < lines.length) {
          final l = lines[i];
          if (_indent(l) <= 3 && l.trimLeft().startsWith('>')) {
            var rest = l.trimLeft().substring(1);
            if (rest.startsWith(' ')) rest = rest.substring(1);
            inner.add(_expandTabs(rest));
            paragraphOpen = !_blank(rest) && !_interrupts(rest);
          } else if (paragraphOpen && !_blank(l) && !_interrupts(l)) {
            // A "lazy" line, going on with the quote's paragraph.
            inner.add(l);
          } else {
            break;
          }
          i++;
        }
        blocks.add(_Quote(parse(inner)));
        continue;
      }
      final item = _listItem.firstMatch(line);
      if (item != null) {
        i = _list(lines, i, blocks);
        continue;
      }
      final kind = _htmlKind(line);
      if (kind != null) {
        final html = <String>[];
        if (kind == 1 || kind == 2) {
          final end = kind == 2
              ? RegExp('-->')
              : RegExp(r'</(script|pre|style|textarea)>', caseSensitive: false);
          while (i < lines.length) {
            html.add(lines[i]);
            if (end.hasMatch(lines[i])) {
              i++;
              break;
            }
            i++;
          }
        } else {
          while (i < lines.length && !_blank(lines[i])) {
            html.add(lines[i]);
            i++;
          }
        }
        blocks.add(_Html(html.join('\n')));
        continue;
      }
      // A table: a row, then the line under its header.
      if (line.contains('|') &&
          i + 1 < lines.length &&
          _tableDelimiter.hasMatch(lines[i + 1])) {
        final header = _cells(line);
        final aligns = [
          for (final cell in _cells(lines[i + 1]))
            cell.startsWith(':') && cell.endsWith(':')
                ? 'center'
                : cell.endsWith(':')
                ? 'right'
                : cell.startsWith(':')
                ? 'left'
                : null,
        ];
        if (header.length == aligns.length) {
          i += 2;
          final rows = <List<String>>[];
          while (i < lines.length &&
              !_blank(lines[i]) &&
              !_interrupts(lines[i])) {
            rows.add(_cells(lines[i]));
            i++;
          }
          blocks.add(_Table(aligns, header, rows));
          continue;
        }
      }
      // A paragraph (or link definitions, or a heading underlined with
      // = or -).
      final text = <String>[];
      var heading = 0;
      while (i < lines.length && !_blank(lines[i])) {
        final l = lines[i];
        if (text.isNotEmpty) {
          final underline = _setext.firstMatch(l);
          if (underline != null) {
            heading = underline[1]![0] == '=' ? 1 : 2;
            i++;
            break;
          }
          if (_interrupts(l)) break;
          if (l.contains('|') &&
              i + 1 < lines.length &&
              _tableDelimiter.hasMatch(lines[i + 1]) &&
              _cells(l).length == _cells(lines[i + 1]).length) {
            break;
          }
        }
        text.add(l.trimLeft());
        i++;
      }
      // Link definitions at the paragraph's start.
      while (text.isNotEmpty) {
        final m = _refDefinition.firstMatch(text.first);
        if (m == null) break;
        final label = _normalizeLabel(m[1]!);
        var url = m[2]!;
        if (url.startsWith('<')) url = url.substring(1, url.length - 1);
        final title = m[3];
        refs.putIfAbsent(
          label,
          () => _Ref(
            _unescape(url),
            title == null
                ? null
                : _unescape(title.substring(1, title.length - 1)),
          ),
        );
        text.removeAt(0);
      }
      if (text.isEmpty) continue;
      final joined = text.join('\n').trimRight();
      blocks.add(heading > 0 ? _Heading(heading, joined) : _Paragraph(joined));
    }
    return blocks;
  }

  /// A list starting at [lines]\[start]: its items, as long as they keep
  /// the same kind of marker. Returns the line after it.
  int _list(List<String> lines, int start, List<_Block> blocks) {
    final first = _listItem.firstMatch(lines[start])!;
    final ordered = first[3] != null;
    final marker = ordered ? first[4]! : first[2]!;
    final list = _ListBlock(
      ordered: ordered,
      start: ordered ? int.parse(first[3]!) : 1,
    );
    var i = start;
    var blankBetween = false;
    while (i < lines.length) {
      final m = _listItem.firstMatch(lines[i]);
      if (m == null ||
          _rule.hasMatch(lines[i]) ||
          (m[3] != null) != ordered ||
          (ordered ? m[4] : m[2]) != marker) {
        break;
      }
      if (blankBetween) list.tight = false;
      final markerWidth = m[1]!.length + m[2]!.length;
      final spaces = m[5]?.length ?? 0;
      var content = m[6] ?? '';
      int width;
      if (content.trim().isEmpty) {
        width = markerWidth + 1;
        content = '';
      } else if (spaces >= 5) {
        width = markerWidth + 1;
        content = ' ' * (spaces - 1) + content;
      } else {
        width = markerWidth + spaces;
      }
      final item = <String>[content];
      i++;
      var paragraphOpen = content.isNotEmpty;
      var blankInside = false;
      while (i < lines.length) {
        final l = lines[i];
        if (_blank(l)) {
          // An item that starts empty ends at a blank line.
          if (item.length == 1 && item.first.isEmpty) break;
          item.add('');
          paragraphOpen = false;
          i++;
          continue;
        }
        if (_indent(l) >= width) {
          if (item.last.isEmpty && item.length > 1) blankInside = true;
          item.add(l.substring(width));
          paragraphOpen = !_interrupts(l.substring(width));
        } else if (paragraphOpen && !_interrupts(l) && !_listItem.hasMatch(l)) {
          item.add(l.trimLeft());
        } else {
          break;
        }
        i++;
      }
      // Blank lines at the end belong between the items.
      blankBetween = false;
      while (item.length > 1 && item.last.isEmpty) {
        item.removeLast();
        blankBetween = true;
      }
      if (blankInside) list.tight = false;
      list.items.add(parse(item));
    }
    blocks.add(list);
    return i;
  }
}

/// A table row's cells, split at `|` (not `\|`), without the outer ones.
List<String> _cells(String row) {
  var text = row.trim();
  if (text.startsWith('|')) text = text.substring(1);
  if (text.endsWith('|') && !text.endsWith(r'\|')) {
    text = text.substring(0, text.length - 1);
  }
  final cells = <String>[];
  final cell = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (c == r'\' && i + 1 < text.length && text[i + 1] == '|') {
      cell.write('|');
      i++;
    } else if (c == '|') {
      cells.add(cell.toString().trim());
      cell.clear();
    } else {
      cell.write(c);
    }
  }
  cells.add(cell.toString().trim());
  return cells;
}

String _normalizeLabel(String label) =>
    label.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

final _escapable = RegExp(r'''\\([!-/:-@\[-`{-~])''');

String _unescape(String text) =>
    text.replaceAllMapped(_escapable, (m) => m[1]!);

String _escapeHtml(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

void _render(
  StringBuffer out,
  _Block block,
  Map<String, _Ref> refs, {
  required bool tight,
}) {
  String inline(String text) => _InlineParser(text, refs).parse();
  switch (block) {
    case _Paragraph(:final text):
      out.write(tight ? inline(text) : '<p>${inline(text)}</p>\n');
    case _Heading(:final level, :final text):
      out.write('<h$level>${inline(text)}</h$level>\n');
    case _Code(:final text):
      out.write('<pre><code>${_escapeHtml(text)}</code></pre>\n');
    case _Quote(:final children):
      out.write('<blockquote>\n');
      for (final child in children) {
        _render(out, child, refs, tight: false);
      }
      out.write('</blockquote>\n');
    case _ListBlock(:final ordered, :final start, :final items):
      final tag = ordered ? 'ol' : 'ul';
      out.write(ordered && start != 1 ? '<ol start="$start">\n' : '<$tag>\n');
      for (final item in items) {
        out.write('<li>');
        // A GitHub task list item: "- [ ] text" or "- [x] text".
        var children = item;
        if (item.firstOrNull case _Paragraph(:final text) when !ordered) {
          final task = RegExp(r'^\[([ xX])\](?:[ \t]+|$)').firstMatch(text);
          if (task != null) {
            final checked = task[1] != ' ';
            out.write(
              '<input type="checkbox" disabled${checked ? ' checked' : ''}> ',
            );
            final rest = text.substring(task.end);
            // An empty item still makes a line (an empty checklist item).
            if (rest.isEmpty) out.write('<br>');
            children = [if (rest.isNotEmpty) _Paragraph(rest), ...item.skip(1)];
          }
        }
        for (final (k, child) in children.indexed) {
          // In a tight list the text needs no <p>, but a second
          // paragraph gets a line of its own.
          if (k > 0 && block.tight && child is _Paragraph) out.write('<br>');
          _render(out, child, refs, tight: block.tight);
        }
        out.write('</li>\n');
      }
      out.write('</$tag>\n');
    case _Html(:final html):
      out.write('$html\n');
    case _Rule():
      out.write('<hr>\n');
    case _Table(:final aligns, :final header, :final rows):
      // Lines as GitHub draws them, in the editor's default grey; a
      // column's alignment on the text in its cells.
      String row(List<String> cells, String tag) {
        final out = StringBuffer('<tr>');
        for (var c = 0; c < aligns.length; c++) {
          final align = aligns[c];
          final style = align == null || align == 'left'
              ? ''
              : ' style="text-align: $align"';
          final text = c < cells.length ? inline(cells[c]) : '';
          out.write(
            '<$tag style="border: 1px solid #bfbfbf"><p$style>$text</p></$tag>',
          );
        }
        out.write('</tr>\n');
        return out.toString();
      }

      out.write(
        '<table style="border-collapse: collapse">\n'
        '<thead>\n${row(header, 'th')}</thead>\n',
      );
      if (rows.isNotEmpty) {
        out.write('<tbody>\n');
        for (final r in rows) {
          out.write(row(r, 'td'));
        }
        out.write('</tbody>\n');
      }
      out.write('</table>\n');
  }
}

// ---------------------------------------------------------------------------
// Inline

/// A piece of the inline output: HTML, or a run of `*`, `_` or `~` that
/// may become emphasis.
class _Node {
  _Node(this.html);
  String html;
  _Node? previous;
  _Node? next;

  // As a delimiter run:
  String? char;
  int count = 0;
  int originalCount = 0;
  bool canOpen = false;
  bool canClose = false;

  /// In the list of runs still open to pairing.
  bool active = false;
}

class _Bracket {
  _Bracket(this.node, this.image, this.textStart);
  final _Node node;
  final bool image;

  /// Where the link text starts in the source.
  final int textStart;
  bool active = true;
}

final _punctuationChar = RegExp(
  r'''[!-/:-@\[-`{-~\p{P}\p{S}]''',
  unicode: true,
);
final _asciiPunctuation = RegExp(r'''[!-/:-@\[-`{-~]''');
final _entity = RegExp(
  r'&(#[0-9]{1,7}|#[xX][0-9a-fA-F]{1,6}|[A-Za-z][A-Za-z0-9]{1,31});',
);
final _autolink = RegExp(r'<([A-Za-z][A-Za-z0-9+.-]{1,31}:[^<>\x00-\x20]*)>');
final _emailLink = RegExp(
  r'<([a-zA-Z0-9.!#$%&*+/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*)>',
);
final _inlineHtml = RegExp(
  r'''<(?:[A-Za-z][A-Za-z0-9-]*(?:\s+[A-Za-z_:][\w.:-]*(?:\s*=\s*(?:[^\s"'=<>`]+|'[^']*'|"[^"]*"))?)*\s*/?>|/[A-Za-z][A-Za-z0-9-]*\s*>|!--[\s\S]*?-->)''',
);
final _bareUrl = RegExp(r'(?:https?://|www\.)[^\s<]*');

class _InlineParser {
  _InlineParser(this.source, this.refs);

  final String source;
  final Map<String, _Ref> refs;

  _Node? _first;
  _Node? _last;
  final _brackets = <_Bracket>[];
  final _text = StringBuffer();

  _Node _add(String html) {
    _flushText();
    return _append(_Node(html));
  }

  _Node _append(_Node node) {
    node.previous = _last;
    if (_last == null) {
      _first = node;
    } else {
      _last!.next = node;
    }
    _last = node;
    return node;
  }

  void _flushText() {
    if (_text.isEmpty) return;
    final node = _Node(_text.toString());
    _text.clear();
    _append(node);
  }

  void _addText(String text) => _text.write(_escapeHtml(text));

  String parse() {
    final s = source;
    var i = 0;
    while (i < s.length) {
      final c = s[i];
      switch (c) {
        case r'\':
          if (i + 1 < s.length && s[i + 1] == '\n') {
            _add('<br>');
            i += 2;
            while (i < s.length && s[i] == ' ') {
              i++;
            }
            continue;
          }
          if (i + 1 < s.length && _asciiPunctuation.hasMatch(s[i + 1])) {
            _addText(s[i + 1]);
            i += 2;
            continue;
          }
          _addText(c);
          i++;
        case '`':
          var n = 0;
          while (i + n < s.length && s[i + n] == '`') {
            n++;
          }
          final end = _closingBackticks(s, i + n, n);
          if (end == null) {
            _addText('`' * n);
            i += n;
            continue;
          }
          var code = s.substring(i + n, end).replaceAll('\n', ' ');
          if (code.length >= 2 &&
              code.startsWith(' ') &&
              code.endsWith(' ') &&
              code.trim().isNotEmpty) {
            code = code.substring(1, code.length - 1);
          }
          _add('<code>${_escapeHtml(code)}</code>');
          i = end + n;
        case '*' || '_' || '~':
          var n = 0;
          while (i + n < s.length && s[i + n] == c) {
            n++;
          }
          final before = i > 0 ? s[i - 1] : null;
          final after = i + n < s.length ? s[i + n] : null;
          bool space(String? x) => x == null || x.trim().isEmpty;
          bool punct(String? x) => x != null && _punctuationChar.hasMatch(x);
          final leftFlanking =
              !space(after) &&
              (!punct(after) || space(before) || punct(before));
          final rightFlanking =
              !space(before) &&
              (!punct(before) || space(after) || punct(after));
          var canOpen = leftFlanking;
          var canClose = rightFlanking;
          if (c == '_') {
            canOpen = leftFlanking && (!rightFlanking || punct(before));
            canClose = rightFlanking && (!leftFlanking || punct(after));
          }
          if (c == '~' && n > 2) {
            // Not strikethrough: plain tildes.
            _addText('~' * n);
            i += n;
            continue;
          }
          final node = _add(c * n)
            ..char = c
            ..count = n
            ..originalCount = n
            ..canOpen = canOpen
            ..canClose = canClose
            ..active = canOpen || canClose;
          node.html = c * n;
          i += n;
        case '!' when i + 1 < s.length && s[i + 1] == '[':
          _brackets.add(_Bracket(_add('!['), true, i + 2));
          i += 2;
        case '[':
          _brackets.add(_Bracket(_add('['), false, i + 1));
          i++;
        case ']':
          i = _closeBracket(i);
        case '<':
          final auto = _autolink.matchAsPrefix(s, i);
          if (auto != null) {
            final url = auto[1]!;
            _add('<a href="${_escapeHtml(url)}">${_escapeHtml(url)}</a>');
            i = auto.end;
            continue;
          }
          final email = _emailLink.matchAsPrefix(s, i);
          if (email != null) {
            final address = email[1]!;
            _add(
              '<a href="mailto:${_escapeHtml(address)}">'
              '${_escapeHtml(address)}</a>',
            );
            i = email.end;
            continue;
          }
          final html = _inlineHtml.matchAsPrefix(s, i);
          if (html != null) {
            _add(html[0]!);
            i = html.end;
            continue;
          }
          _addText(c);
          i++;
        case '&':
          final entity = _entity.matchAsPrefix(s, i);
          if (entity != null) {
            _text.write(entity[0]);
            i = entity.end;
            continue;
          }
          _addText(c);
          i++;
        case '\n':
          // Two spaces at the line's end make a line break.
          final hard = i >= 2 && s[i - 1] == ' ' && s[i - 2] == ' ';
          final pending = _text.toString().trimRight();
          _text.clear();
          _text.write(pending);
          if (hard) {
            _add('<br>');
          } else {
            _text.write('\n');
          }
          i++;
          while (i < s.length && s[i] == ' ') {
            i++;
          }
        default:
          // A bare web address, at a word's start.
          if ((c == 'h' || c == 'w') &&
              (i == 0 || RegExp(r'[\s(*_~]').hasMatch(s[i - 1]))) {
            final url = _bareUrl.matchAsPrefix(s, i);
            if (url != null) {
              var text = url[0]!;
              text = _trimUrl(text);
              if (text.length > (text.startsWith('www.') ? 4 : 8) &&
                  text.contains('.')) {
                final href = text.startsWith('www.') ? 'http://$text' : text;
                _add('<a href="${_escapeHtml(href)}">${_escapeHtml(text)}</a>');
                i += text.length;
                continue;
              }
            }
          }
          _addText(c);
          i++;
      }
    }
    _flushText();
    _processEmphasis(null);
    final out = StringBuffer();
    for (var node = _first; node != null; node = node.next) {
      out.write(node.html);
    }
    return out.toString().trimRight();
  }

  /// The end of a bare address: without trailing punctuation, or a `)`
  /// that has no `(` in it.
  static String _trimUrl(String url) {
    var text = url;
    while (text.isNotEmpty) {
      final last = text[text.length - 1];
      if ('?!.,:*_~\'"'.contains(last)) {
        text = text.substring(0, text.length - 1);
      } else if (last == ')' &&
          ')'.allMatches(text).length > '('.allMatches(text).length) {
        text = text.substring(0, text.length - 1);
      } else {
        break;
      }
    }
    return text;
  }

  static int? _closingBackticks(String s, int from, int n) {
    var i = from;
    while (i < s.length) {
      if (s[i] == '`') {
        var m = 0;
        while (i + m < s.length && s[i + m] == '`') {
          m++;
        }
        if (m == n) return i;
        i += m;
      } else {
        i++;
      }
    }
    return null;
  }

  /// At a `]`: a link or picture if its opening bracket and an address
  /// (inline, or a reference) are there. Returns where to go on.
  int _closeBracket(int at) {
    if (_brackets.isEmpty) {
      _addText(']');
      return at + 1;
    }
    final opener = _brackets.removeLast();
    if (!opener.active) {
      _addText(']');
      return at + 1;
    }
    final label = source.substring(opener.textStart, at);
    var end = at + 1;
    String? url;
    String? title;
    final inline = _linkTarget(at + 1);
    if (inline != null) {
      (url, title, end) = inline;
    } else {
      // [text][label], [text][] or [text].
      var key = label;
      final full = RegExp(
        r'\[((?:[^\[\]\\]|\\.){0,999})\]',
      ).matchAsPrefix(source, at + 1);
      if (full != null) {
        if (full[1]!.trim().isNotEmpty) key = full[1]!;
        end = full.end;
      }
      final ref = refs[_normalizeLabel(key)];
      if (ref != null) {
        url = ref.url;
        title = ref.title;
      } else {
        end = at + 1;
      }
    }
    if (url == null) {
      _addText(']');
      return at + 1;
    }
    _flushText();
    // What is inside the brackets: emphasis in it first; what is left
    // there can't pair with anything outside.
    _processEmphasis(opener.node);
    for (var n = opener.node.next; n != null; n = n.next) {
      n.active = false;
    }
    final titleAttribute = title == null
        ? ''
        : ' title="${_escapeHtml(title)}"';
    if (opener.image) {
      final alt = StringBuffer();
      for (var node = opener.node.next; node != null; node = node.next) {
        alt.write(node.html);
      }
      final plain = alt.toString().replaceAll(RegExp('<[^>]*>'), '');
      opener.node
        ..html = '<img src="${_escapeHtml(url)}" alt="$plain"$titleAttribute>'
        ..next = null;
      _last = opener.node;
    } else {
      opener.node.html = '<a href="${_escapeHtml(url)}"$titleAttribute>';
      _add('</a>');
      // No links inside links.
      for (final b in _brackets) {
        if (!b.image) b.active = false;
      }
    }
    return end;
  }

  /// `(address "title")` right after a `]`: the address, title and where
  /// it ends.
  (String, String?, int)? _linkTarget(int at) {
    final s = source;
    if (at >= s.length || s[at] != '(') return null;
    var i = at + 1;
    int skipSpace(int i) {
      while (i < s.length && (s[i] == ' ' || s[i] == '\n' || s[i] == '\t')) {
        i++;
      }
      return i;
    }

    i = skipSpace(i);
    String url;
    if (i < s.length && s[i] == '<') {
      final close = s.indexOf('>', i);
      if (close < 0) return null;
      final inner = s.substring(i + 1, close);
      if (inner.contains('\n') || inner.contains('<')) return null;
      url = inner;
      i = close + 1;
    } else {
      final start = i;
      var depth = 0;
      while (i < s.length) {
        final c = s[i];
        if (c == r'\' && i + 1 < s.length) {
          i += 2;
          continue;
        }
        if (c.trim().isEmpty) break;
        if (c == '(') depth++;
        if (c == ')') {
          if (depth == 0) break;
          depth--;
        }
        i++;
      }
      url = s.substring(start, i);
    }
    final afterUrl = i;
    i = skipSpace(i);
    String? title;
    if (i < s.length && i > afterUrl && '"\'('.contains(s[i])) {
      final open = s[i];
      final close = open == '(' ? ')' : open;
      var j = i + 1;
      while (j < s.length && s[j] != close) {
        if (s[j] == r'\') j++;
        j++;
      }
      if (j >= s.length) return null;
      title = _unescape(s.substring(i + 1, j));
      i = skipSpace(j + 1);
    }
    if (i >= s.length || s[i] != ')') return null;
    return (_unescape(url), title, i + 1);
  }

  /// Pairs the `*`, `_` and `~` runs after [bottom] (or all) into
  /// emphasis, strong emphasis and strikethrough, by CommonMark's rules.
  void _processEmphasis(_Node? bottom) {
    var closer = bottom == null ? _first : bottom.next;
    while (closer != null) {
      if (!(closer.active && closer.canClose && closer.char != null)) {
        closer = closer.next;
        continue;
      }
      // Look back for an opener of the same character.
      _Node? opener = closer.previous;
      var found = false;
      while (opener != null && opener != bottom) {
        if (opener.active &&
            opener.canOpen &&
            opener.char == closer.char &&
            opener.count > 0) {
          final tilde = closer.char == '~';
          final oddMatch =
              !tilde &&
              (opener.canClose || closer.canOpen) &&
              (opener.originalCount + closer.originalCount) % 3 == 0 &&
              !(opener.originalCount % 3 == 0 && closer.originalCount % 3 == 0);
          final sameTildes = !tilde || opener.count == closer.count;
          if (!oddMatch && sameTildes) {
            found = true;
            break;
          }
        }
        opener = opener.previous;
      }
      if (!found || opener == null) {
        if (!closer.canOpen) closer.active = false;
        closer = closer.next;
        continue;
      }
      final use = closer.char == '~'
          ? closer.count
          : (closer.count >= 2 && opener.count >= 2 ? 2 : 1);
      final tag = closer.char == '~'
          ? 'del'
          : use == 2
          ? 'strong'
          : 'em';
      opener.count -= use;
      closer.count -= use;
      opener.html = opener.char! * opener.count;
      closer.html = closer.char! * closer.count;
      // Runs between them can't pair any more.
      for (var n = opener.next; n != null && n != closer; n = n.next) {
        n.active = false;
      }
      _insertAfter(opener, _Node('<$tag>'));
      _insertBefore(closer, _Node('</$tag>'));
      if (opener.count == 0) opener.active = false;
      if (closer.count == 0) {
        closer.active = false;
        closer = closer.next;
      }
    }
  }

  void _insertAfter(_Node node, _Node added) {
    added.previous = node;
    added.next = node.next;
    node.next?.previous = added;
    node.next = added;
    if (_last == node) _last = added;
  }

  void _insertBefore(_Node node, _Node added) {
    added.next = node;
    added.previous = node.previous;
    node.previous?.next = added;
    node.previous = added;
    if (_first == node) _first = added;
  }
}
