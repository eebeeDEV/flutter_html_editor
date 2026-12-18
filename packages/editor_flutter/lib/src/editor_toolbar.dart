import 'package:editor_core/editor_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'editor_controller.dart';
import 'image_dialog.dart';

/// Formatting toolbar: undo/redo, bold, italic, underline, strikethrough,
/// code, link, clear formatting. Buttons light up for the formatting at the
/// caret or selection.
///
/// Buttons never take keyboard focus, so the editor keeps its caret and
/// selection while you click them.
///
/// On phones and tablets a button at the end collapses the toolbar to one
/// row that scrolls sideways (see [collapsible]), and another hides the
/// on-screen keyboard while it is showing.
class EditorToolbar extends StatefulWidget {
  const EditorToolbar({
    super.key,
    required this.controller,
    this.editorFocusNode,
    List<String>? fontFamilies,
    this.fontSizes = defaultFontSizes,
    this.backgroundColor,
    this.padding = EdgeInsets.zero,
    this.onImageRequested,
    this.collapsible,
    this.initiallyCollapsed = false,
  }) : fontFamilies = fontFamilies ?? (kIsWeb ? const [] : systemFontFamilies);

  /// Common fonts installed on desktops. Offered by default except on the
  /// web, where Flutter can only use fonts bundled with the app (declared
  /// under `fonts:` in its pubspec): pass those as [fontFamilies]. A font
  /// that isn't installed falls back to the default font.
  static const systemFontFamilies = [
    'Arial',
    'Courier New',
    'Georgia',
    'Helvetica',
    'Times New Roman',
    'Trebuchet MS',
    'Verdana',
  ];

  /// Sizes (px) offered in the size picker.
  static const defaultFontSizes = <double>[
    10, 12, 14, 16, 18, 20, 24, 28, 32, 40, 48, //
  ];

  final EditorController controller;

  /// Font family names for the font picker; empty hides it. Defaults to
  /// [systemFontFamilies], or none on the web.
  final List<String> fontFamilies;

  /// Font sizes (px) for the size picker; empty hides it.
  final List<double> fontSizes;

  /// Focused again after the link dialog closes.
  final FocusNode? editorFocusNode;

  /// The image button: insert an image, or edit the selected one. Defaults
  /// to [showImageDialog] with addresses only; pass your own to offer files
  /// too (its `pickImage`).
  final VoidCallback? onImageRequested;

  /// Fills the toolbar's whole width. Null (the default) is transparent.
  final Color? backgroundColor;

  /// Space around the buttons, inside the background.
  final EdgeInsetsGeometry padding;

  /// Shows the button that collapses the toolbar to a single row that
  /// scrolls sideways. Null (the default) shows it on phones and tablets.
  final bool? collapsible;

  /// Starts collapsed (when [collapsible]).
  final bool initiallyCollapsed;

  @override
  State<EditorToolbar> createState() => _EditorToolbarState();
}

class _EditorToolbarState extends State<EditorToolbar>
    with WidgetsBindingObserver {
  late bool _collapsed = widget.initiallyCollapsed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The keyboard opened or closed (among other changes).
  @override
  void didChangeMetrics() => setState(() {});

  EditorController get controller => widget.controller;
  FocusNode? get editorFocusNode => widget.editorFocusNode;
  List<String> get fontFamilies => widget.fontFamilies;
  List<double> get fontSizes => widget.fontSizes;
  VoidCallback? get onImageRequested => widget.onImageRequested;
  Color? get backgroundColor => widget.backgroundColor;
  EdgeInsetsGeometry get padding => widget.padding;

  /// Hides the on-screen keyboard: the editor gives up focus (keeping its
  /// selection); tapping the text brings the keyboard back.
  void _hideKeyboard() {
    final node = editorFocusNode;
    if (node != null) {
      node.unfocus();
    } else {
      FocusManager.instance.primaryFocus?.unfocus();
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    // Full width when there is a width to fill (not inside a Row, say).
    builder: (context, constraints) => Container(
      width: constraints.hasBoundedWidth ? double.infinity : null,
      color: backgroundColor,
      padding: padding,
      alignment: AlignmentDirectional.centerStart,
      child: _withEndButtons(context, _buttons()),
    ),
  );

  /// [buttons] with the collapse and hide-keyboard buttons after them.
  Widget _withEndButtons(BuildContext context, Widget buttons) {
    // The window's own insets: a Scaffold hides the keyboard from
    // MediaQuery for its body, where toolbars usually are.
    final keyboardShown = View.of(context).viewInsets.bottom > 0;
    final collapsible =
        widget.collapsible ??
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    if (!collapsible && !keyboardShown) return buttons;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: buttons),
        ExcludeFocus(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // On phones its place is kept while the keyboard is down, so
              // the other buttons don't reflow each time it opens.
              if (keyboardShown || collapsible)
                Visibility(
                  visible: keyboardShown,
                  maintainSize: true,
                  maintainAnimation: true,
                  maintainState: true,
                  child: _ToolbarButton(
                    key: const ValueKey('toolbar-hide-keyboard'),
                    icon: Icons.keyboard_hide_outlined,
                    tooltip: 'Hide keyboard',
                    onPressed: _hideKeyboard,
                  ),
                ),
              if (collapsible)
                _ToolbarButton(
                  key: const ValueKey('toolbar-collapse'),
                  icon: _collapsed ? Icons.expand_more : Icons.expand_less,
                  tooltip: _collapsed ? 'Show all tools' : 'Collapse toolbar',
                  onPressed: () => setState(() => _collapsed = !_collapsed),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buttons() => ExcludeFocus(
    child: ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final editor = controller.editor;
        Widget mark(IconData icon, String label, String keys, Mark m) =>
            _ToolbarButton(
              icon: icon,
              tooltip: '$label (${_shortcut(keys)})',
              active: editor.isMarkActive(m.type),
              onPressed: () => editor.toggleMark(m),
            );
        Widget block(IconData icon, String label, String keys, BlockType t) =>
            _ToolbarButton(
              icon: icon,
              tooltip: '$label (${_shortcut(keys)})',
              active: editor.isBlockTypeActive(t),
              onPressed: () => editor.setBlockType(t),
            );
        final inList = editor.selectedBlocks.any((b) => b.type.isList);
        final children = <Widget>[
          _ToolbarButton(
            icon: Icons.undo,
            tooltip: 'Undo (${_shortcut('Z')})',
            onPressed: editor.canUndo ? editor.undo : null,
          ),
          _ToolbarButton(
            icon: Icons.redo,
            tooltip: 'Redo (${_shortcut('Shift+Z')})',
            onPressed: editor.canRedo ? editor.redo : null,
          ),
          const _Separator(),
          _BlockTypeMenu(
            controller: controller,
            editorFocusNode: editorFocusNode,
          ),
          if (fontFamilies.isNotEmpty)
            _MarkValueMenu(
              controller: controller,
              editorFocusNode: editorFocusNode,
              type: MarkType.fontFamily,
              tooltip: 'Font',
              width: 140,
              options: [for (final f in fontFamilies) Mark.fontFamily(f)],
              label: (mark) => mark.fontFamily!,
              itemStyle: (mark) => TextStyle(fontFamily: mark.fontFamily),
            ),
          if (fontSizes.isNotEmpty)
            _MarkValueMenu(
              controller: controller,
              editorFocusNode: editorFocusNode,
              type: MarkType.fontSize,
              tooltip: 'Font size',
              width: 92,
              options: [for (final px in fontSizes) Mark.fontSize(px)],
              label: (mark) => formatCssPx(mark.fontSize!).replaceAll('px', ''),
            ),
          const _Separator(),
          mark(Icons.format_bold, 'Bold', 'B', Mark.bold),
          mark(Icons.format_italic, 'Italic', 'I', Mark.italic),
          mark(Icons.format_underlined, 'Underline', 'U', Mark.underline),
          mark(
            Icons.format_strikethrough,
            'Strikethrough',
            'Shift+X',
            Mark.strikethrough,
          ),
          mark(Icons.code, 'Inline code', 'E', Mark.code),
          const _Separator(),
          block(
            Icons.format_list_bulleted,
            'Bulleted list',
            'Shift+8',
            BlockType.bulletList,
          ),
          block(
            Icons.format_list_numbered,
            'Numbered list',
            'Shift+7',
            BlockType.numberedList,
          ),
          block(Icons.format_quote, 'Quote', 'Shift+9', BlockType.quote),
          _ToolbarButton(
            icon: Icons.format_indent_decrease,
            tooltip: 'Decrease indent (Shift+Tab)',
            onPressed: inList ? editor.outdent : null,
          ),
          _ToolbarButton(
            icon: Icons.format_indent_increase,
            tooltip: 'Increase indent (Tab)',
            onPressed: inList ? editor.indent : null,
          ),
          const _Separator(),
          _ToolbarButton(
            icon: Icons.link,
            tooltip: 'Link (${_shortcut('K')})',
            active: editor.isMarkActive(MarkType.link),
            onPressed: () =>
                showLinkDialog(context, controller, refocus: editorFocusNode),
          ),
          _ToolbarButton(
            icon: Icons.image_outlined,
            tooltip: editor.selectedImage == null
                ? 'Insert image'
                : 'Edit image',
            active: editor.selectedImage != null,
            onPressed:
                onImageRequested ??
                () => showImageDialog(
                  context,
                  controller,
                  refocus: editorFocusNode,
                ),
          ),
          _TableMenu(controller: controller, editorFocusNode: editorFocusNode),
          _ToolbarButton(
            icon: Icons.format_clear,
            tooltip: 'Clear formatting (${_shortcut(r'\')})',
            onPressed: editor.clearFormatting,
          ),
        ];
        if (_collapsed) {
          return SingleChildScrollView(
            key: const ValueKey('toolbar-row'),
            scrollDirection: Axis.horizontal,
            child: Row(spacing: 2, children: children),
          );
        }
        return Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 2,
          children: children,
        );
      },
    ),
  );
}

String _shortcut(String keys) {
  final apple =
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.iOS;
  return apple ? '⌘${keys.replaceAll('Shift+', '⇧')}' : 'Ctrl+$keys';
}

/// Picker for a mark with a value (font family, font size). Applies to the
/// selection, or with a caret to the text typed next. Shows the current
/// value, "Default" or, for a selection with several values, a blank.
class _MarkValueMenu extends StatelessWidget {
  const _MarkValueMenu({
    required this.controller,
    required this.editorFocusNode,
    required this.type,
    required this.tooltip,
    required this.width,
    required this.options,
    required this.label,
    this.itemStyle,
  });

  final EditorController controller;
  final FocusNode? editorFocusNode;
  final MarkType type;
  final String tooltip;
  final double width;
  final List<Mark> options;
  final String Function(Mark mark) label;
  final TextStyle Function(Mark mark)? itemStyle;

  @override
  Widget build(BuildContext context) {
    final (:mark, :mixed) = controller.editor.markOfType(type);
    final current = mixed ? '' : (mark == null ? 'Default' : label(mark));
    // Null can't be a menu value (it means "cancelled"), so "Default" is
    // represented by an empty list.
    return _Dropdown<List<Mark>>(
      tooltip: tooltip,
      label: current,
      width: width,
      onSelected: (choice) {
        final editor = controller.editor;
        if (choice.isEmpty) {
          editor.removeMarkType(type);
        } else {
          editor.applyMark(choice.single);
        }
        editorFocusNode?.requestFocus();
      },
      onCanceled: () => editorFocusNode?.requestFocus(),
      itemBuilder: (context) => [
        PopupMenuItem(
          value: const [],
          child: Text(
            'Default',
            style: TextStyle(
              fontWeight: !mixed && mark == null ? FontWeight.w700 : null,
            ),
          ),
        ),
        const PopupMenuDivider(),
        for (final option in options)
          PopupMenuItem(
            value: [option],
            child: Text(
              label(option),
              style: (itemStyle?.call(option) ?? const TextStyle()).copyWith(
                fontWeight: option == mark ? FontWeight.w700 : null,
              ),
            ),
          ),
      ],
    );
  }
}

/// Paragraph / Heading 1–3 / Code block picker showing the current type.
class _BlockTypeMenu extends StatelessWidget {
  const _BlockTypeMenu({required this.controller, this.editorFocusNode});

  final EditorController controller;
  final FocusNode? editorFocusNode;

  static const _labels = {
    BlockType.paragraph: ('Normal text', '0'),
    BlockType.heading1: ('Heading 1', '1'),
    BlockType.heading2: ('Heading 2', '2'),
    BlockType.heading3: ('Heading 3', '3'),
    BlockType.codeBlock: ('Code block', 'C'),
  };

  @override
  Widget build(BuildContext context) {
    final types = controller.editor.selectedBlocks.map((b) => b.type).toSet();
    final current = types.length == 1 ? types.single : null;
    final label = types.isEmpty
        ? (controller.editor.selectedTable != null ? 'Table' : 'Image')
        : _labels[current]?.$1 ?? (current == null ? 'Mixed' : 'Normal text');
    final alt =
        defaultTargetPlatform == TargetPlatform.macOS ||
            defaultTargetPlatform == TargetPlatform.iOS
        ? '⌥'
        : 'Alt+';
    return _Dropdown<BlockType>(
      tooltip: 'Text style',
      label: label,
      width: 132,
      initialValue: current,
      onSelected: (type) {
        controller.editor.setBlockType(type);
        editorFocusNode?.requestFocus();
      },
      onCanceled: () => editorFocusNode?.requestFocus(),
      itemBuilder: (context) => [
        for (final MapEntry(key: type, value: (name, key)) in _labels.entries)
          PopupMenuItem(
            value: type,
            child: Row(
              children: [
                Expanded(child: Text(name)),
                const SizedBox(width: 24),
                Text(
                  _shortcut('$alt$key'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The toolbar's dropdown: a rounded, outlined selector showing [label],
/// opening a rounded menu just below it.
class _Dropdown<T> extends StatelessWidget {
  const _Dropdown({
    super.key,
    required this.tooltip,
    required this.label,
    required this.width,
    required this.itemBuilder,
    required this.onSelected,
    this.onCanceled,
    this.initialValue,
  });

  static const _selectorRadius = BorderRadius.all(Radius.circular(8));
  static const _menuRadius = BorderRadius.all(Radius.circular(12));

  final String tooltip;
  final String label;
  final double width;
  final PopupMenuItemBuilder<T> itemBuilder;
  final PopupMenuItemSelected<T> onSelected;
  final PopupMenuCanceled? onCanceled;
  final T? initialValue;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
      // Clips the hover/press highlight to the rounded shape.
      child: ClipRRect(
        borderRadius: _selectorRadius,
        child: PopupMenuButton<T>(
          tooltip: tooltip,
          initialValue: initialValue,
          onSelected: onSelected,
          onCanceled: onCanceled,
          itemBuilder: itemBuilder,
          position: PopupMenuPosition.under,
          offset: const Offset(0, 6),
          constraints: BoxConstraints(minWidth: width),
          shape: RoundedRectangleBorder(
            borderRadius: _menuRadius,
            side: BorderSide(color: colors.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          elevation: 4,
          color: colors.surfaceContainerLow,
          menuPadding: const EdgeInsets.symmetric(vertical: 6),
          child: Container(
            width: width,
            height: 34,
            padding: const EdgeInsets.only(left: 10, right: 2),
            decoration: BoxDecoration(
              borderRadius: _selectorRadius,
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Row(
              children: [
                Expanded(child: Text(label, overflow: TextOverflow.ellipsis)),
                Icon(
                  Icons.expand_more,
                  size: 20,
                  color: colors.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return IconButton(
      icon: Icon(icon),
      tooltip: tooltip,
      isSelected: active,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: active ? colors.secondaryContainer : null,
        foregroundColor: active ? colors.onSecondaryContainer : null,
      ),
    );
  }
}

/// The table button: a grid to pick the size of a new table, or, with the
/// caret in a table, rows, columns, header row and delete.
class _TableMenu extends StatefulWidget {
  const _TableMenu({required this.controller, this.editorFocusNode});

  final EditorController controller;
  final FocusNode? editorFocusNode;

  @override
  State<_TableMenu> createState() => _TableMenuState();
}

class _TableMenuState extends State<_TableMenu> {
  final _menu = MenuController();

  void _run(void Function() action) {
    action();
    widget.editorFocusNode?.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final editor = widget.controller.editor;
    final table = editor.selectedTable;
    final inCell = editor.selectedCell != null;
    final colors = Theme.of(context).colorScheme;

    MenuItemButton item(
      IconData icon,
      String label,
      void Function() action, {
      bool enabled = true,
    }) => MenuItemButton(
      leadingIcon: Icon(icon, size: 20),
      onPressed: enabled ? () => _run(action) : null,
      child: Text(label),
    );

    return MenuAnchor(
      controller: _menu,
      alignmentOffset: const Offset(0, 6),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(colors.surfaceContainerLow),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: colors.outlineVariant),
          ),
        ),
      ),
      menuChildren: table == null
          ? [
              _TableSizePicker(
                onPicked: (rows, columns) {
                  _menu.close();
                  _run(() => editor.insertTable(rows, columns));
                },
              ),
            ]
          : [
              item(
                Icons.vertical_align_top,
                'Insert row above',
                editor.insertTableRow,
                enabled: inCell,
              ),
              item(
                Icons.vertical_align_bottom,
                'Insert row below',
                () => editor.insertTableRow(below: true),
                enabled: inCell,
              ),
              item(
                Icons.border_left,
                'Insert column left',
                editor.insertTableColumn,
                enabled: inCell,
              ),
              item(
                Icons.border_right,
                'Insert column right',
                () => editor.insertTableColumn(after: true),
                enabled: inCell,
              ),
              const Divider(height: 8),
              item(
                Icons.table_rows_outlined,
                'Delete row',
                editor.deleteTableRows,
                enabled: inCell,
              ),
              item(
                Icons.view_column_outlined,
                'Delete column',
                editor.deleteTableColumns,
                enabled: inCell,
              ),
              const Divider(height: 8),
              CheckboxMenuButton(
                value: table.headerRow,
                onChanged: (_) => _run(editor.toggleTableHeaderRow),
                child: const Text('Header row'),
              ),
              item(Icons.delete_outline, 'Delete table', editor.deleteTable),
            ],
      builder: (context, menu, child) => _ToolbarButton(
        icon: Icons.table_chart_outlined,
        tooltip: table == null ? 'Insert table' : 'Table',
        active: table != null,
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}

/// A grid of squares: hover (or drag a finger) to choose how many rows and
/// columns, click to insert.
class _TableSizePicker extends StatefulWidget {
  const _TableSizePicker({required this.onPicked});

  final void Function(int rows, int columns) onPicked;

  @override
  State<_TableSizePicker> createState() => _TableSizePickerState();
}

class _TableSizePickerState extends State<_TableSizePicker> {
  static const _rows = 8;
  static const _columns = 10;
  static const _square = 18.0;
  static const _gap = 3.0;

  int _pickedRows = 1;
  int _pickedColumns = 1;

  void _pointAt(Offset local) {
    final rows = (local.dy / (_square + _gap)).floor() + 1;
    final columns = (local.dx / (_square + _gap)).floor() + 1;
    setState(() {
      _pickedRows = rows.clamp(1, _rows);
      _pickedColumns = columns.clamp(1, _columns);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$_pickedRows × $_pickedColumns table',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            onHover: (event) => _pointAt(event.localPosition),
            child: GestureDetector(
              onTapDown: (details) => _pointAt(details.localPosition),
              onPanUpdate: (details) => _pointAt(details.localPosition),
              onTapUp: (_) => widget.onPicked(_pickedRows, _pickedColumns),
              onPanEnd: (_) => widget.onPicked(_pickedRows, _pickedColumns),
              child: SizedBox(
                key: const ValueKey('table-size-grid'),
                width: _columns * (_square + _gap) - _gap,
                height: _rows * (_square + _gap) - _gap,
                child: Stack(
                  children: [
                    for (var r = 0; r < _rows; r++)
                      for (var c = 0; c < _columns; c++)
                        Positioned(
                          left: c * (_square + _gap),
                          top: r * (_square + _gap),
                          width: _square,
                          height: _square,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: r < _pickedRows && c < _pickedColumns
                                  ? colors.primaryContainer
                                  : colors.surface,
                              border: Border.all(
                                color: r < _pickedRows && c < _pickedColumns
                                    ? colors.primary
                                    : colors.outlineVariant,
                              ),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Separator extends StatelessWidget {
  const _Separator();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 24,
    child: VerticalDivider(width: 12, color: Theme.of(context).dividerColor),
  );
}

/// Asks for a URL and applies it to the selection (or removes the link).
///
/// Input is sanitized with [sanitizeHref]; bare domains like `example.com`
/// get `https://` added.
Future<void> showLinkDialog(
  BuildContext context,
  EditorController controller, {
  FocusNode? refocus,
}) async {
  final editor = controller.editor;
  final current = editor.linkAtSelection;
  final result = await showDialog<_LinkResult>(
    context: context,
    builder: (context) => _LinkDialog(initial: current),
  );
  switch (result) {
    case _LinkResult(:final href):
      editor.setLink(href);
    case null:
      break;
  }
  refocus?.requestFocus();
}

/// `href` null means "remove the link".
class _LinkResult {
  const _LinkResult(this.href);
  final String? href;
}

class _LinkDialog extends StatefulWidget {
  const _LinkDialog({this.initial});

  final String? initial;

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  late final _text = TextEditingController(text: widget.initial ?? '');
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _apply() {
    var input = _text.text.trim();
    if (input.isEmpty) {
      setState(() => _error = 'Enter a URL');
      return;
    }
    final looksLikeDomain =
        !input.contains(':') &&
        !input.startsWith(RegExp(r'[/#?.]')) &&
        input.contains('.');
    if (looksLikeDomain) input = 'https://$input';
    final href = sanitizeHref(input);
    if (href == null) {
      setState(() => _error = 'This kind of link is not allowed');
      return;
    }
    Navigator.of(context).pop(_LinkResult(href));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.initial == null ? 'Add link' : 'Edit link'),
    content: SizedBox(
      width: 360,
      child: TextField(
        controller: _text,
        autofocus: true,
        keyboardType: TextInputType.url,
        decoration: InputDecoration(
          hintText: 'https://example.com',
          errorText: _error,
        ),
        onSubmitted: (_) => _apply(),
      ),
    ),
    actions: [
      if (widget.initial != null)
        TextButton(
          onPressed: () => Navigator.of(context).pop(const _LinkResult(null)),
          child: const Text('Remove'),
        ),
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _apply, child: const Text('Apply')),
    ],
  );
}
