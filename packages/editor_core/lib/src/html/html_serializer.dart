import '../block.dart';
import '../document.dart';
import '../inline_text.dart';
import 'sanitize.dart';

/// Converts a [Document] to HTML.
///
/// Blocks: `<p>`, `<h1>`–`<h3>`, `<blockquote>` (consecutive quote lines
/// share one), `<pre><code>` (consecutive code lines share one),
/// `<ul>`/`<ol>` rebuilt with proper nesting from the flat list items (a
/// nested list goes inside the previous `<li>`), `<img>`, `<table>` and
/// `<hr>`. Checklists are `<ul data-type="taskList">` with
/// `<li data-type="taskItem" data-checked="…">` items (the attributes
/// TipTap uses), each starting with a disabled checkbox so browsers show
/// it.
///
/// Blocks that are not left-aligned get `style="text-align: …"` (code
/// blocks stay left-aligned).
///
/// Inline: `<a href>`, `<strong>`, `<em>`, `<u>`, `<s>`, `<code>`, and
/// `<span style>` for fonts, text colour and highlight. Marks are
/// nested in a fixed order (link outermost) and tags are reused across
/// neighbouring runs, so "**bold *both***" becomes
/// `<strong>bold <em>both</em></strong>`. All text and attributes are
/// escaped.
String serializeHtml(Document document) {
  final out = StringBuffer();
  _writeBlocks(out, document.blocks);
  return out.toString();
}

/// Writes [blocks] (the document's, or a table cell's) as block HTML.
void _writeBlocks(StringBuffer out, List<Block> blocks) {
  final lists = <_OpenList>[];
  BlockType? group; // open <blockquote> or <pre> group

  void closeLists(int keep) {
    while (lists.length > keep) {
      final list = lists.removeLast();
      if (list.itemOpen) out.write('</li>');
      out.write('</${list.tag}>');
      if (lists.isEmpty) out.write('\n');
    }
  }

  void closeGroup() {
    switch (group) {
      case BlockType.quote:
        out.write('</blockquote>\n');
      case BlockType.codeBlock:
        out.write('</code></pre>\n');
      default:
        break;
    }
    group = null;
  }

  for (final (i, block) in blocks.indexed) {
    switch (block) {
      case ImageBlock():
        closeGroup();
        closeLists(0);
        final next = i + 1 < blocks.length ? blocks[i + 1] : null;
        if (next is ParagraphBlock && next.type == BlockType.caption) {
          // Written with its caption, below. A picture the text flows
          // around floats with its caption: the figure floats.
          final float = block.align.isFloat;
          final width = block.width;
          final figureStyle = float
              ? ' style="${_floatStyle(block.align)}'
                    '${width == null ? '' : '; width: ${formatCssPx(width)}'}"'
              : '';
          out.write('<figure$figureStyle>${_imageHtml(block, inFloat: float)}');
        } else {
          out.write('${_imageHtml(block)}\n');
        }
      case TableBlock():
        closeGroup();
        closeLists(0);
        _writeTable(out, block);
      case DividerBlock():
        closeGroup();
        closeLists(0);
        out.write('<hr>\n');
      case ParagraphBlock(:final type, :final indent, :final content):
        if (type != group) closeGroup();
        if (!type.isList) closeLists(0);
        final align =
            '${_dirAttribute(block)}${_alignStyle(block.format.alignment)}';
        switch (type) {
          case BlockType.paragraph:
            out.write('<p$align>${_inline(content)}</p>\n');
          case BlockType.caption:
            // After its image, inside the <figure> opened there; on its own,
            // in a figure of its own.
            final previous = i > 0 ? blocks[i - 1] : null;
            if (previous is! ImageBlock) out.write('<figure>');
            out.write(
              '<figcaption$align>${_inline(content)}</figcaption></figure>\n',
            );
          case BlockType.heading1 || BlockType.heading2 || BlockType.heading3:
            final level = type.index - BlockType.heading1.index + 1;
            out.write('<h$level$align>${_inline(content)}</h$level>\n');
          case BlockType.quote:
            if (group == null) out.write('<blockquote>');
            group = type;
            out.write('<p$align>${_inline(content)}</p>');
          case BlockType.codeBlock:
            if (group == null) {
              out.write('<pre><code>');
            } else {
              out.write('\n');
            }
            group = type;
            out.write(
              serializeInlineHtml(
                content.mapMarks(
                  0,
                  content.length,
                  (m) => m.where((x) => x.type != MarkType.code).toSet(),
                ),
              ),
            );
          case BlockType.bulletList ||
              BlockType.numberedList ||
              BlockType.checkList:
            final tag = type == BlockType.numberedList ? 'ol' : 'ul';
            closeLists(indent + 1);
            if (lists.length == indent + 1 && lists.last.type != type) {
              closeLists(indent);
            }
            if (lists.length == indent + 1 && lists.last.itemOpen) {
              out.write('</li>');
            }
            while (lists.length < indent + 1) {
              // A level deeper than the previous item (or skipped levels):
              // nest inside an open <li>, opening an empty one if needed.
              if (lists.isNotEmpty && !lists.last.itemOpen) {
                out.write('<li>');
                lists.last.itemOpen = true;
              }
              out.write(
                type == BlockType.checkList
                    ? '<ul data-type="taskList" style="list-style-type: none">'
                    : '<$tag>',
              );
              lists.add(_OpenList(tag, type));
            }
            if (type == BlockType.checkList) {
              final checked = block.checked;
              out.write(
                '<li data-type="taskItem" data-checked="$checked"$align>'
                '<input type="checkbox" disabled${checked ? ' checked' : ''}> '
                '${_inline(content)}',
              );
            } else {
              out.write('<li$align>${_inline(content)}');
            }
            lists.last.itemOpen = true;
        }
    }
  }
  closeGroup();
  closeLists(0);
}

/// ` style="text-align: …"`, or nothing for the start side.
String _alignStyle(BlockAlignment alignment) =>
    alignment == BlockAlignment.start
    ? ''
    : ' style="text-align: ${alignment.name}"';

/// ` dir="rtl"` or ` dir="ltr"` for a block with a set direction, and
/// ` dir="auto"` for one whose right-to-left text decides it (so browsers
/// show it the same way); nothing otherwise.
String _dirAttribute(ParagraphBlock block) => switch (block.format.direction) {
  BlockDirection.rtl => ' dir="rtl"',
  BlockDirection.ltr => ' dir="ltr"',
  BlockDirection.auto =>
    strongDirectionOf(block.text) == BlockDirection.rtl ? ' dir="auto"' : '',
};

class _OpenList {
  _OpenList(this.tag, this.type);
  final String tag;
  final BlockType type;
  bool itemOpen = false;
}

/// Inline HTML for a block's content; `<br>` keeps empty blocks visible.
String _inline(InlineText content) =>
    content.isEmpty ? '<br>' : serializeInlineHtml(content);

/// Serializes just [content], without a surrounding block tag.
String serializeInlineHtml(InlineText content) {
  final out = StringBuffer();
  _writeInline(out, content);
  return out.toString();
}

/// Outermost first.
const _markOrder = [
  MarkType.link,
  MarkType.fontFamily,
  MarkType.fontSize,
  MarkType.textColor,
  MarkType.highlight,
  MarkType.bold,
  MarkType.italic,
  MarkType.underline,
  MarkType.strikethrough,
  MarkType.superscript,
  MarkType.subscript,
  MarkType.code,
];

void _writeInline(StringBuffer out, InlineText content) {
  final open = <Mark>[];
  for (final run in content.runs) {
    final wanted = [
      for (final type in _markOrder) ...run.marks.where((m) => m.type == type),
    ];
    // Keep the longest prefix of open tags that this run also wants.
    var keep = 0;
    while (keep < open.length &&
        keep < wanted.length &&
        open[keep] == wanted[keep]) {
      keep++;
    }
    while (open.length > keep) {
      out.write(_closeTag(open.removeLast()));
    }
    for (final mark in wanted.skip(keep)) {
      out.write(_openTag(mark));
      open.add(mark);
    }
    out.write(escapeHtmlText(run.text).replaceAll('\n', '<br>'));
  }
  while (open.isNotEmpty) {
    out.write(_closeTag(open.removeLast()));
  }
}

String _openTag(Mark mark) => switch (mark.type) {
  MarkType.link => '<a href="${escapeHtmlAttribute(mark.href ?? '')}">',
  MarkType.fontFamily =>
    '<span style="font-family: ${escapeHtmlAttribute(cssFontFamily(mark.fontFamily!))}">',
  MarkType.fontSize =>
    '<span style="font-size: ${formatCssPx(mark.fontSize!)}">',
  MarkType.textColor => '<span style="color: ${formatCssColor(mark.rgb!)}">',
  MarkType.highlight =>
    '<span style="background-color: ${formatCssColor(mark.rgb!)}">',
  _ => '<${_tagName(mark.type)}>',
};

String _closeTag(Mark mark) => '</${_tagName(mark.type)}>';

String _tagName(MarkType type) => switch (type) {
  MarkType.link => 'a',
  MarkType.bold => 'strong',
  MarkType.italic => 'em',
  MarkType.underline => 'u',
  MarkType.strikethrough => 's',
  MarkType.superscript => 'sup',
  MarkType.subscript => 'sub',
  MarkType.code => 'code',
  MarkType.fontFamily ||
  MarkType.fontSize ||
  MarkType.textColor ||
  MarkType.highlight => 'span',
};

String escapeHtmlText(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('\u00A0', '&nbsp;');

/// Escapes a value for a double-quoted attribute (the only kind written).
String escapeHtmlAttribute(String text) =>
    escapeHtmlText(text).replaceAll('"', '&quot;');

/// `<table>` with a `<thead>` for a header row, and a `<colgroup>` with the
/// column widths when they are set. A cell with one plain
/// paragraph is written as just its text; other cells hold block HTML
/// (`<p>`, `<img>`, lists, ...).
void _writeTable(StringBuffer out, TableBlock table) {
  final line = table.hasBorder
      ? '${formatCssPx(table.borderWidth)} solid '
            '${formatCssColor(table.borderColor)}'
      : null;
  final radius = table.cornerRadius;
  final cellPadding = table.cellPadding;
  final padding = cellPadding == null
      ? null
      : 'padding: ${formatCssPx(cellPadding)}';
  final rounded = radius > 0;
  final lastRow = table.rowCount - 1;
  final lastColumn = table.columnCount - 1;

  /// A cell's lines and corners. Square tables: lines on every cell,
  /// collapsed into one between neighbours (what browsers, mail apps and
  /// office suites all draw the same way). Rounded ones can't collapse
  /// (browsers then ignore border-radius), so each cell draws only its
  /// right and bottom lines, the first row and column also their top and
  /// left ones, and the corner cells are rounded.
  List<String> frame(int r, int c, TableBlockCell cell) {
    if (!rounded) return [if (line != null) 'border: $line'];
    final top = r == 0;
    final left = c == 0;
    final bottom = r + cell.rowSpan - 1 == lastRow;
    final right = c + cell.columnSpan - 1 == lastColumn;
    final px = formatCssPx(radius);
    return [
      if (line != null)
        if (top && left)
          'border: $line'
        else ...[
          if (top) 'border-top: $line',
          if (left) 'border-left: $line',
          'border-right: $line',
          'border-bottom: $line',
        ],
      if (top && left && bottom && right)
        'border-radius: $px'
      else ...[
        if (top && left) 'border-top-left-radius: $px',
        if (top && right) 'border-top-right-radius: $px',
        if (bottom && left) 'border-bottom-left-radius: $px',
        if (bottom && right) 'border-bottom-right-radius: $px',
      ],
    ];
  }

  void row(int r, String tag) {
    out.write('<tr>');
    for (final (c, cell) in table.cellsInRow(r)) {
      // A cell merged across rows is written in its first row only.
      if (table.ownerOf(r, c).$1 != r) continue;
      final spans =
          '${cell.rowSpan > 1 ? ' rowspan="${cell.rowSpan}"' : ''}'
          '${cell.columnSpan > 1 ? ' colspan="${cell.columnSpan}"' : ''}';
      final background = cell.background;
      final styles = [
        ...frame(r, c, cell),
        ?padding,
        if (cell.verticalAlign != CellVerticalAlign.top)
          'vertical-align: ${cell.verticalAlign.name}',
        if (background != null)
          'background-color: ${formatCssColor(background)}',
      ];
      final style = styles.isEmpty ? '' : ' style="${styles.join('; ')}"';
      out.write('<$tag$spans$style>${_cellHtml(cell)}</$tag>');
    }
    out.write('</tr>\n');
  }

  final widths = table.columnWidths;
  final tableStyles = [
    if (widths != null) 'width: ${formatCssPx(table.width!)}',
    if (rounded) ...[
      'border-collapse: separate',
      'border-spacing: 0',
      'border-radius: ${formatCssPx(radius)}',
    ] else if (line != null)
      'border-collapse: collapse',
  ];
  out.write(
    tableStyles.isEmpty
        ? '<table>\n'
        : '<table style="${tableStyles.join('; ')}">\n',
  );
  if (widths != null) {
    // Each column's width in pixels, in a <colgroup>.
    out.write('<colgroup>');
    for (final width in widths) {
      out.write('<col style="width: ${formatCssPx(width)}">');
    }
    out.write('</colgroup>\n');
  }
  var bodyStart = 0;
  if (table.headerRow) {
    // A row span can't reach from <thead> into <tbody>: then the header
    // row is just a row of <th> in the body.
    final headSpans = table.cellsInRow(0).any((entry) => entry.$2.rowSpan > 1);
    if (!headSpans) {
      out.write('<thead>\n');
      row(0, 'th');
      out.write('</thead>\n');
      bodyStart = 1;
    }
  }
  if (bodyStart < table.rowCount) {
    out.write('<tbody>\n');
    for (var r = bodyStart; r < table.rowCount; r++) {
      row(r, table.headerRow && r == 0 ? 'th' : 'td');
    }
    out.write('</tbody>\n');
  }
  out.write('</table>\n');
}

String _cellHtml(TableBlockCell cell) {
  if (cell.blocks case [
    ParagraphBlock(type: BlockType.paragraph, :final content),
  ]) {
    return serializeInlineHtml(content);
  }
  final out = StringBuffer();
  _writeBlocks(out, cell.blocks);
  return out.toString().trimRight();
}

/// `<img>` shown as a block, aligned with auto margins (what browsers and
/// most editors understand), with its width in pixels when set.
/// `float` and the margins keeping text off a picture's free sides.
String _floatStyle(ImageAlign align) => align == ImageAlign.floatLeft
    ? 'float: left; margin: 0 16px 8px 0'
    : 'float: right; margin: 0 0 8px 16px';

/// An `<img>`; [inFloat] for one in a floating figure, which places it.
String _imageHtml(ImageBlock image, {bool inFloat = false}) {
  final style = inFloat
      ? 'display: block'
      : switch (image.align) {
          ImageAlign.left => 'display: block',
          ImageAlign.center =>
            'display: block; margin-left: auto; margin-right: auto',
          ImageAlign.right => 'display: block; margin-left: auto',
          ImageAlign.floatLeft ||
          ImageAlign.floatRight => _floatStyle(image.align),
        };
  final width = image.width;
  return '<img src="${escapeHtmlAttribute(image.src)}" '
      'alt="${escapeHtmlAttribute(image.alt)}"'
      '${width == null ? '' : ' width="${formatCssPx(width).replaceAll('px', '')}"'}'
      ' style="$style">';
}
