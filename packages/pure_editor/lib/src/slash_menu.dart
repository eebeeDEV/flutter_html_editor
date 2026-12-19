import 'package:flutter/material.dart';

import 'editor_controller.dart';

/// A command in the slash menu, which opens when "/" is typed at the start
/// of a line or after a space. Typing filters the commands by [label] and
/// [keywords]; picking one removes the "/…" and runs [onSelected].
///
/// The editor's own commands (headings, lists, quote, code block, table,
/// picture, line) come first; `PureEditor.slashCommands` adds the app's:
///
/// ```dart
/// PureEditor(
///   controller: controller,
///   slashCommands: [
///     PureEditorSlashCommand(
///       label: 'Date',
///       icon: const Icon(Icons.today),
///       keywords: const ['today', 'time'],
///       onSelected: (controller) =>
///           controller.editor.insertText(DateTime.now().toString()),
///     ),
///   ],
/// )
/// ```
@immutable
class PureEditorSlashCommand {
  const PureEditorSlashCommand({
    required this.label,
    required this.icon,
    required this.onSelected,
    this.keywords = const [],
  });

  /// Shown in the menu, and matched against what is typed after "/".
  final String label;

  /// Usually an [Icon].
  final Widget icon;

  /// More words that find the command (in any language).
  final List<String> keywords;

  /// Runs the command, with the caret where the "/" was.
  final void Function(PureEditorController controller) onSelected;

  /// Whether typing [query] after "/" finds this command.
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return label.toLowerCase().contains(q) ||
        keywords.any((k) => k.toLowerCase().startsWith(q));
  }
}

/// The slash menu's list: [commands] with [selected] highlighted, or
/// [noResults] when none match. Never takes focus: the editor keeps the
/// caret and handles the keys.
class SlashMenuView extends StatefulWidget {
  const SlashMenuView({
    super.key,
    required this.commands,
    required this.selected,
    required this.noResults,
    required this.onSelected,
    required this.onHover,
  });

  final List<PureEditorSlashCommand> commands;
  final int selected;
  final String noResults;
  final ValueChanged<int> onSelected;
  final ValueChanged<int> onHover;

  /// The menu's width and its largest height.
  static const width = 240.0;
  static const maxHeight = 300.0;

  @override
  State<SlashMenuView> createState() => _SlashMenuViewState();
}

class _SlashMenuViewState extends State<SlashMenuView> {
  final _selectedKey = GlobalKey();

  @override
  void didUpdateWidget(SlashMenuView old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) {
      // Arrow keys past the visible items scroll the list.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final context = _selectedKey.currentContext;
        if (context != null && context.mounted) {
          Scrollable.ensureVisible(
            context,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          );
          Scrollable.ensureVisible(
            context,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final commands = widget.commands;
    return ExcludeFocus(
      child: Material(
        color: scheme.surfaceContainerLow,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: SlashMenuView.width,
            minWidth: SlashMenuView.width,
            maxHeight: SlashMenuView.maxHeight,
          ),
          child: commands.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    widget.noResults,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView.builder(
                  key: const ValueKey('slash-menu'),
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  itemCount: commands.length,
                  itemBuilder: (context, i) {
                    final command = commands[i];
                    final selected = i == widget.selected;
                    return MouseRegion(
                      key: selected ? _selectedKey : null,
                      onEnter: (_) => widget.onHover(i),
                      child: Semantics(
                        button: true,
                        selected: selected,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => widget.onSelected(i),
                          child: Container(
                            height: 38,
                            margin: const EdgeInsets.symmetric(horizontal: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: selected
                                  ? scheme.secondaryContainer
                                  : null,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                IconTheme.merge(
                                  data: IconThemeData(
                                    size: 20,
                                    color: selected
                                        ? scheme.onSecondaryContainer
                                        : scheme.onSurfaceVariant,
                                  ),
                                  child: command.icon,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    command.label,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: selected
                                          ? scheme.onSecondaryContainer
                                          : null,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
