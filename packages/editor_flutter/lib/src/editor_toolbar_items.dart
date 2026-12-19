import 'package:flutter/material.dart';

import 'editor_controller.dart';

/// One entry of [PureEditorToolbar.items]: a built-in tool
/// ([PureEditorTool]), a button of the app's own
/// ([PureEditorToolbarButton]) or any widget ([PureEditorToolbarWidget]).
///
/// ```dart
/// PureEditorToolbar(
///   controller: controller,
///   items: [
///     ...PureEditorToolbar.defaultItems,
///     PureEditorTool.separator,
///     PureEditorToolbarButton(
///       icon: const Icon(Icons.save_outlined),
///       tooltip: 'Save',
///       onPressed: (controller) => save(controller.toHtml()),
///       enabledWhenReadOnly: true,
///     ),
///   ],
/// )
/// ```
sealed class PureEditorToolbarItem {
  const PureEditorToolbarItem();
}

/// The toolbar's own tools. Their icons can be changed with
/// [PureEditorToolbarIcons].
enum PureEditorTool implements PureEditorToolbarItem {
  undo,
  redo,

  /// The paragraph / heading / code block dropdown.
  blockType,

  /// The font dropdown (hidden when the toolbar's fontFamilies is empty).
  fontFamily,

  /// The size dropdown (hidden when fontSizes is empty).
  fontSize,
  bold,
  italic,
  underline,
  strikethrough,
  superscript,
  subscript,
  inlineCode,

  /// Hidden when textColors is empty.
  textColor,

  /// Hidden when highlightColors is empty.
  highlight,
  bulletList,
  numberedList,
  checklist,
  quote,
  outdent,
  indent,

  /// The alignment menu.
  alignment,

  /// Switches the paragraph between left to right and right to left
  /// (Hebrew, Arabic); pressed while it runs right to left.
  textDirection,
  link,
  image,

  /// The table menu.
  table,
  horizontalLine,
  clearFormatting,

  /// Find (and replace); the one tool that stays enabled read-only.
  find,

  /// A thin vertical line between groups. Separators at either end, or
  /// next to each other once hidden tools are left out, are dropped.
  separator,
}

/// A button of the app's own, drawn like the built-in ones.
final class PureEditorToolbarButton extends PureEditorToolbarItem {
  const PureEditorToolbarButton({
    this.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.isActive,
    this.isEnabled,
    this.enabledWhenReadOnly = false,
  });

  final Key? key;

  /// Usually an [Icon]; any widget works (an SVG, say). Coloured through
  /// the [IconTheme], like the built-in icons.
  final Widget icon;
  final String tooltip;
  final void Function(PureEditorController controller) onPressed;

  /// Shown pressed (highlighted) while this returns true. Asked again
  /// whenever the document or selection changes.
  final bool Function(PureEditorController controller)? isActive;

  /// Greyed out while this returns false.
  final bool Function(PureEditorController controller)? isEnabled;

  /// Whether it stays usable while the editor is read-only (a Save or
  /// Print button, say). Otherwise it is greyed out like the editing tools.
  final bool enabledWhenReadOnly;
}

/// Any widget among the toolbar's buttons: a dropdown, a menu, a label.
/// Built again whenever the document or selection changes.
final class PureEditorToolbarWidget extends PureEditorToolbarItem {
  const PureEditorToolbarWidget(
    this.builder, {
    this.enabledWhenReadOnly = false,
  });

  final Widget Function(BuildContext context, PureEditorController controller)
  builder;

  /// Whether it stays usable while the editor is read-only.
  final bool enabledWhenReadOnly;
}

/// The icons the toolbar shows. Pass one with only the icons to change:
///
/// ```dart
/// PureEditorToolbar(
///   controller: controller,
///   icons: const PureEditorToolbarIcons(
///     bold: Icon(MyIcons.bold),
///     italic: Icon(MyIcons.italic),
///   ),
/// )
/// ```
///
/// Each is usually an [Icon] without a size or colour, so the toolbar can
/// size and colour it; any widget works.
@immutable
class PureEditorToolbarIcons {
  const PureEditorToolbarIcons({
    this.undo = const Icon(Icons.undo),
    this.redo = const Icon(Icons.redo),
    this.bold = const Icon(Icons.format_bold),
    this.italic = const Icon(Icons.format_italic),
    this.underline = const Icon(Icons.format_underlined),
    this.strikethrough = const Icon(Icons.format_strikethrough),
    this.superscript = const Icon(Icons.superscript),
    this.subscript = const Icon(Icons.subscript),
    this.inlineCode = const Icon(Icons.code),
    this.textColor = const Icon(Icons.format_color_text),
    this.highlight = const Icon(Icons.border_color_outlined),
    this.bulletList = const Icon(Icons.format_list_bulleted),
    this.numberedList = const Icon(Icons.format_list_numbered),
    this.checklist = const Icon(Icons.checklist),
    this.quote = const Icon(Icons.format_quote),
    this.outdent = const Icon(Icons.format_indent_decrease),
    this.indent = const Icon(Icons.format_indent_increase),
    this.alignLeft = const Icon(Icons.format_align_left),
    this.alignCenter = const Icon(Icons.format_align_center),
    this.alignRight = const Icon(Icons.format_align_right),
    this.justify = const Icon(Icons.format_align_justify),
    this.textDirection = const Icon(Icons.format_textdirection_r_to_l),
    this.link = const Icon(Icons.link),
    this.image = const Icon(Icons.image_outlined),
    this.table = const Icon(Icons.table_chart_outlined),
    this.horizontalLine = const Icon(Icons.horizontal_rule),
    this.clearFormatting = const Icon(Icons.format_clear),
    this.find = const Icon(Icons.search),
    this.hideKeyboard = const Icon(Icons.keyboard_hide_outlined),
    this.expandToolbar = const Icon(Icons.expand_more),
    this.collapseToolbar = const Icon(Icons.expand_less),
  });

  final Widget undo;
  final Widget redo;
  final Widget bold;
  final Widget italic;
  final Widget underline;
  final Widget strikethrough;
  final Widget superscript;
  final Widget subscript;
  final Widget inlineCode;

  /// Drawn above a bar in the current colour.
  final Widget textColor;
  final Widget highlight;
  final Widget bulletList;
  final Widget numberedList;
  final Widget checklist;
  final Widget quote;
  final Widget outdent;
  final Widget indent;

  /// The alignment button shows the current alignment's icon; its menu
  /// shows all four.
  final Widget alignLeft;
  final Widget alignCenter;
  final Widget alignRight;
  final Widget justify;
  final Widget textDirection;
  final Widget link;
  final Widget image;
  final Widget table;
  final Widget horizontalLine;
  final Widget clearFormatting;
  final Widget find;

  /// On phones and tablets, at the toolbar's end.
  final Widget hideKeyboard;
  final Widget expandToolbar;
  final Widget collapseToolbar;
}
