import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'editor_controller.dart';
import 'editor_dialog.dart';
import 'editor_strings.dart';
import 'editor_toolbar_items.dart';
import 'image_dialog.dart';

/// Formatting toolbar: undo/redo, block type, font and size, bold, italic,
/// underline, strikethrough, code, text colour and highlight, lists,
/// quote, indent, alignment, link, image, table and clear formatting.
/// Buttons light up for the formatting at the caret or selection.
///
/// Which tools show, and in what order, is set by [items], which can also
/// hold buttons and widgets of the app's own; [icons] changes the icons.
///
/// Buttons never take keyboard focus, so the editor keeps its caret and
/// selection while you click them.
///
/// On phones and tablets a button at the end collapses the toolbar to one
/// row that scrolls sideways (see [collapsible]), and another hides the
/// on-screen keyboard while it is showing.
class PureEditorToolbar extends StatefulWidget {
  const PureEditorToolbar({
    super.key,
    required this.controller,
    this.editorFocusNode,
    List<String>? fontFamilies,
    this.fontSizes = defaultFontSizes,
    this.textColors = defaultTextColors,
    this.highlightColors = defaultHighlightColors,
    this.cellColors = defaultCellColors,
    this.borderColors = defaultBorderColors,
    this.backgroundColor,
    this.padding = EdgeInsets.zero,
    this.onImageRequested,
    this.collapsible,
    this.initiallyCollapsed = false,
    this.items = defaultItems,
    this.icons = const PureEditorToolbarIcons(),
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

  /// Every built-in tool, in groups.
  static const defaultItems = <PureEditorToolbarItem>[
    PureEditorTool.undo,
    PureEditorTool.redo,
    PureEditorTool.separator,
    PureEditorTool.blockType,
    PureEditorTool.fontFamily,
    PureEditorTool.fontSize,
    PureEditorTool.separator,
    PureEditorTool.bold,
    PureEditorTool.italic,
    PureEditorTool.underline,
    PureEditorTool.strikethrough,
    PureEditorTool.superscript,
    PureEditorTool.subscript,
    PureEditorTool.inlineCode,
    PureEditorTool.textColor,
    PureEditorTool.highlight,
    PureEditorTool.separator,
    PureEditorTool.bulletList,
    PureEditorTool.numberedList,
    PureEditorTool.checklist,
    PureEditorTool.quote,
    PureEditorTool.outdent,
    PureEditorTool.indent,
    PureEditorTool.alignment,
    PureEditorTool.textDirection,
    PureEditorTool.separator,
    PureEditorTool.link,
    PureEditorTool.image,
    PureEditorTool.table,
    PureEditorTool.horizontalLine,
    PureEditorTool.clearFormatting,
    PureEditorTool.find,
  ];

  /// Sizes (px) offered in the size picker.
  static const defaultFontSizes = <double>[
    10, 12, 14, 16, 18, 20, 24, 28, 32, 40, 48, //
  ];

  /// Colours offered for text: greys, then strong and lighter tones, and
  /// white (for dark highlights and cells).
  static const defaultTextColors = <Color>[
    Color(0xFF5F6368), Color(0xFFC62828), Color(0xFFE65100), //
    Color(0xFFF9A825), Color(0xFF2E7D32), Color(0xFF00838F),
    Color(0xFF1565C0), Color(0xFF6A1B9A), Color(0xFF9AA0A6),
    Color(0xFFE57373), Color(0xFFFFB74D), Color(0xFFFFD54F),
    Color(0xFF81C784), Color(0xFF4DD0E1), Color(0xFF64B5F6),
    Color(0xFFBA68C8), Color(0xFFFFFFFF),
  ];

  /// Colours offered for highlighting: light, so text stays readable, and
  /// black (with white text).
  static const defaultHighlightColors = <Color>[
    Color(0xFFFFF59D), Color(0xFFFFCC80), Color(0xFFF48FB1), //
    Color(0xFFCE93D8), Color(0xFF90CAF9), Color(0xFF80DEEA),
    Color(0xFFC5E1A5), Color(0xFFE0E0E0), Color(0xFF000000),
  ];

  /// Colours offered for table cells: light, so text stays readable, and
  /// black (with white text).
  static const defaultCellColors = <Color>[
    Color(0xFFF1F3F4), Color(0xFFE0E0E0), Color(0xFFFFCDD2), //
    Color(0xFFFFE0B2), Color(0xFFFFF9C4), Color(0xFFC8E6C9),
    Color(0xFFB2EBF2), Color(0xFFBBDEFB), Color(0xFFD1C4E9),
    Color(0xFFF8BBD0), Color(0xFFD7CCC8), Color(0xFFCFD8DC),
    Color(0xFF000000),
  ];

  /// Colours offered for a table's lines: greys first (the light grey of
  /// new tables among them), then darker colours.
  static const defaultBorderColors = <Color>[
    Color(0xFF000000), Color(0xFF5F6368), Color(0xFF9AA0A6), //
    Color(0xFFBFBFBF), Color(0xFFE0E0E0), Color(0xFFC62828),
    Color(0xFFE65100), Color(0xFFF9A825), Color(0xFF2E7D32),
    Color(0xFF00838F), Color(0xFF1565C0), Color(0xFF6A1B9A),
  ];

  final PureEditorController controller;

  /// Font family names for the font picker; empty hides it. Defaults to
  /// [systemFontFamilies], or none on the web.
  final List<String> fontFamilies;

  /// Font sizes (px) for the size picker; empty hides it.
  final List<double> fontSizes;

  /// Swatches in the text colour picker; empty hides it. Only the colour's
  /// red, green and blue are used.
  final List<Color> textColors;

  /// Swatches in the highlight picker; empty hides it.
  final List<Color> highlightColors;

  /// Swatches for a table cell's background, in the table menu; empty
  /// hides that item.
  final List<Color> cellColors;

  /// Swatches for a table's lines, in the table menu's Borders item.
  final List<Color> borderColors;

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

  /// What the toolbar shows, in order: built-in tools ([PureEditorTool],
  /// separators included) and the app's own [PureEditorToolbarButton]s
  /// and [PureEditorToolbarWidget]s. Defaults to [defaultItems].
  final List<PureEditorToolbarItem> items;

  /// The toolbar's icons.
  final PureEditorToolbarIcons icons;

  @override
  State<PureEditorToolbar> createState() => _PureEditorToolbarState();
}

class _PureEditorToolbarState extends State<PureEditorToolbar>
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

  PureEditorController get controller => widget.controller;
  FocusNode? get editorFocusNode => widget.editorFocusNode;
  List<String> get fontFamilies => widget.fontFamilies;
  List<double> get fontSizes => widget.fontSizes;
  List<Color> get textColors => widget.textColors;
  List<Color> get highlightColors => widget.highlightColors;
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
    final strings = PureEditorStrings.of(context);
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
                    icon: widget.icons.hideKeyboard,
                    tooltip: strings.hideKeyboard,
                    onPressed: _hideKeyboard,
                  ),
                ),
              if (collapsible)
                _ToolbarButton(
                  key: const ValueKey('toolbar-collapse'),
                  icon: _collapsed
                      ? widget.icons.expandToolbar
                      : widget.icons.collapseToolbar,
                  tooltip: _collapsed
                      ? strings.showAllTools
                      : strings.collapseToolbar,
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
      listenable: Listenable.merge([controller, controller.find]),
      builder: (context, _) {
        final children = [
          for (final (child, keep) in _items(context)) _greyedOut(child, keep),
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

  /// A tool that edits, greyed out and taking no clicks while read-only;
  /// [keep] keeps it usable.
  Widget _greyedOut(Widget child, bool keep) {
    if (!controller.readOnly || keep || child is _Separator) return child;
    return IgnorePointer(child: Opacity(opacity: 0.38, child: child));
  }

  /// The widgets for [PureEditorToolbar.items], each with whether it stays
  /// usable read-only; hidden tools and extra separators left out.
  List<(Widget, bool)> _items(BuildContext context) {
    final out = <(Widget, bool)>[];
    for (final item in widget.items) {
      final (Widget?, bool) entry = switch (item) {
        PureEditorTool.separator => (const _Separator(), true),
        PureEditorTool tool => (
          _builtIn(context, tool),
          tool == PureEditorTool.find,
        ),
        PureEditorToolbarButton button => (
          _ToolbarButton(
            key: button.key,
            icon: button.icon,
            tooltip: button.tooltip,
            active: button.isActive?.call(controller) ?? false,
            onPressed: button.isEnabled?.call(controller) ?? true
                ? () => button.onPressed(controller)
                : null,
          ),
          button.enabledWhenReadOnly,
        ),
        PureEditorToolbarWidget custom => (
          Builder(builder: (context) => custom.builder(context, controller)),
          custom.enabledWhenReadOnly,
        ),
      };
      final (child, keep) = entry;
      if (child == null) continue;
      // No separator first, or after another one.
      if (child is _Separator && (out.isEmpty || out.last.$1 is _Separator)) {
        continue;
      }
      out.add((child, keep));
    }
    if (out.isNotEmpty && out.last.$1 is _Separator) out.removeLast();
    return out;
  }

  /// A built-in tool, or null when it is hidden (no fonts, say).
  Widget? _builtIn(BuildContext context, PureEditorTool tool) {
    final editor = controller.editor;
    final strings = PureEditorStrings.of(context);
    final icons = widget.icons;
    Widget mark(Widget icon, String label, String keys, Mark m) =>
        _ToolbarButton(
          icon: icon,
          tooltip: '$label (${_shortcut(keys)})',
          active: editor.isMarkActive(m.type),
          onPressed: () => editor.toggleMark(m),
        );
    Widget block(Widget icon, String label, String? keys, BlockType t) =>
        _ToolbarButton(
          icon: icon,
          tooltip: keys == null ? label : '$label (${_shortcut(keys)})',
          active: editor.isBlockTypeActive(t),
          onPressed: () => editor.setBlockType(t),
        );
    final inList = editor.selectedBlocks.any((b) => b.type.isList);
    return switch (tool) {
      PureEditorTool.undo => _ToolbarButton(
        icon: icons.undo,
        tooltip: '${strings.undo} (${_shortcut('Z')})',
        onPressed: editor.canUndo ? editor.undo : null,
      ),
      PureEditorTool.redo => _ToolbarButton(
        icon: icons.redo,
        tooltip: '${strings.redo} (${_shortcut('Shift+Z')})',
        onPressed: editor.canRedo ? editor.redo : null,
      ),
      PureEditorTool.blockType => _BlockTypeMenu(
        controller: controller,
        editorFocusNode: editorFocusNode,
      ),
      PureEditorTool.fontFamily =>
        fontFamilies.isEmpty
            ? null
            : _MarkValueMenu(
                controller: controller,
                editorFocusNode: editorFocusNode,
                type: MarkType.fontFamily,
                tooltip: strings.font,
                width: 140,
                options: [for (final f in fontFamilies) Mark.fontFamily(f)],
                label: (mark) => mark.fontFamily!,
                itemStyle: (mark) => TextStyle(fontFamily: mark.fontFamily),
              ),
      PureEditorTool.fontSize =>
        fontSizes.isEmpty
            ? null
            : _MarkValueMenu(
                controller: controller,
                editorFocusNode: editorFocusNode,
                type: MarkType.fontSize,
                tooltip: strings.fontSize,
                width: 118,
                options: [for (final px in fontSizes) Mark.fontSize(px)],
                label: (mark) =>
                    formatCssPx(mark.fontSize!).replaceAll('px', ''),
              ),
      PureEditorTool.bold => mark(icons.bold, strings.bold, 'B', Mark.bold),
      PureEditorTool.italic => mark(
        icons.italic,
        strings.italic,
        'I',
        Mark.italic,
      ),
      PureEditorTool.underline => mark(
        icons.underline,
        strings.underline,
        'U',
        Mark.underline,
      ),
      PureEditorTool.strikethrough => mark(
        icons.strikethrough,
        strings.strikethrough,
        'Shift+X',
        Mark.strikethrough,
      ),
      PureEditorTool.superscript => mark(
        icons.superscript,
        strings.superscript,
        '.',
        Mark.superscript,
      ),
      PureEditorTool.subscript => mark(
        icons.subscript,
        strings.subscript,
        ',',
        Mark.subscript,
      ),
      PureEditorTool.inlineCode => mark(
        icons.inlineCode,
        strings.inlineCode,
        'E',
        Mark.code,
      ),
      PureEditorTool.textColor =>
        textColors.isEmpty
            ? null
            : _ColorMenu(
                key: const ValueKey('toolbar-text-color'),
                controller: controller,
                editorFocusNode: editorFocusNode,
                type: MarkType.textColor,
                colors: textColors,
                icon: icons.textColor,
              ),
      PureEditorTool.highlight =>
        highlightColors.isEmpty
            ? null
            : _ColorMenu(
                key: const ValueKey('toolbar-highlight'),
                controller: controller,
                editorFocusNode: editorFocusNode,
                type: MarkType.highlight,
                colors: highlightColors,
                icon: icons.highlight,
              ),
      PureEditorTool.bulletList => block(
        icons.bulletList,
        strings.bulletedList,
        'Shift+8',
        BlockType.bulletList,
      ),
      PureEditorTool.numberedList => block(
        icons.numberedList,
        strings.numberedList,
        'Shift+7',
        BlockType.numberedList,
      ),
      PureEditorTool.checklist => KeyedSubtree(
        key: const ValueKey('toolbar-checklist'),
        child: block(
          icons.checklist,
          strings.checklist,
          null,
          BlockType.checkList,
        ),
      ),
      PureEditorTool.quote => block(
        icons.quote,
        strings.quote,
        'Shift+9',
        BlockType.quote,
      ),
      PureEditorTool.outdent => _ToolbarButton(
        icon: icons.outdent,
        tooltip: '${strings.decreaseIndent} (Shift+Tab)',
        onPressed: inList ? editor.outdent : null,
      ),
      PureEditorTool.indent => _ToolbarButton(
        icon: icons.indent,
        tooltip: '${strings.increaseIndent} (Tab)',
        onPressed: inList ? editor.indent : null,
      ),
      PureEditorTool.alignment => _AlignmentMenu(
        controller: controller,
        editorFocusNode: editorFocusNode,
        icons: icons,
      ),
      PureEditorTool.textDirection => _ToolbarButton(
        key: const ValueKey('toolbar-text-direction'),
        icon: icons.textDirection,
        tooltip: strings.rightToLeft,
        active: editor.direction == BlockDirection.rtl,
        onPressed: editor.selectedBlocks.isEmpty
            ? null
            : () {
                editor.toggleDirection();
                editorFocusNode?.requestFocus();
              },
      ),
      PureEditorTool.link => _ToolbarButton(
        icon: icons.link,
        tooltip: '${strings.link} (${_shortcut('K')})',
        active: editor.isMarkActive(MarkType.link),
        onPressed: () =>
            showLinkDialog(context, controller, refocus: editorFocusNode),
      ),
      PureEditorTool.image => _ToolbarButton(
        icon: icons.image,
        tooltip: editor.selectedImage == null
            ? strings.insertImage
            : strings.editImage,
        active: editor.selectedImage != null,
        onPressed:
            onImageRequested ??
            () =>
                showImageDialog(context, controller, refocus: editorFocusNode),
      ),
      PureEditorTool.table => _TableMenu(
        controller: controller,
        editorFocusNode: editorFocusNode,
        cellColors: widget.cellColors,
        borderColors: widget.borderColors,
        icon: icons.table,
      ),
      PureEditorTool.horizontalLine => _ToolbarButton(
        key: const ValueKey('toolbar-divider'),
        icon: icons.horizontalLine,
        tooltip: strings.horizontalLine,
        onPressed: editor.insertDivider,
      ),
      PureEditorTool.clearFormatting => _ToolbarButton(
        icon: icons.clearFormatting,
        tooltip: '${strings.clearFormatting} (${_shortcut(r'\')})',
        onPressed: editor.clearFormatting,
      ),
      PureEditorTool.find => _ToolbarButton(
        key: const ValueKey('toolbar-find'),
        icon: icons.find,
        tooltip: controller.readOnly
            ? '${strings.find} (${_shortcut('F')})'
            : '${strings.findAndReplace} (${_shortcut('F')})',
        active: controller.find.isOpen,
        onPressed: () => controller.find.isOpen
            ? controller.find.close()
            : controller.find.open(),
      ),
      PureEditorTool.separator => const _Separator(),
    };
  }
}

bool get _isApple =>
    defaultTargetPlatform == TargetPlatform.macOS ||
    defaultTargetPlatform == TargetPlatform.iOS;

String _shortcut(String keys) =>
    _isApple ? '⌘${keys.replaceAll('Shift+', '⇧')}' : 'Ctrl+$keys';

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

  final PureEditorController controller;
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
    final strings = PureEditorStrings.of(context);
    final current = mixed
        ? ''
        : (mark == null ? strings.defaultOption : label(mark));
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
            strings.defaultOption,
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

  final PureEditorController controller;
  final FocusNode? editorFocusNode;

  static Map<BlockType, (String, String?)> _labels(PureEditorStrings strings) =>
      {
        BlockType.paragraph: (strings.normalText, '0'),
        BlockType.heading1: (strings.heading(1), '1'),
        BlockType.heading2: (strings.heading(2), '2'),
        BlockType.heading3: (strings.heading(3), '3'),
        BlockType.codeBlock: (strings.codeBlock, 'C'),
        BlockType.caption: (strings.caption, null),
      };

  @override
  Widget build(BuildContext context) {
    final strings = PureEditorStrings.of(context);
    final labels = _labels(strings);
    final types = controller.editor.selectedBlocks.map((b) => b.type).toSet();
    final current = types.length == 1 ? types.single : null;
    final label = types.isEmpty
        ? (controller.editor.selectedTable != null
              ? strings.table
              : strings.image)
        : labels[current]?.$1 ??
              (current == null ? strings.mixed : strings.normalText);
    final alt =
        defaultTargetPlatform == TargetPlatform.macOS ||
            defaultTargetPlatform == TargetPlatform.iOS
        ? '⌥'
        : 'Alt+';
    return _Dropdown<BlockType>(
      tooltip: strings.textStyle,
      label: label,
      width: 132,
      initialValue: current,
      onSelected: (type) {
        controller.editor.setBlockType(type);
        editorFocusNode?.requestFocus();
      },
      onCanceled: () => editorFocusNode?.requestFocus(),
      itemBuilder: (context) => [
        for (final MapEntry(key: type, value: (name, key)) in labels.entries)
          PopupMenuItem(
            value: type,
            child: Row(
              children: [
                Expanded(child: Text(name)),
                if (key != null) ...[
                  const SizedBox(width: 24),
                  Text(
                    _shortcut('$alt$key'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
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
            // Screen readers: the tooltip names it, this is its value.
            child: Semantics(
              value: label,
              child: ExcludeSemantics(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(label, overflow: TextOverflow.ellipsis),
                    ),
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
    this.bar,
  });

  final Widget icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool active;

  /// A colour bar under the icon (the text colour and highlight buttons),
  /// outlined so white and light colours show.
  final Color? bar;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final bar = this.bar;
    return IconButton(
      icon: bar == null
          ? icon
          : SizedBox(
              width: 24,
              height: 24,
              child: Stack(
                children: [
                  Align(
                    alignment: Alignment.topCenter,
                    child: IconTheme.merge(
                      data: const IconThemeData(size: 19),
                      child: icon,
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      width: 20,
                      height: 4,
                      decoration: BoxDecoration(
                        color: bar,
                        border: Border.all(
                          color: colors.outline.withValues(alpha: 0.5),
                          width: 0.5,
                        ),
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  ),
                ],
              ),
            ),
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

/// The text colour or highlight button: a grid of swatches plus "Default"
/// (no colour). Applies to the selection, or with a caret to the text
/// typed next. The bar under its icon shows the current colour.
class _ColorMenu extends StatefulWidget {
  const _ColorMenu({
    super.key,
    required this.controller,
    required this.editorFocusNode,
    required this.type,
    required this.colors,
    required this.icon,
  });

  final PureEditorController controller;
  final FocusNode? editorFocusNode;

  /// [MarkType.textColor] or [MarkType.highlight].
  final MarkType type;
  final List<Color> colors;
  final Widget icon;

  @override
  State<_ColorMenu> createState() => _ColorMenuState();
}

class _ColorMenuState extends State<_ColorMenu> {
  final _menu = MenuController();

  bool get _isText => widget.type == MarkType.textColor;

  void _pick(Color? color) {
    _menu.close();
    final editor = widget.controller.editor;
    if (color == null) {
      editor.removeMarkType(widget.type);
    } else {
      final rgb = color.toARGB32() & 0xFFFFFF;
      editor.applyMark(_isText ? Mark.textColor(rgb) : Mark.highlight(rgb));
    }
    widget.editorFocusNode?.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (:mark, :mixed) = widget.controller.editor.markOfType(widget.type);
    final current = mark?.rgb;
    final strings = PureEditorStrings.of(context);
    return MenuAnchor(
      controller: _menu,
      alignmentOffset: const Offset(0, 6),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerLow),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: scheme.outlineVariant),
          ),
        ),
      ),
      menuChildren: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextButton.icon(
                key: const ValueKey('color-default'),
                icon: Icon(
                  _isText ? Icons.format_color_reset : Icons.block,
                  size: 18,
                ),
                label: Text(
                  _isText ? strings.defaultColour : strings.noHighlight,
                ),
                style: TextButton.styleFrom(
                  textStyle: TextStyle(
                    fontWeight: !mixed && current == null
                        ? FontWeight.w700
                        : null,
                  ),
                ),
                onPressed: () => _pick(null),
              ),
              const SizedBox(height: 4),
              _SwatchGrid(
                colors: widget.colors,
                current: current,
                onPick: _pick,
              ),
            ],
          ),
        ),
      ],
      builder: (context, menu, child) => _ToolbarButton(
        icon: widget.icon,
        tooltip: _isText ? strings.textColour : strings.highlight,
        bar: current != null
            ? Color(0xFF000000 | current)
            : mixed
            ? scheme.outlineVariant
            : _isText
            ? (theme.textTheme.bodyMedium?.color ?? scheme.onSurface)
            : Colors.transparent,
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}

/// Colour swatches in rows of eight, the [current] one marked.
class _SwatchGrid extends StatelessWidget {
  const _SwatchGrid({
    required this.colors,
    required this.current,
    required this.onPick,
  });

  final List<Color> colors;

  /// 0xRRGGBB, or null.
  final int? current;
  final ValueChanged<Color> onPick;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 8 * 30,
    child: Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final color in colors)
          _Swatch(
            color: color,
            selected: color.toARGB32() & 0xFFFFFF == current,
            onTap: () => onPick(color),
          ),
      ],
    ),
  );
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hex = (color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
    return Tooltip(
      message: '#$hex',
      waitDuration: const Duration(milliseconds: 600),
      // Screen readers: which one is chosen.
      child: Semantics(
        selected: selected,
        child: InkWell(
          key: ValueKey('color-swatch-$hex'),
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? scheme.primary : scheme.outlineVariant,
                width: selected ? 2.5 : 1,
              ),
            ),
            child: selected
                ? Icon(
                    Icons.check,
                    size: 14,
                    color: color.computeLuminance() > 0.5
                        ? Colors.black87
                        : Colors.white,
                  )
                : null,
          ),
        ),
      ),
    );
  }
}

/// Left / center / right / justify for the selected text blocks. The
/// button shows the current alignment.
class _AlignmentMenu extends StatelessWidget {
  const _AlignmentMenu({
    required this.controller,
    this.editorFocusNode,
    required this.icons,
  });

  final PureEditorController controller;
  final FocusNode? editorFocusNode;
  final PureEditorToolbarIcons icons;

  List<
    (
      BlockAlignment,
      Widget,
      String Function(PureEditorStrings),
      LogicalKeyboardKey,
    )
  >
  get _options => [
    (
      BlockAlignment.left,
      icons.alignLeft,
      (PureEditorStrings s) => s.alignLeft,
      LogicalKeyboardKey.keyL,
    ),
    (
      BlockAlignment.center,
      icons.alignCenter,
      (PureEditorStrings s) => s.center,
      LogicalKeyboardKey.keyE,
    ),
    (
      BlockAlignment.right,
      icons.alignRight,
      (PureEditorStrings s) => s.alignRight,
      LogicalKeyboardKey.keyR,
    ),
    (
      BlockAlignment.justify,
      icons.justify,
      (PureEditorStrings s) => s.justify,
      LogicalKeyboardKey.keyJ,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final editor = controller.editor;
    final scheme = Theme.of(context).colorScheme;
    final current = editor.alignment;
    // The start side shows as left, or right in right-to-left text.
    final shown = current == BlockAlignment.start
        ? (editor.direction == BlockDirection.rtl
              ? BlockAlignment.right
              : BlockAlignment.left)
        : current;
    final enabled = editor.selectedBlocks.isNotEmpty;
    final strings = PureEditorStrings.of(context);
    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerLow),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: scheme.outlineVariant),
          ),
        ),
      ),
      menuChildren: [
        // A fixed width: the browser can measure the menu too narrow for
        // its labels and shortcut symbols.
        for (final (alignment, icon, label, key) in _options)
          SizedBox(
            width: 210,
            child: MenuItemButton(
              key: ValueKey('align-${alignment.name}'),
              leadingIcon: IconTheme.merge(
                data: const IconThemeData(size: 20),
                child: icon,
              ),
              // Only shown here; the editor handles the keys itself.
              shortcut: SingleActivator(
                key,
                shift: true,
                meta: _isApple,
                control: !_isApple,
              ),
              onPressed: () {
                editor.setAlignment(alignment);
                editorFocusNode?.requestFocus();
              },
              child: Text(
                label(strings),
                softWrap: false,
                style: TextStyle(
                  fontWeight: alignment == shown ? FontWeight.w700 : null,
                ),
              ),
            ),
          ),
      ],
      builder: (context, menu, child) => _ToolbarButton(
        key: const ValueKey('toolbar-align'),
        icon: _options
            .firstWhere((o) => o.$1 == (shown ?? BlockAlignment.left))
            .$2,
        tooltip: strings.alignment,
        active: current != null && current != BlockAlignment.start,
        onPressed: enabled
            ? () => menu.isOpen ? menu.close() : menu.open()
            : null,
      ),
    );
  }
}

/// The table button: a grid to pick the size of a new table, or, with the
/// caret in a table, rows, columns, header row and delete.
class _TableMenu extends StatefulWidget {
  const _TableMenu({
    required this.controller,
    this.editorFocusNode,
    this.cellColors = const [],
    this.borderColors = const [],
    required this.icon,
  });

  final PureEditorController controller;
  final FocusNode? editorFocusNode;
  final List<Color> cellColors;
  final List<Color> borderColors;
  final Widget icon;

  @override
  State<_TableMenu> createState() => _TableMenuState();
}

class _TableMenuState extends State<_TableMenu> {
  final _menu = MenuController();

  void _run(void Function() action) {
    action();
    widget.editorFocusNode?.requestFocus();
  }

  Widget _cellColors(Editor editor) {
    final current = editor.cellBackground;
    void pick(Color? color) {
      _menu.close();
      _run(
        () => editor.setCellBackground(
          color == null ? null : color.toARGB32() & 0xFFFFFF,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextButton.icon(
            key: const ValueKey('cell-color-none'),
            icon: const Icon(Icons.block, size: 18),
            label: Text(PureEditorStrings.of(context).noColour),
            onPressed: () => pick(null),
          ),
          const SizedBox(height: 4),
          _SwatchGrid(
            colors: widget.cellColors,
            current: current,
            onPick: pick,
          ),
        ],
      ),
    );
  }

  /// The table's lines: none, thin, medium or thick, their colour and
  /// how round the outer corners are.
  Widget _borders(Editor editor, TableBlock table) {
    void apply({double? width, int? color, double? radius}) {
      _menu.close();
      _run(
        () => editor.setTableBorder(width: width, color: color, radius: radius),
      );
    }

    final colors = Theme.of(context).colorScheme;
    final strings = PureEditorStrings.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              for (final (width, label) in [
                (0.0, strings.none),
                (1.0, strings.borderThin),
                (2.0, strings.borderMedium),
                (3.0, strings.borderThick),
              ])
                _BorderWidthChoice(
                  key: ValueKey('border-width-${width.toInt()}'),
                  width: width,
                  label: label,
                  selected: table.borderWidth == width,
                  color: colors.onSurface,
                  selectedColor: colors.primary,
                  onTap: () => apply(width: width),
                ),
            ],
          ),
          if (widget.borderColors.isNotEmpty) ...[
            const SizedBox(height: 10),
            _SwatchGrid(
              colors: widget.borderColors,
              current: table.hasBorder ? table.borderColor : null,
              // Choosing a colour for a table without lines gives it thin
              // ones.
              onPick: (color) => apply(
                color: color.toARGB32() & 0xFFFFFF,
                width: table.hasBorder ? null : 1,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(strings.corners, style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              for (final (radius, label) in [
                (0.0, strings.none),
                (4.0, 'S'),
                (8.0, 'M'),
                (12.0, 'L'),
                (16.0, 'XL'),
              ])
                _CornerChoice(
                  key: ValueKey('corner-radius-${radius.toInt()}'),
                  radius: radius,
                  label: label,
                  selected: table.cornerRadius == radius,
                  color: colors.onSurface,
                  selectedColor: colors.primary,
                  onTap: () => apply(radius: radius),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editor = widget.controller.editor;
    final table = editor.selectedTable;
    final inCell = editor.selectedCell != null;
    final colors = Theme.of(context).colorScheme;
    final strings = PureEditorStrings.of(context);

    MenuItemButton item(
      IconData icon,
      String label,
      void Function() action, {
      bool enabled = true,
      Key? key,
    }) => MenuItemButton(
      key: key,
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
                strings.insertRowAbove,
                editor.insertTableRow,
                enabled: inCell,
              ),
              item(
                Icons.vertical_align_bottom,
                strings.insertRowBelow,
                () => editor.insertTableRow(below: true),
                enabled: inCell,
              ),
              item(
                Icons.border_left,
                strings.insertColumnLeft,
                editor.insertTableColumn,
                enabled: inCell,
              ),
              item(
                Icons.border_right,
                strings.insertColumnRight,
                () => editor.insertTableColumn(after: true),
                enabled: inCell,
              ),
              const Divider(height: 8),
              item(
                Icons.table_rows_outlined,
                strings.deleteRow,
                editor.deleteTableRows,
                enabled: inCell,
              ),
              item(
                Icons.view_column_outlined,
                strings.deleteColumn,
                editor.deleteTableColumns,
                enabled: inCell,
              ),
              const Divider(height: 8),
              item(
                Icons.call_merge,
                strings.mergeCells,
                editor.mergeCells,
                enabled: editor.canMergeCells,
                key: const ValueKey('table-merge'),
              ),
              item(
                Icons.call_split,
                strings.splitCell,
                editor.splitCells,
                enabled: editor.canSplitCells,
                key: const ValueKey('table-split'),
              ),
              if (widget.cellColors.isNotEmpty)
                SubmenuButton(
                  key: const ValueKey('table-cell-color'),
                  leadingIcon: const Icon(Icons.format_color_fill, size: 20),
                  // No submenu (so the item is disabled) outside a cell.
                  menuChildren: inCell ? [_cellColors(editor)] : const [],
                  child: Text(strings.cellColour),
                ),
              SubmenuButton(
                key: const ValueKey('table-vertical-align'),
                leadingIcon: const Icon(Icons.vertical_align_center, size: 20),
                // No submenu (so the item is disabled) outside a cell.
                menuChildren: [
                  if (inCell)
                    for (final (align, icon, label) in [
                      (
                        CellVerticalAlign.top,
                        Icons.vertical_align_top,
                        strings.alignTop,
                      ),
                      (
                        CellVerticalAlign.middle,
                        Icons.vertical_align_center,
                        strings.alignMiddle,
                      ),
                      (
                        CellVerticalAlign.bottom,
                        Icons.vertical_align_bottom,
                        strings.alignBottom,
                      ),
                    ])
                      RadioMenuButton<CellVerticalAlign?>(
                        key: ValueKey('vertical-align-${align.name}'),
                        value: align,
                        groupValue: editor.cellVerticalAlign,
                        toggleable: false,
                        onChanged: (_) =>
                            _run(() => editor.setCellVerticalAlign(align)),
                        trailingIcon: Icon(icon, size: 18),
                        child: Text(label),
                      ),
                ],
                child: Text(strings.verticalAlignment),
              ),
              SubmenuButton(
                key: const ValueKey('table-cell-padding'),
                leadingIcon: const Icon(Icons.padding_outlined, size: 20),
                menuChildren: [
                  for (final (padding, label) in [
                    (null, strings.defaultOption),
                    (0.0, strings.none),
                    (4.0, '${strings.paddingSmall} (4px)'),
                    (8.0, '${strings.paddingMedium} (8px)'),
                    (12.0, '${strings.paddingLarge} (12px)'),
                    (16.0, '${strings.paddingExtraLarge} (16px)'),
                  ])
                    RadioMenuButton<double?>(
                      key: ValueKey(
                        'cell-padding-${padding?.toInt() ?? 'default'}',
                      ),
                      value: padding,
                      groupValue: table.cellPadding,
                      toggleable: false,
                      onChanged: (_) =>
                          _run(() => editor.setTableCellPadding(padding)),
                      child: Text(label),
                    ),
                ],
                child: Text(strings.cellPadding),
              ),
              SubmenuButton(
                key: const ValueKey('table-borders'),
                leadingIcon: const Icon(Icons.border_all, size: 20),
                menuChildren: [_borders(editor, table)],
                child: Text(strings.borders),
              ),
              const Divider(height: 8),
              CheckboxMenuButton(
                value: table.headerRow,
                onChanged: (_) => _run(editor.toggleTableHeaderRow),
                child: Text(strings.headerRow),
              ),
              item(
                Icons.delete_outline,
                strings.deleteTable,
                editor.deleteTable,
              ),
            ],
      builder: (context, menu, child) => _ToolbarButton(
        icon: widget.icon,
        tooltip: table == null ? strings.insertTable : strings.table,
        active: table != null,
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}

/// One of the border widths in the Borders item: a sample line (dashed
/// for none) over its name.
class _BorderWidthChoice extends StatelessWidget {
  const _BorderWidthChoice({
    super.key,
    required this.width,
    required this.label,
    required this.selected,
    required this.color,
    required this.selectedColor,
    required this.onTap,
  });

  final double width;
  final String label;
  final bool selected;
  final Color color;
  final Color selectedColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(6),
    onTap: onTap,
    child: Container(
      width: 58,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: selected ? selectedColor : color.withValues(alpha: 0.2),
          width: selected ? 2 : 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 32,
            height: 10,
            child: CustomPaint(
              painter: _LineSample(width: width, color: color),
            ),
          ),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 12)),
        ],
      ),
    ),
  );
}

/// One of the corner sizes in the Borders item: a sample corner over its
/// name.
class _CornerChoice extends StatelessWidget {
  const _CornerChoice({
    super.key,
    required this.radius,
    required this.label,
    required this.selected,
    required this.color,
    required this.selectedColor,
    required this.onTap,
  });

  final double radius;
  final String label;
  final bool selected;
  final Color color;
  final Color selectedColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: radius == 0
        ? PureEditorStrings.of(context).squareCorners
        : PureEditorStrings.of(context).roundCorners(radius.toInt()),
    child: InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        width: 44,
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? selectedColor : color.withValues(alpha: 0.2),
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // The top-left corner of a box with that radius.
            SizedBox(
              width: 22,
              height: 16,
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  maxWidth: 40,
                  maxHeight: 40,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(radius),
                      border: Border.all(color: color, width: 1.5),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
    ),
  );
}

class _LineSample extends CustomPainter {
  _LineSample({required this.width, required this.color});

  final double width;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    if (width == 0) {
      final paint = Paint()..color = color.withValues(alpha: 0.4);
      for (var x = 0.0; x < size.width; x += 6) {
        canvas.drawRect(Rect.fromLTWH(x, y - 0.5, 3, 1), paint);
      }
      return;
    }
    canvas.drawRect(
      Rect.fromLTWH(0, y - width / 2, size.width, width),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_LineSample old) =>
      old.width != width || old.color != color;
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

  /// The size one step bigger ([by] 1) or smaller (-1), for screen
  /// readers: a column, then a row, keeping it about square.
  (int, int) _stepped(int by) {
    var rows = _pickedRows;
    var columns = _pickedColumns;
    if (by > 0) {
      if (columns <= rows && columns < _columns) {
        columns++;
      } else if (rows < _rows) {
        rows++;
      } else if (columns < _columns) {
        columns++;
      }
    } else {
      if (rows >= columns && rows > 1) {
        rows--;
      } else if (columns > 1) {
        columns--;
      } else if (rows > 1) {
        rows--;
      }
    }
    return (rows, columns);
  }

  void _step(int by) {
    final (rows, columns) = _stepped(by);
    setState(() {
      _pickedRows = rows;
      _pickedColumns = columns;
    });
  }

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
    final strings = PureEditorStrings.of(context);
    final bigger = _stepped(1);
    final smaller = _stepped(-1);
    final canGrow = bigger != (_pickedRows, _pickedColumns);
    final canShrink = smaller != (_pickedRows, _pickedColumns);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Text(
              strings.tableSize(_pickedRows, _pickedColumns),
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
          const SizedBox(height: 8),
          Semantics(
            label: strings.insertTable,
            value: strings.tableSize(_pickedRows, _pickedColumns),
            increasedValue: canGrow
                ? strings.tableSize(bigger.$1, bigger.$2)
                : null,
            decreasedValue: canShrink
                ? strings.tableSize(smaller.$1, smaller.$2)
                : null,
            onIncrease: canGrow ? () => _step(1) : null,
            onDecrease: canShrink ? () => _step(-1) : null,
            onTap: () => widget.onPicked(_pickedRows, _pickedColumns),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              onHover: (event) => _pointAt(event.localPosition),
              child: GestureDetector(
                excludeFromSemantics: true,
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
  PureEditorController controller, {
  FocusNode? refocus,
}) async {
  final editor = controller.editor;
  final current = editor.linkAtSelection;
  // The dialog opens above the app: it gets the texts of where it opens.
  final strings = PureEditorStrings.of(context);
  final result = await showDialog<_LinkResult>(
    context: context,
    builder: (context) => PureEditorStringsScope(
      strings: strings,
      child: _LinkDialog(initial: current),
    ),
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
    final strings = PureEditorStrings.of(context);
    if (input.isEmpty) {
      setState(() => _error = strings.enterLinkAddress);
      return;
    }
    final looksLikeDomain =
        !input.contains(':') &&
        !input.startsWith(RegExp(r'[/#?.]')) &&
        input.contains('.');
    if (looksLikeDomain) input = 'https://$input';
    final href = sanitizeHref(input);
    if (href == null) {
      setState(() => _error = strings.linkNotAllowed);
      return;
    }
    Navigator.of(context).pop(_LinkResult(href));
  }

  @override
  Widget build(BuildContext context) {
    final strings = PureEditorStrings.of(context);
    return EditorDialog(
      title: widget.initial == null ? strings.addLink : strings.editLink,
      content: EditorField(
        label: strings.linkAddress,
        child: TextField(
          controller: _text,
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            hintText: 'https://example.com',
            errorText: _error,
          ),
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          onSubmitted: (_) => _apply(),
        ),
      ),
      actions: [
        if (widget.initial != null) ...[
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(const _LinkResult(null)),
            child: Text(strings.removeLink),
          ),
          const Spacer(),
        ],
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(strings.cancel),
        ),
        FilledButton(onPressed: _apply, child: Text(strings.apply)),
      ],
    );
  }
}
