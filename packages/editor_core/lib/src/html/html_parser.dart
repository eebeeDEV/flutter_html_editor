import 'dart:math' as math;

import '../block.dart';
import '../document.dart';
import '../inline_text.dart';
import 'entities.dart';
import 'sanitize.dart';

/// Parses HTML into a [Document], keeping only what the editor supports.
///
/// This is also the sanitizer: the result can only contain paragraphs and
/// the marks the model knows, so scripts, event handlers, styles, iframes and
/// unknown tags cannot survive. Links keep only targets that pass
/// [sanitizeHref].
///
/// Understood:
/// - block tags (`p`, `div`, `h1`–`h6`, `li`, `blockquote`, `pre`, `tr`, …)
///   start new paragraphs; `<br>` splits a paragraph. (Headings and lists
///   become plain paragraphs until the model supports them.)
/// - `b`/`strong`, `i`/`em`, `u`/`ins`, `s`/`strike`/`del`,
///   `code`/`kbd`/`samp`/`tt`, `a href`
/// - inline `style` with `font-weight`, `font-style` and `text-decoration`,
///   which is how Google Docs and Word format pasted HTML (including
///   `font-weight: normal` to cancel an outer `<b>`). Bold and italic in
///   the `font` shorthand count too.
/// - simple class rules (`.c` or `tag.c`) from `<style>` blocks, applied
///   before the element's own `style`: how macOS and iOS write formatted
///   text (converted from RTF) as HTML.
/// - whitespace collapsing as browsers do, except inside `<pre>`.
///
/// Dropped with their content: `script`, `style`, `head`, `template`,
/// `iframe`, `svg`, ... Unknown tags are dropped but their text is kept.
/// `img` becomes an image block (splitting the paragraph around it) if its
/// `src` passes [sanitizeImageSrc]; its `alt`, pixel width (`width`
/// attribute or style) and alignment (auto margins, `float`, `align`, or
/// the surrounding `text-align`) are kept.
///
/// `table` becomes a table block: `tr` rows of `td`/`th` cells, the first
/// row a header row if it is in `thead` or all `th`. Cells hold formatted
/// text; paragraphs, list items and `<br>` inside a cell become line breaks
/// in it, and images and nested tables inside cells are reduced to their
/// text. A `colspan` cell is followed by empty cells to keep the columns
/// aligned; short rows are padded. A `caption` becomes a paragraph before
/// the table.
Document parseHtml(String html, {String Function()? newId}) {
  var next = 0;
  final ids = newId ?? () => 'h${next++}';
  final builder = _DocumentBuilder(ids, _classStyles(html));
  for (final token in _tokenize(html)) {
    builder.add(token);
  }
  return builder.finish();
}

/// The declarations of `<style>` rules whose selector is a single class,
/// with or without a tag (`.c`, `p.c`), by selector. Other rules are
/// ignored: pasted HTML only needs what was set per element.
Map<String, String> _classStyles(String html) {
  final rules = <String, String>{};
  final styles = RegExp(
    r'<style\b[^>]*>(.*?)</style\s*>',
    caseSensitive: false,
    dotAll: true,
  );
  final rule = RegExp(r'([^{}]+)\{([^{}]*)\}');
  final selector = RegExp(r'^[a-z0-9]*\.[\w-]+$');
  for (final style in styles.allMatches(html)) {
    final css = style
        .group(1)!
        .replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '');
    for (final match in rule.allMatches(css)) {
      for (final name in match.group(1)!.split(',')) {
        final key = name.trim().toLowerCase();
        if (!selector.hasMatch(key)) continue;
        final previous = rules[key];
        rules[key] = previous == null
            ? match.group(2)!
            : '$previous;${match.group(2)!}';
      }
    }
  }
  return rules;
}

// -----------------------------------------------------------------------------
// Tokenizer

sealed class _Token {}

final class _StartTag extends _Token {
  _StartTag(this.name, this.attributes, {required this.selfClosing});
  final String name;
  final Map<String, String> attributes;
  final bool selfClosing;
}

final class _EndTag extends _Token {
  _EndTag(this.name);
  final String name;
}

final class _Text extends _Token {
  _Text(this.text);
  final String text;
}

/// Elements whose content is raw text (not HTML) and that we drop.
const _rawTextElements = {
  'script',
  'style',
  'textarea',
  'title',
  'xmp',
  'iframe',
  'noembed',
  'noframes',
  'noscript',
};

final _tagNameChar = RegExp(r'[a-zA-Z0-9:-]');
final _letter = RegExp(r'[a-zA-Z]');
final _space = RegExp(r'[\s/]');

Iterable<_Token> _tokenize(String s) sync* {
  final n = s.length;
  var i = 0;
  while (i < n) {
    final lt = s.indexOf('<', i);
    if (lt == -1) {
      yield _Text(decodeEntities(s.substring(i)));
      return;
    }
    if (lt > i) yield _Text(decodeEntities(s.substring(i, lt)));
    i = lt;

    // Comments, doctype, processing instructions.
    if (s.startsWith('<!--', i)) {
      final end = s.indexOf('-->', i + 4);
      i = end == -1 ? n : end + 3;
      continue;
    }
    if (s.startsWith('<!', i) || s.startsWith('<?', i)) {
      final end = s.indexOf('>', i);
      i = end == -1 ? n : end + 1;
      continue;
    }

    final isEnd = i + 1 < n && s[i + 1] == '/';
    final nameStart = i + (isEnd ? 2 : 1);
    if (nameStart >= n || !_letter.hasMatch(s[nameStart])) {
      yield _Text('<');
      i++;
      continue;
    }
    var j = nameStart;
    while (j < n && _tagNameChar.hasMatch(s[j])) {
      j++;
    }
    final name = s.substring(nameStart, j).toLowerCase();

    if (isEnd) {
      final end = s.indexOf('>', j);
      i = end == -1 ? n : end + 1;
      yield _EndTag(name);
      continue;
    }

    // Attributes.
    final attributes = <String, String>{};
    var selfClosing = false;
    while (j < n) {
      while (j < n && _space.hasMatch(s[j])) {
        if (s[j] == '/' && j + 1 < n && s[j + 1] == '>') selfClosing = true;
        j++;
      }
      if (j >= n || s[j] == '>') break;
      final attrStart = j;
      while (j < n && !RegExp(r'[\s/>=]').hasMatch(s[j])) {
        j++;
      }
      final attrName = s.substring(attrStart, j).toLowerCase();
      while (j < n && RegExp(r'\s').hasMatch(s[j])) {
        j++;
      }
      var value = '';
      if (j < n && s[j] == '=') {
        j++;
        while (j < n && RegExp(r'\s').hasMatch(s[j])) {
          j++;
        }
        if (j < n && (s[j] == '"' || s[j] == "'")) {
          final quote = s[j];
          final end = s.indexOf(quote, j + 1);
          final stop = end == -1 ? n : end;
          value = s.substring(j + 1, stop);
          j = end == -1 ? n : end + 1;
        } else {
          final valueStart = j;
          while (j < n && !RegExp(r'[\s>]').hasMatch(s[j])) {
            j++;
          }
          value = s.substring(valueStart, j);
        }
      }
      if (attrName.isNotEmpty) {
        attributes.putIfAbsent(attrName, () => decodeEntities(value));
      }
    }
    i = j < n ? j + 1 : n;

    if (_rawTextElements.contains(name)) {
      // Skip everything up to the matching end tag.
      final close = s.toLowerCase().indexOf('</$name', i);
      if (close == -1) return;
      final end = s.indexOf('>', close);
      i = end == -1 ? n : end + 1;
      continue;
    }
    yield _StartTag(name, attributes, selfClosing: selfClosing);
  }
}

// -----------------------------------------------------------------------------
// Tree building

const _blockElements = {
  'address',
  'article',
  'aside',
  'blockquote',
  'body',
  'caption',
  'dd',
  'details',
  'div',
  'dl',
  'dt',
  'fieldset',
  'figcaption',
  'figure',
  'footer',
  'form',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'header',
  'hr',
  'html',
  'li',
  'main',
  'nav',
  'ol',
  'p',
  'pre',
  'section',
  'summary',
  'table',
  'tbody',
  'td',
  'tfoot',
  'th',
  'thead',
  'tr',
  'ul',
};

/// Dropped together with everything inside them.
const _droppedElements = {
  'head',
  'template',
  'svg',
  'math',
  'object',
  'select',
  'button',
  'canvas',
  'audio',
  'video',
  'map',
  'datalist',
};

const _containerElements = {
  'figcaption',
  'ul',
  'ol',
  'li',
  'blockquote',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'pre',
};

const _voidElements = {
  'area',
  'base',
  'br',
  'col',
  'embed',
  'hr',
  'img',
  'input',
  'link',
  'meta',
  'source',
  'track',
  'wbr',
};

/// One open inline element and how it changes the marks.
class _InlineFrame {
  _InlineFrame(this.tag, {this.add = const {}, this.remove = const {}});
  final String tag;
  final Set<Mark> add;
  final Set<MarkType> remove;
}

/// A table being read.
class _TableBuild {
  /// Each row's cells as written, with their `rowspan` and `colspan`.
  final List<List<(TableBlockCell, int rowSpan, int columnSpan)>> rows = [];

  /// Per row: whether it is a header row (in `thead`, or all `th`).
  final List<bool> headerRows = [];
  List<(TableBlockCell, int, int)>? row;
  bool rowAllHeaders = true;
  bool inHead = false;

  /// Blocks of the open cell; null between cells.
  List<Block>? cellBlocks;
  bool cellIsHeader = false;
  int cellColspan = 1;
  int cellRowspan = 1;
  int? cellBackground;

  /// The open row's background, for its cells that have none of their own.
  int? rowBackground;

  /// The open cell's vertical alignment, and its row's (for cells that
  /// set none), as in `<tr valign="top">`.
  CellVerticalAlign? cellVerticalAlign;
  CellVerticalAlign? rowVerticalAlign;

  /// Lines from the table's own style or `border` attribute, and from the
  /// first cell that says anything about its lines (cells win: with
  /// collapsed borders they draw the lines between cells).
  (double, int)? tableBorder;
  (double, int)? cellBorder;

  /// The table's `border-radius`, in pixels.
  double cornerRadius = 0;

  /// The table's `cellpadding` attribute, and the first cell's own
  /// padding (which wins), in pixels.
  double? tablePadding;
  double? cellPadding;

  /// How many containers (lists, quotes, ...) were open when the cell
  /// started: those outside the table don't format the cell's text.
  int cellContainerBase = 0;

  /// The table's `width`, and the column widths from `<col>` elements and
  /// from the first row's cells, as written (`120`, `120px`, `25%`).
  String? width;
  final List<String?> colWidths = [];
  final List<String?> firstRowWidths = [];

  /// Column widths in pixels for [columns] columns, or null when the HTML
  /// gives none. Percentages count only when the table's width is in
  /// pixels; columns without a width share what is left of the table (or
  /// get the others' average width).
  List<double>? columnWidths(int columns) {
    final tableWidth = _length(width, null);
    final raw = colWidths.isNotEmpty ? colWidths : firstRowWidths;
    final widths = [
      for (var c = 0; c < columns; c++)
        _length(c < raw.length ? raw[c] : null, tableWidth),
    ];
    final known = widths.nonNulls.toList();
    if (known.isEmpty) {
      return tableWidth == null
          ? null
          : List.filled(columns, _clampWidth(tableWidth / columns));
    }
    final missing = columns - known.length;
    final sum = known.fold<double>(0, (a, b) => a + b);
    final share = missing == 0
        ? 0.0
        : tableWidth != null && tableWidth > sum
        ? (tableWidth - sum) / missing
        : sum / known.length;
    return [for (final w in widths) _clampWidth(w ?? share)];
  }

  static double _clampWidth(double width) =>
      width.clamp(TableBlock.minColumnWidth, 4000).toDouble();

  /// A length in pixels: `120` or `120px`, or a percentage of [of].
  static double? _length(String? value, double? of) {
    final match = RegExp(
      r'^\s*(\d+(?:\.\d+)?)\s*(px|%)?\s*$',
    ).firstMatch(value ?? '');
    if (match == null) return null;
    final number = double.parse(match[1]!);
    if (match[2] == '%') return of == null ? null : of * number / 100;
    return number > 0 ? number : null;
  }
}

/// Largest table read from HTML; bigger ones are cut.
const _maxTableRows = 1000;
const _maxTableColumns = 50;

class _DocumentBuilder {
  _DocumentBuilder(this._newId, this._classStyles);

  /// Rules from `<style>` blocks, by `.class` or `tag.class`.
  final Map<String, String> _classStyles;

  /// An element's style: its classes' rules, then its own `style`.
  String? _style(String tag, Map<String, String> attributes) {
    final own = attributes['style'];
    final classes = attributes['class'];
    if (_classStyles.isEmpty || classes == null) return own;
    final parts = [
      for (final name in classes.toLowerCase().split(RegExp(r'\s+')))
        if (name.isNotEmpty) ...[
          ?_classStyles['.$name'],
          ?_classStyles['$tag.$name'],
        ],
      ?own,
    ];
    return parts.isEmpty ? null : parts.join(';');
  }

  /// Open tables (the innermost last); tables inside a cell only count in
  /// [_nestedTables].
  final List<_TableBuild> _tables = [];
  int _nestedTables = 0;

  bool get _inCell => _tables.isNotEmpty && _tables.last.cellBlocks != null;

  /// Where finished blocks go: the open table cell, or the document.
  List<Block> get _out => _inCell ? _tables.last.cellBlocks! : _blocks;

  final String Function() _newId;
  final List<Block> _blocks = [];
  final List<TextRun> _runs = [];
  final List<_InlineFrame> _inline = [];
  int _preDepth = 0;
  bool _atPreStart = false;

  /// Open elements that decide a block's format: ul, ol, li, blockquote,
  /// h1–h6, pre.
  final List<String> _containers = [];

  /// For each of [_containers]: whether a `<ul>` is a checklist, or a
  /// `<li>` a checklist item, and if known whether it is ticked (else
  /// null). Null for other containers and plain lists and items.
  final List<({bool? checked})?> _checks = [];
  String? _skipping;
  int _skipDepth = 0;

  /// Open block elements with their `text-align` (or `align`) and `dir`
  /// (or `direction`), if any; a picture inside a centered paragraph is
  /// centered.
  final List<(String, BlockAlignment?, BlockDirection?)> _alignments = [];

  /// The innermost open `text-align`, if any.
  BlockAlignment? get _alignment =>
      _alignments.reversed.map((a) => a.$2).nonNulls.firstOrNull;

  /// The innermost open `dir`, if any.
  BlockDirection? get _direction =>
      _alignments.reversed.map((a) => a.$3).nonNulls.firstOrNull;

  void _image(Map<String, String> attributes) {
    final src = sanitizeImageSrc(attributes['src'] ?? '');
    if (src == null) return;
    _breakBlock();
    final style = _styleMap(attributes['style']);
    _out.add(
      ImageBlock(
        id: _newId(),
        src: src,
        alt: (attributes['alt'] ?? '').replaceAll(RegExp(r'\s+'), ' ').trim(),
        width: _imageWidth(attributes['width'] ?? style['width']),
        align:
            _imageAlign(attributes, style) ??
            _figureFloats.lastOrNull ??
            switch (_alignment) {
              BlockAlignment.center => ImageAlign.center,
              BlockAlignment.right => ImageAlign.right,
              _ => ImageAlign.left,
            },
      ),
    );
  }

  /// A width in pixels (`320`, `320px`), between 16 and 4000; percentages
  /// and other units are ignored.
  static double? _imageWidth(String? value) {
    final match = RegExp(
      r'^\s*(\d+(?:\.\d+)?)\s*(px)?\s*$',
    ).firstMatch(value ?? '');
    if (match == null) return null;
    final width = double.parse(match[1]!);
    return width < 16 || width > 4000 ? null : width;
  }

  static ImageAlign? _imageAlign(
    Map<String, String> attributes,
    Map<String, String> style,
  ) {
    // Left and right margins from `margin` (1–4 values, like CSS), then
    // `margin-left` / `margin-right` on top.
    final parts = (style['margin'] ?? '').split(RegExp(r'\s+'))
      ..removeWhere((p) => p.isEmpty);
    var left = switch (parts.length) {
      0 => '',
      1 => parts[0],
      2 || 3 => parts[1],
      _ => parts[3],
    };
    var right = switch (parts.length) {
      0 => '',
      1 => parts[0],
      _ => parts[1],
    };
    left = style['margin-left'] ?? left;
    right = style['margin-right'] ?? right;
    if (left == 'auto' && right == 'auto') return ImageAlign.center;
    if (left == 'auto') return ImageAlign.right;
    if (_float(style) case final float?) return float;
    // The old `align` attribute floats too.
    return switch (attributes['align']?.trim().toLowerCase()) {
      'left' => ImageAlign.floatLeft,
      'right' => ImageAlign.floatRight,
      'middle' || 'center' => ImageAlign.center,
      _ => null,
    };
  }

  /// `text-align` (or the old `align` attribute) of a block element.
  BlockAlignment? _textAlign(String tag, Map<String, String> attributes) {
    final value =
        (_styleMap(_style(tag, attributes))['text-align'] ??
                attributes['align'])
            ?.trim()
            .toLowerCase();
    return switch (value) {
      'start' => BlockAlignment.start,
      'left' => BlockAlignment.left,
      'center' || 'middle' => BlockAlignment.center,
      'right' || 'end' => BlockAlignment.right,
      'justify' => BlockAlignment.justify,
      _ => null,
    };
  }

  /// The `dir` attribute (or CSS `direction`) of a block element.
  BlockDirection? _dir(String tag, Map<String, String> attributes) {
    final value =
        (attributes['dir'] ?? _styleMap(_style(tag, attributes))['direction'])
            ?.trim()
            .toLowerCase();
    return switch (value) {
      'rtl' => BlockDirection.rtl,
      'ltr' => BlockDirection.ltr,
      'auto' => BlockDirection.auto,
      _ => null,
    };
  }

  /// A `style` attribute as property → value (lower-case, trimmed).
  static Map<String, String> _styleMap(String? style) => {
    for (final declaration in (style ?? '').split(';'))
      if (declaration.indexOf(':') case final colon when colon > 0)
        declaration.substring(0, colon).trim().toLowerCase(): declaration
            .substring(colon + 1)
            .trim()
            .toLowerCase(),
  };

  void add(_Token token) {
    final skipping = _skipping;
    if (skipping != null) {
      if (token is _StartTag && token.name == skipping && !token.selfClosing) {
        _skipDepth++;
      } else if (token is _EndTag && token.name == skipping) {
        if (--_skipDepth == 0) _skipping = null;
      }
      return;
    }
    switch (token) {
      case _Text(:final text):
        _text(text);
      case _StartTag():
        _start(token);
      case _EndTag(:final name):
        _end(name);
    }
  }

  /// `float: left/right` in [style], as an image alignment.
  static ImageAlign? _float(Map<String, String> style) =>
      switch (style['float']) {
        'left' => ImageAlign.floatLeft,
        'right' => ImageAlign.floatRight,
        _ => null,
      };

  /// For each open `<figure>`, how it floats (null: not at all); its
  /// picture floats the same way.
  final _figureFloats = <ImageAlign?>[];

  void _start(_StartTag tag) {
    final name = tag.name;
    if (name == 'figure' && !tag.selfClosing) {
      _figureFloats.add(_float(_styleMap(tag.attributes['style'])));
    }
    if (_droppedElements.contains(name)) {
      if (!tag.selfClosing) {
        _skipping = name;
        _skipDepth = 1;
      }
      return;
    }
    if (name == 'br') {
      _breakBlock(force: true);
      return;
    }
    if (name == 'img') {
      _image(tag.attributes);
      return;
    }
    if (name == 'hr') {
      _breakBlock();
      _out.add(DividerBlock(id: _newId()));
      return;
    }
    if (name == 'input') {
      _checkbox(tag.attributes);
      return;
    }
    if (_tableStart(name, tag)) return;
    if (_blockElements.contains(name)) {
      _breakBlock();
      if (!_voidElements.contains(name) && !tag.selfClosing) {
        _alignments.add((
          name,
          _textAlign(name, tag.attributes),
          _dir(name, tag.attributes),
        ));
      }
      if (_containerElements.contains(name)) {
        _containers.add(name);
        _checks.add(_checkOf(name, tag.attributes));
      }
      if (name == 'pre') {
        _preDepth++;
        _atPreStart = true;
      }
      final styled = _styleFrame(name, _style(name, tag.attributes));
      if (styled != null && !_voidElements.contains(name)) _inline.add(styled);
      return;
    }
    if (_voidElements.contains(name) || tag.selfClosing) return;
    _inline.add(_inlineFrame(name, tag.attributes) ?? _InlineFrame(name));
  }

  void _end(String name) {
    if (name == 'figure' && _figureFloats.isNotEmpty) {
      _figureFloats.removeLast();
    }
    if (_tableEnd(name)) return;
    if (_blockElements.contains(name)) {
      _breakBlock();
      final aligned = _alignments.lastIndexWhere((a) => a.$1 == name);
      if (aligned != -1) _alignments.removeRange(aligned, _alignments.length);
      if (name == 'pre' && _preDepth > 0) _preDepth--;
      final open = _containers.lastIndexOf(name);
      if (open != -1) {
        _containers.removeRange(open, _containers.length);
        _checks.removeRange(open, _checks.length);
      }
    }
    final index = _inline.lastIndexWhere((f) => f.tag == name);
    if (index != -1) _inline.removeRange(index, _inline.length);
  }

  _InlineFrame? _inlineFrame(String name, Map<String, String> attributes) {
    final add = <Mark>{};
    switch (name) {
      case 'b' || 'strong':
        add.add(Mark.bold);
      case 'i' || 'em':
        add.add(Mark.italic);
      case 'u' || 'ins':
        add.add(Mark.underline);
      case 's' || 'strike' || 'del':
        add.add(Mark.strikethrough);
      case 'code' || 'kbd' || 'samp' || 'tt':
        add.add(Mark.code);
      case 'sup':
        add.add(Mark.superscript);
      case 'sub':
        add.add(Mark.subscript);
      case 'a':
        final href = sanitizeHref(attributes['href'] ?? '');
        if (href != null) add.add(Mark.link(href));
      case 'font':
        final family = sanitizeFontFamily(
          (attributes['face'] ?? '').split(',').first,
        );
        if (family != null) add.add(Mark.fontFamily(family));
        final color = parseCssColor(attributes['color'] ?? '');
        if (color != null && color != 0x000000) add.add(Mark.textColor(color));
      case 'mark':
        add.add(const Mark.highlight(0xFFFF00));
    }
    final styled = _styleFrame(name, _style(name, attributes));
    if (styled == null) {
      return add.isEmpty ? null : _InlineFrame(name, add: add);
    }
    return _InlineFrame(
      name,
      // Style wins over the tag: <b style="font-weight:normal"> is not bold.
      add: {
        ...add.where((m) => !styled.remove.contains(m.type)),
        ...styled.add,
      },
      remove: styled.remove,
    );
  }

  /// A table cell's or row's background colour: from its style (or class
  /// rules), else its `bgcolor`. White counts as none, as on the page.
  int? _background(String tag, Map<String, String> attributes) {
    final style = _styleMap(_style(tag, attributes));
    final css = style['background-color'] ?? style['background'];
    final color =
        (css == null ? null : _firstColor(css)) ??
        parseCssColor(attributes['bgcolor'] ?? '');
    return color == 0xFFFFFF ? null : color;
  }

  /// A table's or cell's lines, as (width in pixels, 0xRRGGBB): from its
  /// style's `border` (or `border-width`, `-style`, `-color`), else, for
  /// a table, its `border` and `bordercolor` attributes. Null when it says
  /// nothing about lines; width 0 for `none`.
  (double, int)? _border(
    String tag,
    Map<String, String> attributes, {
    bool isTable = false,
  }) {
    final style = _styleMap(_style(tag, attributes));
    double? width;
    int? color;
    var none = false;
    var styled = false;
    void read(String value) {
      for (final word
          in value
              // rgb(1, 2, 3) stays one word.
              .replaceAllMapped(
                RegExp(r'\([^)]*\)'),
                (m) => m[0]!.replaceAll(' ', ''),
              )
              .split(RegExp(r'\s+'))) {
        if (word.isEmpty) continue;
        if (word == 'none' || word == 'hidden') {
          none = true;
        } else if (_borderStyles.contains(word)) {
          styled = true;
        } else if (_borderWidth(word) case final w?) {
          width = w;
        } else if (_borderColor(word) case final c?) {
          color = c;
        }
      }
    }

    // A cell of a rounded table may only draw its right and bottom lines
    // (the table's top and left ones being its neighbours').
    final shorthand =
        style['border'] ??
        (style.containsKey('border-bottom') ? style['border-right'] : null);
    if (shorthand != null) read(shorthand);
    if (style['border-style'] case final s?) read(s);
    if (style['border-width'] case final w?) {
      width = _borderWidth(w.split(RegExp(r'\s+')).first) ?? width;
    }
    if (style['border-color'] case final c?) {
      // One colour, or the first of the four sides'.
      color = _borderColor(c) ?? _firstColor(c) ?? color;
    }
    if (shorthand != null ||
        style.containsKey('border-style') ||
        style.containsKey('border-width')) {
      if (none) return (0, color ?? TableBlock.defaultBorderColor);
      // A style without a width is medium (3px), as in browsers; a width
      // without a style draws nothing.
      if (!styled) return (0, color ?? TableBlock.defaultBorderColor);
      return (width ?? 3, color ?? 0x000000);
    }
    if (!isTable) return null;
    final attribute = attributes['border']?.trim();
    if (attribute == null) return null;
    // <table border> (no number) and border="1" give 1px lines on every
    // cell; border="0" none. Browsers draw them grey.
    final number = attribute.isEmpty ? 1 : double.tryParse(attribute);
    if (number == null) return null;
    return (
      number > 0 ? 1 : 0,
      parseCssColor(attributes['bordercolor'] ?? '') ?? 0x808080,
    );
  }

  /// A table's `border-radius` in pixels (the first corner's, of up to
  /// four); 0 when it has none.
  double _radius(String tag, Map<String, String> attributes) {
    final value = _styleMap(_style(tag, attributes))['border-radius'];
    if (value == null) return 0;
    final first = value.split(RegExp(r'[\s/]+')).first;
    final px = _borderWidth(first);
    return px == null || px < 0 ? 0 : px;
  }

  /// A cell's padding in pixels: the largest of its four sides (the
  /// editor has one for all), or null when it sets none.
  double? _padding(String tag, Map<String, String> attributes) {
    final style = _styleMap(_style(tag, attributes));
    final sides = <String, double>{};
    final shorthand = style['padding'];
    if (shorthand != null) {
      final words = shorthand.trim().split(RegExp(r'\s+'));
      // 1 to 4 values: top, right, bottom, left, as in CSS.
      const names = ['top', 'right', 'bottom', 'left'];
      const pick = [
        [0, 0, 0, 0],
        [0, 1, 0, 1],
        [0, 1, 2, 1],
        [0, 1, 2, 3],
      ];
      if (words.length <= 4) {
        for (var i = 0; i < 4; i++) {
          final px = _borderWidth(words[pick[words.length - 1][i]]);
          if (px != null) sides[names[i]] = px;
        }
      }
    }
    for (final side in const ['top', 'right', 'bottom', 'left']) {
      final value = style['padding-$side'];
      final px = value == null ? null : _borderWidth(value.trim());
      if (px != null) sides[side] = px;
    }
    if (sides.isEmpty) return null;
    return sides.values.reduce(math.max).clamp(0, 100).toDouble();
  }

  /// A cell's or row's `vertical-align` (or old `valign`); null when it
  /// sets none. `baseline` counts as top.
  CellVerticalAlign? _verticalAlign(
    String tag,
    Map<String, String> attributes,
  ) {
    final value =
        (_styleMap(_style(tag, attributes))['vertical-align'] ??
                attributes['valign'])
            ?.trim()
            .toLowerCase();
    return switch (value) {
      'top' || 'baseline' || 'text-top' => CellVerticalAlign.top,
      'middle' || 'center' => CellVerticalAlign.middle,
      'bottom' || 'text-bottom' => CellVerticalAlign.bottom,
      _ => null,
    };
  }

  /// The old `cellpadding` attribute of a table, in pixels.
  static double? _cellpadding(Map<String, String> attributes) {
    final value = double.tryParse(attributes['cellpadding']?.trim() ?? '');
    return value == null || value < 0 ? null : value.clamp(0, 100).toDouble();
  }

  static const _borderStyles = {
    'solid',
    'dotted',
    'dashed',
    'double',
    'groove',
    'ridge',
    'inset',
    'outset',
  };

  /// A CSS border width in pixels: `thin`, `medium`, `thick`, or a length
  /// in px, pt, em or rem (no unit means px).
  static double? _borderWidth(String word) {
    switch (word) {
      case 'thin':
        return 1;
      case 'medium':
        return 3;
      case 'thick':
        return 5;
    }
    final match = RegExp(
      r'^(\d*\.?\d+)(px|pt|em|rem|cm|mm|in)?$',
    ).firstMatch(word);
    if (match == null) return null;
    final n = double.parse(match[1]!);
    final px = switch (match[2]) {
      'pt' => n * 4 / 3,
      'cm' => n * 96 / 2.54,
      'mm' => n * 96 / 25.4,
      'in' => n * 96,
      'em' || 'rem' => n * 16,
      _ => n,
    };
    return (px * 100).roundToDouble() / 100;
  }

  /// A border colour; Word's `windowtext` is black.
  static int? _borderColor(String word) =>
      word == 'windowtext' ? 0x000000 : parseCssColor(word);

  /// The first colour in a CSS value such as the `background` shorthand.
  static int? _firstColor(String value) {
    final whole = parseCssColor(value);
    if (whole != null) return whole;
    for (final match in RegExp(
      r'rgba?\([^)]*\)|#[0-9a-f]+|[a-z]+',
    ).allMatches(value)) {
      final color = parseCssColor(match[0]!);
      if (color != null) return color;
    }
    return null;
  }

  /// Marks set or cancelled by a `style` attribute.
  _InlineFrame? _styleFrame(String tag, String? style) {
    if (style == null || style.isEmpty) return null;
    final add = <Mark>{};
    final remove = <MarkType>{};
    for (final declaration in style.split(';')) {
      final colon = declaration.indexOf(':');
      if (colon == -1) continue;
      final property = declaration.substring(0, colon).trim().toLowerCase();
      final value = declaration.substring(colon + 1).trim().toLowerCase();
      switch (property) {
        case 'font-weight':
          final number = int.tryParse(value);
          if (value == 'bold' || value == 'bolder' || (number ?? 0) >= 600) {
            add.add(Mark.bold);
          } else if (value == 'normal' ||
              value == 'lighter' ||
              number != null) {
            remove.add(MarkType.bold);
          }
        case 'font-style':
          if (value == 'italic' || value == 'oblique') {
            add.add(Mark.italic);
          } else if (value == 'normal') {
            remove.add(MarkType.italic);
          }
        case 'font-family':
          // Use the first family in the list that is a safe name.
          final original = declaration.substring(colon + 1);
          for (final candidate in original.split(',')) {
            final family = sanitizeFontFamily(candidate);
            if (family != null) {
              add.add(Mark.fontFamily(family));
              break;
            }
          }
        case 'font':
          // Only bold and italic: the shorthand's family and size are
          // usually the source app's default font.
          final words = value.split(RegExp(r'\s+'));
          if (words.contains('bold') ||
              words.any((w) => (int.tryParse(w) ?? 0) >= 600)) {
            add.add(Mark.bold);
          }
          if (words.contains('italic') || words.contains('oblique')) {
            add.add(Mark.italic);
          }
        case 'color':
          // Black is how pages spell the default text colour (Google Docs
          // sets it on everything), so it means no colour here.
          final color = parseCssColor(value);
          if (color == 0x000000) {
            remove.add(MarkType.textColor);
          } else if (color != null) {
            add.add(Mark.textColor(color));
          }
        case 'background-color' || 'background':
          // White, like black text, is the page default; transparent (no
          // colour) changes nothing.
          final color = _firstColor(value);
          if (color == 0xFFFFFF) {
            remove.add(MarkType.highlight);
          } else if (color != null) {
            add.add(Mark.highlight(color));
          }
        case 'font-size':
          final size = parseCssFontSize(value);
          if (size != null) add.add(Mark.fontSize(size));
        // Google Docs and Word raise and lower text with a span.
        case 'vertical-align':
          switch (value.trim()) {
            case 'super' || 'top' || 'text-top':
              add.add(Mark.superscript);
            case 'sub' || 'bottom' || 'text-bottom':
              add.add(Mark.subscript);
            case 'baseline':
              remove
                ..add(MarkType.superscript)
                ..add(MarkType.subscript);
          }
        case 'text-decoration' || 'text-decoration-line':
          if (value.contains('underline')) add.add(Mark.underline);
          if (value.contains('line-through')) add.add(Mark.strikethrough);
          if (value == 'none') {
            remove
              ..add(MarkType.underline)
              ..add(MarkType.strikethrough);
          }
      }
    }
    if (add.isEmpty && remove.isEmpty) return null;
    return _InlineFrame(tag, add: add, remove: remove);
  }

  Set<Mark> get _marks {
    final marks = <MarkType, Mark>{};
    for (final frame in _inline) {
      frame.remove.forEach(marks.remove);
      for (final mark in frame.add) {
        marks[mark.type] = mark;
        // The innermost of superscript and subscript wins.
        if (mark.type == MarkType.superscript) marks.remove(MarkType.subscript);
        if (mark.type == MarkType.subscript) marks.remove(MarkType.superscript);
      }
    }
    return marks.values.toSet();
  }

  void _text(String text) {
    if (_preDepth > 0) {
      var raw = text.replaceAll('\r\n', '\n');
      // Like browsers, ignore a newline right after <pre>.
      if (_atPreStart && raw.startsWith('\n')) raw = raw.substring(1);
      _atPreStart = false;
      final lines = raw.split('\n');
      for (var i = 0; i < lines.length; i++) {
        if (i > 0) _breakBlock(force: true);
        if (lines[i].isNotEmpty) _runs.add(TextRun(lines[i], _marks));
      }
      return;
    }
    // Collapse whitespace like a browser (but keep non-breaking spaces):
    // runs become one space, a space right after another (or at the start
    // of a paragraph) is dropped, and the paragraph's last space is trimmed
    // in _breakBlock.
    var collapsed = text.replaceAll(RegExp(r'[ \t\n\r\f]+'), ' ');
    if (collapsed.startsWith(' ') &&
        (_runs.isEmpty || _runs.last.text.endsWith(' '))) {
      collapsed = collapsed.substring(1);
    }
    if (collapsed.isNotEmpty) _runs.add(TextRun(collapsed, _marks));
  }

  /// Ends the current paragraph. Without [force], an empty paragraph is not
  /// created, so nested block tags don't produce blank lines.
  void _breakBlock({bool force = false}) {
    _atPreStart = false;
    var format = _currentFormat();
    final direction = _direction;
    if (direction != null) format = format.copyWith(direction: direction);
    final alignment = _alignment;
    if (alignment != null && format.type != BlockType.codeBlock) {
      // Left in a left-to-right paragraph is its natural side.
      final text = _runs.map((r) => r.text).join();
      format = format.copyWith(
        alignment: alignment.normalizedFor(format.resolveDirection(text)),
      );
    }
    if (format.type != BlockType.codeBlock &&
        _runs.isNotEmpty &&
        _runs.last.text.endsWith(' ')) {
      final last = _runs.removeLast();
      final trimmed = last.text.substring(0, last.text.length - 1);
      if (trimmed.isNotEmpty) _runs.add(TextRun(trimmed, last.marks));
    }
    if (_runs.isNotEmpty || force) {
      var content = InlineText(_runs);
      if (format.type == BlockType.codeBlock) {
        content = content.removeMark(0, content.length, MarkType.code);
      }
      _out.add(ParagraphBlock(id: _newId(), content: content, format: format));
    }
    _runs.clear();
  }

  /// Whether a `<ul>` or `<li>` marks a checklist (TipTap's `data-type`,
  /// GitHub's `task-list` classes, Quill's `data-checked` on the list),
  /// and if it says so, whether it is ticked.
  static ({bool? checked})? _checkOf(
    String name,
    Map<String, String> attributes,
  ) {
    if (name != 'ul' && name != 'li') return null;
    final checked = switch (attributes['data-checked']) {
      'true' => true,
      'false' => false,
      _ => null,
    };
    final type = attributes['data-type']?.toLowerCase();
    final classes = (attributes['class'] ?? '').split(RegExp(r'\s+'));
    final isCheck =
        checked != null ||
        type == 'tasklist' ||
        type == 'taskitem' ||
        classes.contains('contains-task-list') ||
        classes.contains('task-list') ||
        classes.contains('task-list-item') ||
        classes.contains('checklist');
    return isCheck ? (checked: checked) : null;
  }

  /// `<input type="checkbox">` at the start of a list item makes it a
  /// checklist item, ticked if the box is.
  void _checkbox(Map<String, String> attributes) {
    if (attributes['type']?.toLowerCase() != 'checkbox') return;
    if (_runs.any((r) => r.text.trim().isNotEmpty)) return;
    final item = _containers.lastIndexOf('li');
    if (item == -1 || item < _containers.lastIndexOf('ul')) return;
    _checks[item] = (checked: attributes.containsKey('checked'));
  }

  /// The format implied by the open containers: list item (nesting = number
  /// of open lists − 1) wins over heading, then code, then quote.
  BlockFormat _currentFormat() {
    final base = _inCell ? _tables.last.cellContainerBase : 0;
    final containers = _containers.sublist(base);
    final checks = _checks.sublist(base);
    final lists = containers.where((c) => c == 'ul' || c == 'ol').toList();
    if (lists.isNotEmpty) {
      final indent = (lists.length - 1).clamp(0, BlockFormat.maxIndent);
      final list = containers.lastIndexOf(lists.last);
      final item = containers.lastIndexOf('li');
      final itemCheck = item > list ? checks[item] : null;
      final listCheck = checks[list];
      if (lists.last == 'ul' && (itemCheck != null || listCheck != null)) {
        return BlockFormat(
          BlockType.checkList,
          indent,
          BlockAlignment.start,
          itemCheck?.checked ?? listCheck?.checked ?? false,
        );
      }
      final type = lists.last == 'ol'
          ? BlockType.numberedList
          : BlockType.bulletList;
      return BlockFormat(type, indent);
    }
    for (final container in containers.reversed) {
      switch (container) {
        case 'h1':
          return const BlockFormat(BlockType.heading1);
        case 'h2':
          return const BlockFormat(BlockType.heading2);
        case 'h3' || 'h4' || 'h5' || 'h6':
          return const BlockFormat(BlockType.heading3);
        case 'pre':
          return const BlockFormat(BlockType.codeBlock);
        case 'figcaption':
          return const BlockFormat(BlockType.caption);
      }
    }
    return containers.contains('blockquote')
        ? const BlockFormat(BlockType.quote)
        : BlockFormat.paragraph;
  }

  /// Handles table tags; returns whether [name] was one.
  bool _tableStart(String name, _StartTag tag) {
    const tableParts = {
      'table',
      'col',
      'colgroup',
      'tr',
      'td',
      'th',
      'thead',
      'tbody',
      'tfoot',
    };
    if (!tableParts.contains(name)) return false;
    if (_nestedTables > 0 || (name == 'table' && _inCell)) {
      // A table inside a cell: its rows and cells become paragraphs.
      if (name == 'table') _nestedTables++;
      _breakBlock();
      return true;
    }
    if (name == 'table') {
      _breakBlock();
      _tables.add(
        _TableBuild()
          ..width = _widthOf(tag)
          ..tableBorder = _border(name, tag.attributes, isTable: true)
          ..cornerRadius = _radius(name, tag.attributes)
          ..tablePadding = _cellpadding(tag.attributes),
      );
      return true;
    }
    if (name == 'colgroup') return true;
    if (name == 'col') {
      if (_tables.isNotEmpty) {
        final span = int.tryParse(tag.attributes['span']?.trim() ?? '') ?? 1;
        _tables.last.colWidths.addAll(
          List.filled(span.clamp(1, _maxTableColumns), _widthOf(tag)),
        );
      }
      return true;
    }
    if (_tables.isEmpty) {
      // A stray row or cell: just a line break.
      _breakBlock();
      return true;
    }
    final table = _tables.last;
    switch (name) {
      case 'thead':
        _closeRow();
        table.inHead = true;
      case 'tbody' || 'tfoot':
        _closeRow();
        table.inHead = false;
      case 'tr':
        _closeRow();
        table.rowBackground = _background(name, tag.attributes);
        table.rowVerticalAlign = _verticalAlign(name, tag.attributes);
      case 'td' || 'th':
        _closeCell();
        _breakBlock(); // Text outside cells goes before the table.
        table.row ??= [];
        if (table.rows.isEmpty) {
          // The first row's cell widths, if no <col> gives them.
          table.firstRowWidths.add(_widthOf(tag));
        }
        table.cellBlocks = [];
        table.cellContainerBase = _containers.length;
        table.cellIsHeader = name == 'th';
        table.cellBackground =
            _background(name, tag.attributes) ?? table.rowBackground;
        table.cellVerticalAlign =
            _verticalAlign(name, tag.attributes) ?? table.rowVerticalAlign;
        table.cellBorder ??= _border(name, tag.attributes);
        table.cellPadding ??= _padding(name, tag.attributes);
        final span = int.tryParse(tag.attributes['colspan']?.trim() ?? '');
        table.cellColspan = (span ?? 1).clamp(1, _maxTableColumns);
        // rowspan="0" means to the end of the table.
        final rowSpan = int.tryParse(tag.attributes['rowspan']?.trim() ?? '');
        table.cellRowspan = rowSpan == 0
            ? _maxTableRows
            : (rowSpan ?? 1).clamp(1, _maxTableRows);
        if (table.rows.isEmpty) {
          // A cell spanning columns says nothing about each one's width.
          if (table.cellColspan > 1) table.firstRowWidths.last = null;
          for (var i = 1; i < table.cellColspan; i++) {
            table.firstRowWidths.add(null);
          }
        }
    }
    return true;
  }

  /// Handles table end tags; returns whether [name] was one.
  bool _tableEnd(String name) {
    switch (name) {
      case 'table' when _nestedTables > 0:
        _nestedTables--;
        _breakBlock();
        return true;
      case 'tr' || 'td' || 'th' when _nestedTables > 0:
        _breakBlock();
        return true;
      case 'table' when _tables.isNotEmpty:
        _finishTable();
        return true;
      case 'td' || 'th' when _tables.isNotEmpty:
        _closeCell();
        return true;
      case 'tr' || 'thead' || 'tbody' || 'tfoot' when _tables.isNotEmpty:
        _closeRow();
        if (name == 'thead') _tables.last.inHead = false;
        return true;
    }
    return false;
  }

  void _closeCell() {
    final table = _tables.last;
    if (table.cellBlocks == null) return;
    _breakBlock();
    final blocks = table.cellBlocks!;
    table.cellBlocks = null;
    final row = table.row ??= [];
    row.add((
      (blocks.isEmpty
              ? _emptyCell()
              : TableBlockCell(id: _newId(), blocks: blocks))
          .copyWith(
            background: table.cellBackground,
            verticalAlign: table.cellVerticalAlign,
          ),
      table.cellRowspan,
      table.cellColspan,
    ));
    if (!table.cellIsHeader) table.rowAllHeaders = false;
  }

  void _closeRow() {
    final table = _tables.last;
    _closeCell();
    final row = table.row;
    if (row != null && row.isNotEmpty) {
      table.rows.add(row);
      table.headerRows.add(table.inHead || table.rowAllHeaders);
    }
    table.row = null;
    table.rowAllHeaders = true;
    table.rowBackground = null;
    table.rowVerticalAlign = null;
  }

  void _finishTable() {
    _closeRow();
    final table = _tables.removeLast();
    _breakBlock();
    final rows = table.rows.take(_maxTableRows).toList();
    if (rows.isEmpty) return;
    // Place the cells the way browsers do: each in the next place in its
    // row not taken by a cell spanning down from above. Spans are cut
    // short at the table's edge and where they would overlap.
    final grid = [for (var r = 0; r < rows.length; r++) <TableBlockCell?>[]];
    bool taken(int r, int c) => c < grid[r].length && grid[r][c] != null;
    void put(int r, int c, TableBlockCell cell) {
      while (grid[r].length <= c) {
        grid[r].add(null);
      }
      grid[r][c] = cell;
    }

    for (var r = 0; r < rows.length; r++) {
      var c = 0;
      for (final (cell, rowSpan, columnSpan) in rows[r]) {
        while (taken(r, c)) {
          c++;
        }
        if (c >= _maxTableColumns) break;
        var columns = math.min(columnSpan, _maxTableColumns - c);
        for (var k = 1; k < columns; k++) {
          if (taken(r, c + k)) columns = k;
        }
        var spanRows = math.min(rowSpan, rows.length - r);
        for (var k = 1; k < spanRows; k++) {
          if (Iterable<int>.generate(columns).any((j) => taken(r + k, c + j))) {
            spanRows = k;
          }
        }
        for (var rr = r; rr < r + spanRows; rr++) {
          for (var cc = c; cc < c + columns; cc++) {
            put(rr, cc, _emptyCell()); // Hidden under the merged cell.
          }
        }
        put(r, c, cell.copyWith(rowSpan: spanRows, columnSpan: columns));
        c += columns;
      }
    }
    var columns = 1;
    for (final row in grid) {
      if (row.length > columns) columns = row.length;
    }
    final id = _newId();
    _blocks.add(
      TableBlock(
        id: id,
        headerRow: table.headerRows.first,
        columnWidths: table.columnWidths(columns),
        borderWidth: (table.cellBorder ?? table.tableBorder)?.$1 ?? 0,
        borderColor:
            (table.cellBorder ?? table.tableBorder)?.$2 ??
            TableBlock.defaultBorderColor,
        cornerRadius: table.cornerRadius,
        cellPadding: table.cellPadding ?? table.tablePadding,
        rows: [
          for (final row in grid)
            [
              for (var c = 0; c < columns; c++)
                (c < row.length ? row[c] : null) ?? _emptyCell(),
            ],
        ],
      ),
    );
  }

  /// An element's width: its `width` attribute, else its style's.
  String? _widthOf(_StartTag tag) =>
      tag.attributes['width'] ?? _styleMap(tag.attributes['style'])['width'];

  TableBlockCell _emptyCell() =>
      TableBlockCell.empty(id: _newId(), paragraphId: _newId());

  Document finish() {
    while (_tables.isNotEmpty) {
      _finishTable();
    }
    _breakBlock();
    if (_blocks.isEmpty) _blocks.add(ParagraphBlock(id: _newId()));
    return Document(_blocks);
  }
}
