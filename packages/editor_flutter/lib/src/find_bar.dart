import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'editor_strings.dart';
import 'find_controller.dart';

/// The find and replace bar: a search field with the match count, match
/// case and whole word toggles, previous / next, and (opened with the
/// chevron, or with ⌥⌘F / Ctrl+H) a replace row.
///
/// [PureEditor] shows one over its top edge while [FindController.isOpen];
/// an app can also place its own.
///
/// Keys in the fields: Enter goes to the next match (in the replace field,
/// replaces it), Shift+Enter to the previous one, Escape closes the bar.
class FindBar extends StatefulWidget {
  const FindBar({
    super.key,
    required this.controller,
    this.onClose,
    this.canReplace = true,
  });

  final FindController controller;

  /// Whether the bar offers replacing (not in a read-only editor).
  final bool canReplace;

  /// Called after the bar closes itself (Escape or its close button), for
  /// example to give the keyboard focus back to the editor.
  final VoidCallback? onClose;

  @override
  State<FindBar> createState() => _FindBarState();
}

class _FindBarState extends State<FindBar> {
  late final _query = TextEditingController(text: widget.controller.query);
  final _replacement = TextEditingController();
  final _queryFocus = FocusNode(debugLabel: 'find');
  final _replaceFocus = FocusNode(debugLabel: 'replace');
  int _openRequest = -1;

  /// "Replaced 12" after Replace all, until the search or the document
  /// changes.
  String? _notice;
  Object? _noticeDocument;

  FindController get _find => widget.controller;

  @override
  void initState() {
    super.initState();
    _find.addListener(_onFindChanged);
    _query.addListener(() {
      if (_find.query != _query.text) {
        _notice = null;
        _find.query = _query.text;
      }
    });
    _onFindChanged();
  }

  @override
  void didUpdateWidget(FindBar old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onFindChanged);
      widget.controller.addListener(_onFindChanged);
    }
  }

  void _onFindChanged() {
    if (_find.query != _query.text) {
      _query.value = TextEditingValue(
        text: _find.query,
        selection: TextSelection.collapsed(offset: _find.query.length),
      );
    }
    if (_find.openRequest != _openRequest) {
      _openRequest = _find.openRequest;
      // Opened (again): type a new search right away.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final focus =
            widget.canReplace && _find.showReplace && _query.text.isNotEmpty
            ? _replaceFocus
            : _queryFocus;
        focus.requestFocus();
        final field = focus == _queryFocus ? _query : _replacement;
        field.selection = TextSelection(
          baseOffset: 0,
          extentOffset: field.text.length,
        );
      });
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _find.removeListener(_onFindChanged);
    _query.dispose();
    _replacement.dispose();
    _queryFocus.dispose();
    _replaceFocus.dispose();
    super.dispose();
  }

  void _close() {
    _find.close();
    widget.onClose?.call();
  }

  void _replaceOne() {
    _notice = null;
    _find.replace(_replacement.text);
  }

  void _replaceAll() {
    final count = _find.replaceAll(_replacement.text);
    setState(() {
      _notice = PureEditorStrings.of(context).replaced(count);
      _noticeDocument = _find.editor.document;
    });
  }

  Map<ShortcutActivator, VoidCallback> _keys({required bool replace}) => {
    const SingleActivator(LogicalKeyboardKey.enter): replace
        ? _replaceOne
        : _find.next,
    const SingleActivator(LogicalKeyboardKey.enter, shift: true):
        _find.previous,
    const SingleActivator(LogicalKeyboardKey.escape): _close,
    // As in the editor, so they work while typing a search.
    SingleActivator(LogicalKeyboardKey.keyG, meta: _apple, control: !_apple):
        _find.next,
    SingleActivator(
      LogicalKeyboardKey.keyG,
      meta: _apple,
      control: !_apple,
      shift: true,
    ): _find.previous,
  };

  static bool get _apple =>
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = PureEditorStrings.of(context);
    final count = _find.matches.length;
    final current = _find.currentIndex;
    final hasQuery = _find.query.isNotEmpty;
    final notice = identical(_noticeDocument, _find.editor.document)
        ? _notice
        : null;
    final status =
        notice ??
        (!hasQuery
            ? ''
            : count == 0
            ? strings.noResults
            : current == null
            ? '$count'
            : strings.matchPosition(current + 1, count));
    const dense = InputDecoration(
      isDense: true,
      border: OutlineInputBorder(),
      contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 9),
    );

    Widget field(
      TextEditingController controller,
      FocusNode focus,
      String hint,
      Key key, {
      required bool replace,
      Widget? suffix,
    }) => Expanded(
      child: CallbackShortcuts(
        bindings: _keys(replace: replace),
        child: TextField(
          key: key,
          controller: controller,
          focusNode: focus,
          // Enter from a phone's keyboard arrives as a submit, not a key.
          textInputAction: replace
              ? TextInputAction.done
              : TextInputAction.search,
          onSubmitted: (_) => replace ? _replaceOne() : _find.next(),
          // Keep the focus (and the keyboard) for the next Enter.
          onEditingComplete: () {},
          style: const TextStyle(fontSize: 14),
          decoration: dense.copyWith(
            hintText: hint,
            suffixIcon: suffix,
            suffixIconConstraints: const BoxConstraints(minHeight: 0),
          ),
        ),
      ),
    );

    Widget toggle(
      String label,
      String tooltip,
      bool value,
      ValueChanged<bool> onChanged,
      Key key, {
      TextStyle? style,
    }) => Tooltip(
      message: tooltip,
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(4),
        onTap: () {
          _notice = null;
          onChanged(!value);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
          decoration: BoxDecoration(
            color: value ? theme.colorScheme.primaryContainer : null,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(label, style: style ?? const TextStyle(fontSize: 13)),
        ),
      ),
    );

    Widget button(
      IconData icon,
      String tooltip,
      VoidCallback? onPressed,
      Key key,
    ) => IconButton(
      key: key,
      icon: Icon(icon, size: 20),
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      onPressed: onPressed,
    );

    final replacing = widget.canReplace && _find.showReplace;
    final findRow = Row(
      children: [
        if (!widget.canReplace)
          const SizedBox(width: 8)
        else
          button(
            _find.showReplace ? Icons.expand_more : Icons.chevron_right,
            _find.showReplace ? strings.hideReplace : strings.showReplace,
            () => _find.showReplace = !_find.showReplace,
            const ValueKey('find-toggle-replace'),
          ),
        field(
          _query,
          _queryFocus,
          strings.findHint,
          const ValueKey('find-field'),
          replace: false,
          suffix: Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (status.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      status,
                      key: const ValueKey('find-status'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: count == 0 && notice == null
                            ? theme.colorScheme.error
                            : null,
                      ),
                    ),
                  ),
                toggle(
                  'Aa',
                  strings.matchCase,
                  _find.matchCase,
                  (v) => _find.matchCase = v,
                  const ValueKey('find-match-case'),
                ),
                const SizedBox(width: 2),
                toggle(
                  'ab',
                  strings.wholeWord,
                  _find.wholeWord,
                  (v) => _find.wholeWord = v,
                  const ValueKey('find-whole-word'),
                  style: const TextStyle(
                    fontSize: 13,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ],
            ),
          ),
        ),
        button(
          Icons.keyboard_arrow_up,
          '${strings.previousMatch} (Shift+Enter)',
          count == 0 ? null : _find.previous,
          const ValueKey('find-previous'),
        ),
        button(
          Icons.keyboard_arrow_down,
          '${strings.nextMatch} (Enter)',
          count == 0 ? null : _find.next,
          const ValueKey('find-next'),
        ),
        button(
          Icons.close,
          '${strings.close} (Esc)',
          _close,
          const ValueKey('find-close'),
        ),
      ],
    );

    return Material(
      elevation: 3,
      color: theme.colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(2, 6, 4, 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            findRow,
            if (replacing)
              Padding(
                padding: const EdgeInsets.only(left: 40, top: 6),
                child: Row(
                  children: [
                    field(
                      _replacement,
                      _replaceFocus,
                      strings.replaceHint,
                      const ValueKey('replace-field'),
                      replace: true,
                    ),
                    const SizedBox(width: 4),
                    TextButton(
                      key: const ValueKey('replace-one'),
                      onPressed: count == 0 ? null : _replaceOne,
                      child: Text(strings.replaceOne),
                    ),
                    TextButton(
                      key: const ValueKey('replace-all'),
                      onPressed: count == 0 ? null : _replaceAll,
                      child: Text(strings.replaceAll),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
