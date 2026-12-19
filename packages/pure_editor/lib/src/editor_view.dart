import 'dart:math' as math;

import 'dart:async';
import 'dart:convert';

import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart'
    show AdaptiveTextSelectionToolbar, Icon, Icons;
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'blocks/block_box.dart';
import 'blocks/block_frame.dart';
import 'blocks/divider_block_view.dart';
import 'blocks/float_group.dart';
import 'blocks/image_block_view.dart';
import 'blocks/paragraph_block_view.dart';
import 'blocks/table_block_view.dart';
import 'clipboard/rich_clipboard.dart';
import 'drop/file_drop.dart';
import 'editor_controller.dart';
import 'editor_strings.dart';
import 'editor_styles.dart';
import 'find_bar.dart';
import 'image_dialog.dart';
import 'slash_menu.dart';

/// The editor widget: renders the controller's document and turns pointer,
/// keyboard and IME input into `pure_editor_core` commands.
///
/// One editor-wide text input connection and one selection span all blocks;
/// each block is rendered by its own render object (see
/// [ParagraphBlockView]).
class PureEditor extends StatefulWidget {
  const PureEditor({
    super.key,
    required this.controller,
    this.focusNode,
    this.autofocus = false,
    this.style,
    this.caretColor,
    this.selectionColor,
    this.padding = const EdgeInsets.all(16),
    this.paragraphSpacing = 8,
    this.styles = const PureEditorStyles(),
    this.onLinkRequested,
    this.onLinkTap,
    this.backgroundColor,
    this.onImageRequested,
    this.imageProvider = defaultPureEditorImageProvider,
    this.showFindBar = true,
    this.findMatchColor = const Color(0x80FFD54F),
    this.placeholder,
    this.placeholderStyle,
    this.semanticsLabel,
    this.slashMenu = true,
    this.slashCommands = const [],
    this.dropImages = true,
    this.maxDroppedImageBytes = 10 * 1024 * 1024,
    this.onImageDropped,
  });

  final PureEditorController controller;
  final FocusNode? focusNode;
  final bool autofocus;

  /// Merged over the ambient [DefaultTextStyle].
  final TextStyle? style;
  final Color? caretColor;
  final Color? selectionColor;
  final EdgeInsets padding;
  final double paragraphSpacing;

  /// How bold, links, code, ... look.
  final PureEditorStyles styles;

  /// Called on Cmd/Ctrl+K. The app shows its own link dialog and then calls
  /// `controller.editor.setLink(...)`.
  final VoidCallback? onLinkRequested;

  /// Called with the link's href when a link is ⌘-clicked (macOS/iOS) or
  /// Ctrl-clicked (other platforms). A plain click only places the caret,
  /// so links can still be edited. The editor doesn't open URLs itself: the
  /// app decides how (e.g. with `url_launcher`). The href was sanitized when
  /// the link was made, but may have no scheme (`example.com`).
  final void Function(String href)? onLinkTap;

  /// Fills the whole editor area. Null (the default) is transparent, showing
  /// what is behind the editor.
  final Color? backgroundColor;

  /// Called to edit the selected image: double-click on it, or its Edit
  /// button. The app shows its own dialog (e.g. `showImageDialog`) and then
  /// calls `controller.editor.updateImage(...)`. Without it, there is no
  /// Edit button.
  final VoidCallback? onImageRequested;

  /// Turns an image's `src` into pixels. Replace it to load images from
  /// assets, add authentication headers, cache them, ...
  final PureEditorImageProvider imageProvider;

  /// Shows a [FindBar] over the editor's top edge while
  /// `controller.find` is open (⌘F / Ctrl+F). Turn it off to place your
  /// own; the shortcuts and the highlighted matches stay.
  final bool showFindBar;

  /// Drawn behind every match of the search while the find bar is open.
  final Color findMatchColor;

  /// A hint shown while the document is empty (one empty paragraph), such
  /// as "Write your message…". It goes as soon as something is typed.
  final String? placeholder;

  /// Merged over the empty paragraph's style for the [placeholder]; by
  /// default its colour at 40% opacity.
  final TextStyle? placeholderStyle;

  /// What screen readers call the editor, such as "Message". Each
  /// paragraph inside is read as an editable text of its own (plain text
  /// while read-only), headings with their level and list items with their
  /// bullet or number.
  final String? semanticsLabel;

  /// Typing "/" at the start of a line or after a space opens a menu of
  /// commands (text, headings, lists, checklist, quote, code block, table,
  /// picture, line); typing filters it, the arrows and Enter pick one.
  final bool slashMenu;

  /// The app's own commands, after the editor's in the slash menu.
  final List<PureEditorSlashCommand> slashCommands;

  /// Takes pictures (PNG, JPEG, GIF, WebP) dragged onto the editor from
  /// outside the app and dropped: from Finder or Explorer, the desktop, a
  /// browser. They go in where they are dropped. In a browser, on macOS
  /// and on Windows; other platforms don't report dropped files.
  final bool dropImages;

  /// Dropped pictures larger than this are left out (10 MB by default):
  /// they are embedded in the document.
  final int maxDroppedImageBytes;

  /// Gives a dropped picture's `src`, for instance after uploading it to
  /// the app's server; null leaves it out. By default the picture is
  /// embedded in the document as a `data:` URI.
  final FutureOr<String?> Function(DroppedFile file)? onImageDropped;

  @override
  State<PureEditor> createState() => _PureEditorState();
}

class _PureEditorState extends State<PureEditor>
    with TextInputClient, DeltaTextInputClient, WidgetsBindingObserver
    implements FileDropListener {
  FocusNode? _ownFocusNode;
  FocusNode get _focusNode =>
      widget.focusNode ?? (_ownFocusNode ??= FocusNode());

  final ScrollController _scrollController = ScrollController();

  /// The slash menu: where its "/" is (null while closed) and the command
  /// picked by the arrows.
  final OverlayPortalController _slashPortal = OverlayPortalController();
  DocPosition? _slashAt;
  int _slashSelected = 0;

  /// Where the "/" is drawn (global), measured after layout.
  Rect? _slashCaret;

  /// The editor's own commands, then the app's.
  List<PureEditorSlashCommand> get _slashCommands {
    final s = PureEditorStrings.of(context);
    PureEditorSlashCommand type(
      String label,
      IconData icon,
      BlockType blockType,
      List<String> keywords,
    ) => PureEditorSlashCommand(
      label: label,
      icon: Icon(icon),
      keywords: keywords,
      onSelected: (c) => c.editor.setBlockType(blockType),
    );
    return [
      type(s.normalText, Icons.notes, BlockType.paragraph, [
        'text',
        'paragraph',
      ]),
      type(s.heading(1), Icons.title, BlockType.heading1, ['h1', 'title']),
      type(s.heading(2), Icons.title, BlockType.heading2, ['h2']),
      type(s.heading(3), Icons.title, BlockType.heading3, ['h3']),
      type(s.bulletedList, Icons.format_list_bulleted, BlockType.bulletList, [
        'ul',
        'bullet',
        'list',
      ]),
      type(s.numberedList, Icons.format_list_numbered, BlockType.numberedList, [
        'ol',
        'number',
        'list',
      ]),
      type(s.checklist, Icons.checklist, BlockType.checkList, [
        'todo',
        'task',
        'check',
      ]),
      type(s.quote, Icons.format_quote, BlockType.quote, ['blockquote']),
      type(s.codeBlock, Icons.code, BlockType.codeBlock, ['code', 'pre']),
      PureEditorSlashCommand(
        label: s.rightToLeft,
        icon: const Icon(Icons.format_textdirection_r_to_l),
        keywords: const ['rtl', 'direction', 'hebrew', 'arabic'],
        onSelected: (c) => c.editor.toggleDirection(),
      ),
      // The text typed next is raised or lowered.
      PureEditorSlashCommand(
        label: s.superscript,
        icon: const Icon(Icons.superscript),
        keywords: const ['sup', 'power', 'exponent'],
        onSelected: (c) => c.editor.toggleMark(Mark.superscript),
      ),
      PureEditorSlashCommand(
        label: s.subscript,
        icon: const Icon(Icons.subscript),
        keywords: const ['sub', 'index'],
        onSelected: (c) => c.editor.toggleMark(Mark.subscript),
      ),
      PureEditorSlashCommand(
        label: s.insertTable,
        icon: const Icon(Icons.table_chart_outlined),
        keywords: const ['table', 'grid'],
        onSelected: (c) => c.editor.insertTable(3, 3),
      ),
      PureEditorSlashCommand(
        label: s.insertImage,
        icon: const Icon(Icons.image_outlined),
        keywords: const ['image', 'picture', 'photo', 'img'],
        onSelected: (c) {
          final request = widget.onImageRequested;
          if (request != null) {
            request();
          } else {
            showImageDialog(context, c, refocus: _focusNode);
          }
        },
      ),
      PureEditorSlashCommand(
        label: s.horizontalLine,
        icon: const Icon(Icons.horizontal_rule),
        keywords: const ['hr', 'line', 'divider', 'rule'],
        onSelected: (c) => c.editor.insertDivider(),
      ),
      ...widget.slashCommands,
    ];
  }

  /// What was typed after the "/".
  String get _slashQuery {
    final at = _slashAt!;
    final block = _editor.document.paragraph(at.blockId);
    final caret = _editor.selection.extent.offset;
    return block.text.substring(at.offset + 1, caret);
  }

  List<PureEditorSlashCommand> get _slashMatches {
    final query = _slashQuery;
    return [
      for (final command in _slashCommands)
        if (command.matches(query)) command,
    ];
  }

  /// After every change: opens the menu when a "/" was just typed at the
  /// start of a line or after a space, and closes it when the caret leaves
  /// the "/…" or nothing can match any more.
  void _updateSlashMenu(Document? before) {
    final selection = _editor.selection;
    final document = _editor.document;
    final block =
        selection.isCollapsed && document.contains(selection.extent.blockId)
        ? document.blockById(selection.extent.blockId)
        : null;
    if (!widget.slashMenu ||
        _readOnly ||
        block is! ParagraphBlock ||
        block.type == BlockType.codeBlock) {
      _closeSlashMenu();
      return;
    }
    final text = block.text;
    final offset = selection.extent.offset;
    final at = _slashAt;
    if (at != null) {
      final query =
          at.blockId == block.id &&
              offset > at.offset &&
              at.offset < text.length &&
              text[at.offset] == '/'
          ? text.substring(at.offset + 1, offset)
          : null;
      if (query == null ||
          query.contains('\n') ||
          query.length > 40 ||
          query.endsWith('  ') ||
          (query.endsWith(' ') && _slashMatches.isEmpty)) {
        _closeSlashMenu();
        return;
      }
      final count = _slashMatches.length;
      _slashSelected = count == 0 ? 0 : _slashSelected.clamp(0, count - 1);
      _followSlashMenu();
      return;
    }
    // Opens on a "/" just typed (the text before is the text now without
    // it), first on the line or after a space.
    if (offset == 0 || text[offset - 1] != '/') return;
    if (offset >= 2 && text[offset - 2].trim().isNotEmpty) return;
    final old = before != null && before.contains(block.id)
        ? before.blockById(block.id)
        : null;
    if (old is! ParagraphBlock ||
        old.text != text.replaceRange(offset - 1, offset, '')) {
      return;
    }
    _slashAt = DocPosition(block.id, offset - 1);
    _slashSelected = 0;
    _slashPortal.show();
    _followSlashMenu();
  }

  void _closeSlashMenu() {
    _slashAt = null;
    _slashCaret = null;
    if (_slashPortal.isShowing) _slashPortal.hide();
  }

  /// The menu follows the caret once the layout is done (after typing or
  /// scrolling).
  void _followSlashMenu() {
    if (_slashAt == null) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      final at = _slashAt;
      if (!mounted || at == null) return;
      final box = _renderFor(at.blockId);
      if (box == null || !box.attached || !box.hasSize) return;
      final caret = box.caretRect(at.offset);
      final rect = Rect.fromPoints(
        box.localToGlobal(caret.topLeft),
        box.localToGlobal(caret.bottomRight),
      );
      if (rect != _slashCaret) setState(() => _slashCaret = rect);
    });
  }

  /// The arrows, Enter, Tab and Escape while the menu is open; null for
  /// other keys.
  KeyEventResult? _slashKey(LogicalKeyboardKey key) {
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isMetaPressed ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed) {
      return null;
    }
    final count = _slashMatches.length;
    if (key == LogicalKeyboardKey.escape) {
      _closeSlashMenu();
      setState(() {});
      return KeyEventResult.handled;
    }
    if (count == 0) return null;
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      final step = key == LogicalKeyboardKey.arrowDown ? 1 : -1;
      setState(() => _slashSelected = (_slashSelected + step) % count);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.tab) {
      _runSlashCommand(_slashSelected);
      return KeyEventResult.handled;
    }
    return null;
  }

  /// Removes the "/…" and runs the [index]th matching command.
  void _runSlashCommand(int index) {
    final matches = _slashMatches;
    final at = _slashAt;
    if (at == null || index >= matches.length) return;
    final caret = _editor.selection.extent;
    _closeSlashMenu();
    _editor.setSelection(DocSelection(base: at, extent: caret));
    _editor.deleteSelection();
    _focusNode.requestFocus();
    matches[index].onSelected(widget.controller);
  }

  /// The menu under the "/" (above it when there is no room below), in
  /// the overlay.
  Widget _buildSlashMenu(BuildContext context) {
    final caret = _slashCaret;
    final overlay = Overlay.maybeOf(context)?.context.findRenderObject();
    if (_slashAt == null ||
        caret == null ||
        overlay is! RenderBox ||
        !overlay.hasSize) {
      return const SizedBox.shrink();
    }
    final top = overlay.globalToLocal(caret.topLeft);
    final bottom = overlay.globalToLocal(caret.bottomLeft);
    final room = overlay.size;
    const gap = 4.0;
    final below =
        bottom.dy + gap + SlashMenuView.maxHeight <= room.height ||
        top.dy - gap - SlashMenuView.maxHeight < 0;
    final double left = top.dx.clamp(
      8.0,
      math.max(8.0, room.width - SlashMenuView.width - 8),
    );
    final matches = _slashMatches;
    return Stack(
      children: [
        Positioned(
          left: left,
          top: below ? bottom.dy + gap : null,
          bottom: below ? null : room.height - top.dy + gap,
          child: SlashMenuView(
            commands: matches,
            selected: _slashSelected,
            noResults: PureEditorStrings.of(context).noResults,
            onSelected: _runSlashCommand,
            onHover: (i) => setState(() => _slashSelected = i),
          ),
        ),
      ],
    );
  }

  /// What screen readers can do in a paragraph.
  late final _semanticsActions = _SemanticsActions(this);
  final Map<String, GlobalKey> _blockKeys = {};

  /// Keys of table cells' boxes (with their padding), by cell id.
  final Map<String, GlobalKey> _cellKeys = {};

  TextInputConnection? _connection;

  /// What the platform IME currently believes the text is: the text of the
  /// block holding the caret ([_imeBlockId]).
  TextEditingValue _imeValue = TextEditingValue.empty;
  String? _imeBlockId;
  TextRange _composing = TextRange.empty;
  bool _inImeUpdate = false;

  Timer? _blinkTimer;
  bool _caretVisible = true;

  /// Horizontal position kept across repeated up/down presses, so the caret
  /// returns to the same column after passing a short line.
  double? _goalX;
  bool _inVerticalMove = false;

  bool _geometryUpdateScheduled = false;

  Editor get _editor => widget.controller.editor;

  bool get _readOnly => widget.controller.readOnly;
  bool _wasReadOnly = false;

  // ---------------------------------------------------------------------------
  // Lifecycle

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _disableBrowserMenu();
    _listenToBrowserClipboard();
    _stopFileDrops = listenToFileDrops(this);
    _wasReadOnly = _readOnly;
    _scrollController.addListener(_hideMenu);
    _scrollController.addListener(_followSlashMenu);
    _documentSeen = widget.controller.document;
    widget.controller.addListener(_onEditorChanged);
    widget.controller.find.addListener(_onFindChanged);
    _focusNode.addListener(_onFocusChanged);
    HardwareKeyboard.instance.addHandler(_onModifiersChanged);
  }

  @override
  void didUpdateWidget(PureEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onEditorChanged);
      _documentSeen = widget.controller.document;
      _closeSlashMenu();
      widget.controller.addListener(_onEditorChanged);
      oldWidget.controller.find.removeListener(_onFindChanged);
      widget.controller.find.addListener(_onFindChanged);
      _composing = TextRange.empty;
      _syncImeValue(force: true);
    }
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _ownFocusNode)?.removeListener(_onFocusChanged);
      _focusNode.addListener(_onFocusChanged);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopBrowserClipboard?.call();
    _stopFileDrops();
    _menu.remove();
    _enableBrowserMenu();
    _handlesTick.dispose();
    _autoScrollTimer?.cancel();
    widget.controller.removeListener(_onEditorChanged);
    widget.controller.find.removeListener(_onFindChanged);
    _focusNode.removeListener(_onFocusChanged);
    HardwareKeyboard.instance.removeHandler(_onModifiersChanged);
    _ownFocusNode?.dispose();
    _closeInput();
    _blinkTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  int _revealRequest = 0;

  void _onFindChanged() {
    setState(() {});
    final find = widget.controller.find;
    if (find.revealRequest != _revealRequest) {
      _revealRequest = find.revealRequest;
      SchedulerBinding.instance.addPostFrameCallback((_) => _revealSelection());
    }
  }

  /// Scrolls the selection into view, also when its block is far off.
  void _revealSelection() {
    final (start, end) = _editor.document.ordered(_editor.selection);
    _scrollToBlock(end.blockId, (box) {
      final caret = box.caretRect(end.offset);
      final from = start.blockId == end.blockId
          ? box.caretRect(start.offset)
          : caret;
      final rect = from.expandToInclude(caret).inflate(8);
      // With room above for the find bar over the top edge.
      box.showOnScreen(
        rect: Rect.fromLTRB(rect.left, rect.top - 96, rect.right, rect.bottom),
      );
    });
  }

  /// Calls [show] with the box of block [blockId] (or of the table it is
  /// in) once it is laid out. The list only lays out what is near the
  /// screen, so for a block far off it first scrolls towards it, a frame
  /// at a time: a guess from its place in the document, then better ones
  /// from the height of the blocks laid out on the way.
  void _scrollToBlock(
    String blockId,
    void Function(PureEditorBlockBox box) show, [
    int attempt = 0,
  ]) {
    if (!mounted || !_scrollController.hasClients) return;
    final document = _editor.document;
    if (!document.contains(blockId)) return;
    final box = _renderFor(blockId);
    if (box != null) return show(box);
    if (attempt >= 40) return;
    final index = document.indexOf(blockId);
    // Its table, when it is in a cell and the cell isn't laid out.
    final top = document.blocks[index];
    final topBox = top.id == blockId ? null : _renderFor(top.id);
    if (topBox != null) {
      topBox.showOnScreen();
    } else {
      final position = _scrollController.position;
      position.jumpTo(
        _scrollTargetFor(
          index,
        ).clamp(position.minScrollExtent, position.maxScrollExtent),
      );
    }
    SchedulerBinding.instance.addPostFrameCallback(
      (_) => _scrollToBlock(blockId, show, attempt + 1),
    );
  }

  /// Where to scroll to bring top-level block [index] near the screen,
  /// from the blocks laid out now: their average height times how many
  /// blocks away it is.
  double _scrollTargetFor(int index) {
    final position = _scrollController.position;
    final blocks = _editor.document.blocks;
    int? first;
    int? last;
    var height = 0.0;
    for (final (i, block) in blocks.indexed) {
      final box = _renderFor(block.id);
      if (box == null) continue;
      first ??= i;
      last = i;
      height += box.size.height;
    }
    if (first == null || last == null) {
      return position.maxScrollExtent * index / math.max(1, blocks.length - 1);
    }
    final average = height / (last - first + 1);
    if (index > last) {
      return position.pixels +
          position.viewportDimension +
          (index - last - 1) * average;
    }
    return position.pixels - (first - index) * average;
  }

  void _onEditorChanged() {
    if (_readOnly != _wasReadOnly) {
      _wasReadOnly = _readOnly;
      if (_readOnly) {
        _closeInput();
        _hideMenu();
        _showCaretHandle = false;
      } else if (_focusNode.hasFocus) {
        _openInput();
      }
    }
    final document = _editor.document;
    _blockKeys.removeWhere((id, _) => !document.contains(id));
    _cellKeys.removeWhere((id, _) => !document.isIdTaken(id));
    if (!_inImeUpdate) _composing = TextRange.empty;
    if (!_inVerticalMove) _goalX = null;
    if (_editor.selection.isCollapsed) _showHandles = false;
    // Typing (any change to the text) or a selection hides the caret
    // handle; moving the caret alone keeps it.
    if (!identical(document, _documentSeen) || !_editor.selection.isCollapsed) {
      _showCaretHandle = false;
    }
    final before = _documentSeen;
    _documentSeen = document;
    _updateSlashMenu(before);
    setState(() {});
    _restartBlink();
    if (!_inImeUpdate) _syncImeValue();
    SchedulerBinding.instance.addPostFrameCallback((_) => _showCaretOnScreen());
  }

  void _onFocusChanged() {
    if (_focusNode.hasFocus) {
      _openInput();
      _restartBlink();
    } else {
      _closeInput();
      _blinkTimer?.cancel();
      _hideMenu();
      _closeSlashMenu();
    }
    setState(() {});
  }

  // ---------------------------------------------------------------------------
  // Caret blink

  void _restartBlink() {
    _blinkTimer?.cancel();
    _caretVisible = true;
    if (!_focusNode.hasFocus) return;
    _blinkTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() => _caretVisible = !_caretVisible);
    });
  }

  // ---------------------------------------------------------------------------
  // Platform text input (keyboard, IME, autocorrect)

  /// Focuses the editor and asks for the on-screen keyboard. Android
  /// ignores a request that no touch led to (such as autofocus at start),
  /// so every tap in the text asks again, also when already focused.
  void _requestKeyboard() {
    if (_focusNode.hasFocus) {
      _openInput();
    } else {
      _focusNode.requestFocus();
    }
  }

  void _openInput() {
    // Read-only: no keyboard and no input method.
    if (_readOnly) return;
    final existing = _connection;
    if (existing != null && existing.attached) {
      existing.show();
      return;
    }
    _connection = TextInput.attach(
      this,
      TextInputConfiguration(
        viewId: View.of(context).viewId,
        // In a browser with a screen reader the engine types through its
        // own text areas, which don't report deltas: whole values then,
        // turned into deltas by updateEditingValue.
        enableDeltaModel:
            !(kIsWeb && SemanticsBinding.instance.semanticsEnabled),
        inputType: TextInputType.multiline,
        inputAction: TextInputAction.newline,
      ),
    )..show();
    _syncImeValue(force: true);
    _scheduleImeGeometry();
  }

  void _closeInput() {
    _connection?.close();
    _connection = null;
    _composing = TextRange.empty;
  }

  /// The value the IME should see: the caret's block, its selection (when
  /// the selection stays inside that block) and the composing range.
  TextEditingValue _desiredImeValue() {
    final value = _blockImeValue();
    final prefix = _imePrefix;
    if (prefix.isEmpty) return value;
    TextRange shift(TextRange range) => range.isValid
        ? TextRange(
            start: range.start + prefix.length,
            end: range.end + prefix.length,
          )
        : range;
    return TextEditingValue(
      text: prefix + value.text,
      selection: value.selection.copyWith(
        baseOffset: value.selection.baseOffset + prefix.length,
        extentOffset: value.selection.extentOffset + prefix.length,
      ),
      composing: shift(value.composing),
    );
  }

  /// On phones and tablets the IME sees this invisible character before
  /// the block's text. A soft keyboard only reports Backspace by deleting
  /// text, so without it Backspace at the start of a paragraph (to join it
  /// to the one before, or delete a picture) would do nothing. Hardware
  /// keys are handled in [_onKey] and never reach the IME.
  static String get _imePrefix => switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS => '\u200B',
    _ => '',
  };

  TextEditingValue _blockImeValue() {
    final selection = _editor.selection;
    final extent = selection.extent;
    final block = _editor.document.blockById(extent.blockId);
    // Next to an image the IME sees an empty line; what it types is
    // inserted with insertText, which starts a new line there.
    if (block is! ParagraphBlock) {
      return const TextEditingValue(
        selection: TextSelection.collapsed(offset: 0),
      );
    }
    final text = block.text;
    final textSelection = selection.base.blockId == extent.blockId
        ? TextSelection(
            baseOffset: selection.base.offset,
            extentOffset: extent.offset,
          )
        : TextSelection.collapsed(offset: extent.offset);
    final composing = _composing.isValid && _composing.end <= text.length
        ? _composing
        : TextRange.empty;
    return TextEditingValue(
      text: text,
      selection: textSelection,
      composing: composing,
    );
  }

  void _syncImeValue({bool force = false}) {
    final connection = _connection;
    if (connection == null || !connection.attached) return;
    final value = _desiredImeValue();
    _imeBlockId = _editor.selection.extent.blockId;
    if (!force && value == _imeValue) return;
    _imeValue = value;
    connection.setEditingState(value);
  }

  @override
  TextEditingValue? get currentTextEditingValue => _imeValue;

  @override
  AutofillScope? get currentAutofillScope => null;

  @override
  void updateEditingValueWithDeltas(List<TextEditingDelta> deltas) {
    if (_readOnly) return;
    _inImeUpdate = true;
    try {
      for (final prefixed in deltas) {
        _imeValue = prefixed.apply(_imeValue);
        final delta = _withoutPrefix(prefixed);
        if (delta == null) {
          // The invisible prefix was deleted: Backspace at the start.
          _composing = TextRange.empty;
          _hideMenu();
          _editor.deleteBackward();
          continue;
        }
        // A step of a composition: the composing range was open before it
        // or is open after it (the step that commits the text counts too).
        bool open(TextRange r) => r.isValid && !r.isCollapsed;
        final wasComposing = open(_composing);
        final isComposing = open(delta.composing);
        _composing = delta.composing;
        _applyDelta(delta, composing: wasComposing || isComposing);
        if (wasComposing && !isComposing) _editor.endComposition();
      }
    } catch (error, stack) {
      // The IME and the document disagree (should not happen): resync from
      // the document rather than corrupting it.
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'pure_editor',
        ),
      );
      _composing = TextRange.empty;
    } finally {
      _inImeUpdate = false;
    }
    _syncImeValue();
    _scheduleImeGeometry();
  }

  void _applyDelta(TextEditingDelta delta, {bool composing = false}) {
    _hideMenu();
    // A paste through the platform (the browser's, or a phone keyboard's
    // clipboard key) of what this editor copied: paste the copied content,
    // with its formatting, pictures and tables.
    final inserted = switch (delta) {
      TextEditingDeltaInsertion(:final textInserted) => textInserted,
      TextEditingDeltaReplacement(:final replacementText) => replacementText,
      _ => null,
    };
    final copied = _copiedContentFor(inserted);
    if (copied != null) {
      _editor.insertContent(copied);
      return;
    }
    final blockId = _imeBlockId ?? _editor.selection.extent.blockId;
    final selection = _editor.selection;
    final document = _editor.document;
    if (!document.contains(blockId) ||
        document.blockById(blockId) is! ParagraphBlock) {
      // The caret is next to an image (or the IME is out of date).
      switch (delta) {
        case TextEditingDeltaInsertion(:final textInserted):
          _editor.insertText(textInserted);
        case TextEditingDeltaReplacement(:final replacementText):
          _editor.insertText(replacementText);
        case TextEditingDeltaDeletion():
          _editor.deleteBackward();
        case TextEditingDeltaNonTextUpdate():
          break;
      }
      return;
    }
    final spansBlocks = selection.base.blockId != selection.extent.blockId;

    if (delta is TextEditingDeltaInsertion) {
      if (spansBlocks || delta.textInserted.contains('\n')) {
        _editor.insertText(delta.textInserted);
      } else {
        _editor.replaceText(
          blockId,
          delta.insertionOffset,
          delta.insertionOffset,
          delta.textInserted,
          selectionAfter: _toDocSelection(blockId, delta.selection),
          composing: composing,
        );
      }
    } else if (delta is TextEditingDeltaDeletion) {
      if (spansBlocks) {
        _editor.deleteSelection();
      } else {
        _editor.replaceText(
          blockId,
          delta.deletedRange.start,
          delta.deletedRange.end,
          '',
          selectionAfter: _toDocSelection(blockId, delta.selection),
          composing: composing,
        );
      }
    } else if (delta is TextEditingDeltaReplacement) {
      if (spansBlocks || delta.replacementText.contains('\n')) {
        _editor.insertText(delta.replacementText);
      } else {
        _editor.replaceText(
          blockId,
          delta.replacedRange.start,
          delta.replacedRange.end,
          delta.replacementText,
          selectionAfter: _toDocSelection(blockId, delta.selection),
          composing: composing,
        );
      }
    } else if (delta is TextEditingDeltaNonTextUpdate) {
      if (!spansBlocks) {
        final selection = _toDocSelection(blockId, delta.selection);
        if (selection != null) _editor.setSelection(selection);
      } else {
        // Selection changes still need a rebuild for the composing range.
        setState(() {});
      }
    }
  }

  /// [delta] with offsets in the block's text, without the [_imePrefix];
  /// null for a deletion of just the prefix.
  static TextEditingDelta? _withoutPrefix(TextEditingDelta delta) {
    final p = _imePrefix.length;
    if (p == 0) return delta;
    int at(int offset) => math.max(0, offset - p);
    TextRange range(TextRange r) =>
        r.isValid ? TextRange(start: at(r.start), end: at(r.end)) : r;
    final old = delta.oldText.startsWith(_imePrefix)
        ? delta.oldText.substring(p)
        : delta.oldText;
    final selection = delta.selection.isValid
        ? delta.selection.copyWith(
            baseOffset: at(delta.selection.baseOffset),
            extentOffset: at(delta.selection.extentOffset),
          )
        : delta.selection;
    final composing = range(delta.composing);
    return switch (delta) {
      TextEditingDeltaInsertion() => TextEditingDeltaInsertion(
        oldText: old,
        textInserted: delta.textInserted,
        insertionOffset: at(delta.insertionOffset),
        selection: selection,
        composing: composing,
      ),
      TextEditingDeltaDeletion() when delta.deletedRange.end <= p => null,
      TextEditingDeltaDeletion() => TextEditingDeltaDeletion(
        oldText: old,
        deletedRange: range(delta.deletedRange),
        selection: selection,
        composing: composing,
      ),
      TextEditingDeltaReplacement() => TextEditingDeltaReplacement(
        oldText: old,
        replacementText: delta.replacementText,
        replacedRange: range(delta.replacedRange),
        selection: selection,
        composing: composing,
      ),
      TextEditingDeltaNonTextUpdate() => TextEditingDeltaNonTextUpdate(
        oldText: old,
        selection: selection,
        composing: composing,
      ),
      _ => delta,
    };
  }

  /// Converts the IME's selection, which is relative to the text *after*
  /// the delta (already applied to [_imeValue]), to a document selection.
  /// Null if the IME sent no valid selection.
  DocSelection? _toDocSelection(String blockId, TextSelection selection) {
    if (!selection.isValid) return null;
    final length = _imeValue.text.length - _imePrefix.length;
    return DocSelection(
      base: DocPosition(blockId, selection.baseOffset.clamp(0, length)),
      extent: DocPosition(blockId, selection.extentOffset.clamp(0, length)),
    );
  }

  @override
  void updateEditingValue(TextEditingValue value) {
    // Without the delta model (see _openInput): the change from the last
    // value, as a delta.
    updateEditingValueWithDeltas([_deltaBetween(_imeValue, value)]);
  }

  /// The edit that turns [old] into [value]: the text between their
  /// common start and common end was replaced.
  static TextEditingDelta _deltaBetween(
    TextEditingValue old,
    TextEditingValue value,
  ) {
    final before = old.text;
    final after = value.text;
    if (before == after) {
      return TextEditingDeltaNonTextUpdate(
        oldText: before,
        selection: value.selection,
        composing: value.composing,
      );
    }
    final shorter = math.min(before.length, after.length);
    var start = 0;
    while (start < shorter &&
        before.codeUnitAt(start) == after.codeUnitAt(start)) {
      start++;
    }
    var end = 0;
    while (end < shorter - start &&
        before.codeUnitAt(before.length - 1 - end) ==
            after.codeUnitAt(after.length - 1 - end)) {
      end++;
    }
    final removed = TextRange(start: start, end: before.length - end);
    final inserted = after.substring(start, after.length - end);
    if (inserted.isEmpty) {
      return TextEditingDeltaDeletion(
        oldText: before,
        deletedRange: removed,
        selection: value.selection,
        composing: value.composing,
      );
    }
    if (removed.isCollapsed) {
      return TextEditingDeltaInsertion(
        oldText: before,
        textInserted: inserted,
        insertionOffset: start,
        selection: value.selection,
        composing: value.composing,
      );
    }
    return TextEditingDeltaReplacement(
      oldText: before,
      replacementText: inserted,
      replacedRange: removed,
      selection: value.selection,
      composing: value.composing,
    );
  }

  @override
  void performAction(TextInputAction action) {
    // Multiline input inserts "\n" through a delta; nothing to do here.
  }

  @override
  void performPrivateCommand(String action, Map<String, dynamic> data) {}

  @override
  void updateFloatingCursor(RawFloatingCursorPoint point) {}

  @override
  void showAutocorrectionPromptRect(int start, int end) {}

  @override
  void connectionClosed() {
    _connection = null;
    _composing = TextRange.empty;
    _focusNode.unfocus();
  }

  /// Tells the platform where the editor and caret are, so IME candidate
  /// windows and the emoji picker open next to the caret.
  void _scheduleImeGeometry() {
    if (_geometryUpdateScheduled) return;
    _geometryUpdateScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _geometryUpdateScheduled = false;
      _updateImeGeometry();
    });
  }

  void _updateImeGeometry() {
    final connection = _connection;
    if (!mounted || connection == null || !connection.attached) return;
    final editorBox = context.findRenderObject();
    if (editorBox is! RenderBox || !editorBox.hasSize) return;
    final extent = _editor.selection.extent;
    final block = _renderFor(extent.blockId);
    // The "editable" reported to the platform is just a pixel at the
    // caret, not the whole editor: on the web it becomes a hidden
    // <textarea> of that size with its own I-beam pointer, which would hide
    // every pointer the editor shows (the arrow over images, the resize
    // pointer, ...).
    final caret = block == null
        ? Offset.zero & const Size(1, 1)
        : MatrixUtils.transformRect(
            block.getTransformTo(editorBox),
            block.caretRect(extent.offset),
          );
    // One pixel at the top of the caret; the caret and composing rects
    // (relative to it) still give its full size, for IME candidate windows.
    connection.setEditableSizeAndTransform(
      const Size(1, 1),
      editorBox.getTransformTo(null)
        ..translateByDouble(caret.left, caret.top, 0, 1),
    );
    final caretSize = Offset.zero & caret.size;
    connection.setCaretRect(caretSize);
    connection.setComposingRect(caretSize);
  }

  // ---------------------------------------------------------------------------
  // Keyboard

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    // While the IME composes (e.g. Japanese input), keys belong to it.
    if (!_composing.isCollapsed) return KeyEventResult.ignored;
    _hideMenu();
    if (_slashAt != null) {
      final handled = _slashKey(event.logicalKey);
      if (handled != null) return handled;
    }

    final keyboard = HardwareKeyboard.instance;
    final shift = keyboard.isShiftPressed;
    final alt = keyboard.isAltPressed;
    final apple =
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.iOS;
    final primary = apple ? keyboard.isMetaPressed : keyboard.isControlPressed;
    final key = event.logicalKey;

    final movement = _movementShortcut(key, apple, primary, alt, shift);
    if (movement != null) {
      movement();
      return KeyEventResult.handled;
    }

    if (_readOnly) return _onReadOnlyKey(key, primary: primary, shift: shift);

    final formatting = primary
        ? _formattingShortcut(key, shift) ??
              _blockShortcut(event.physicalKey, shift, keyboard.isAltPressed)
        : null;
    if (formatting != null) {
      formatting();
    } else if (primary &&
            !shift &&
            (key == LogicalKeyboardKey.keyC ||
                key == LogicalKeyboardKey.keyX) ||
        primary && key == LogicalKeyboardKey.keyV) {
      // In a browser these go to its copy, cut and paste events (see
      // _listenToBrowserClipboard): reading the clipboard from code would
      // ask the user for permission.
      if (kIsWeb) return KeyEventResult.ignored;
      if (key == LogicalKeyboardKey.keyC) {
        copySelection();
      } else if (key == LogicalKeyboardKey.keyX) {
        cutSelection();
      } else {
        paste();
      }
    } else if (primary && !shift && key == LogicalKeyboardKey.keyF ||
        key == LogicalKeyboardKey.keyH && keyboard.isControlPressed && !apple) {
      // ⌥⌘F (Apple) or Ctrl+H: find and replace.
      widget.controller.find.open(
        replace: alt || key == LogicalKeyboardKey.keyH,
      );
    } else if (primary && key == LogicalKeyboardKey.keyG) {
      final find = widget.controller.find;
      if (!find.isOpen) find.open();
      shift ? find.previous() : find.next();
    } else if (key == LogicalKeyboardKey.escape &&
        widget.controller.find.isOpen) {
      widget.controller.find.close();
    } else if (primary && key == LogicalKeyboardKey.keyZ) {
      shift ? _editor.redo() : _editor.undo();
    } else if (primary && !apple && key == LogicalKeyboardKey.keyY) {
      _editor.redo();
    } else if (primary && key == LogicalKeyboardKey.keyA) {
      _editor.selectAll();
    } else if (key == LogicalKeyboardKey.tab && !primary) {
      final handled =
          (shift ? _editor.moveToPreviousCell() : _editor.moveToNextCell()) ||
          (shift ? _editor.outdent() : _editor.indent());
      if (!handled) {
        final inCode = _editor.selectedBlocks.every(
          (b) => b.type == BlockType.codeBlock,
        );
        if (!inCode || shift) return KeyEventResult.ignored;
        _editor.insertText('  ');
      }
    } else if (key == LogicalKeyboardKey.backspace) {
      _editor.deleteBackward();
    } else if (key == LogicalKeyboardKey.delete) {
      _editor.deleteForward();
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      // Cmd/Ctrl+Enter ticks the checklist items at the caret.
      if (!primary || !_editor.toggleChecked()) _editor.insertNewline();
    } else if (!_arrowKey(key, shift)) {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// Plain arrows (with Shift, selecting). Returns false for other keys.
  bool _arrowKey(LogicalKeyboardKey key, bool shift) {
    // In right-to-left text, Left moves forward (to the next letter).
    final rtl = _caretInRtl;
    if (key == LogicalKeyboardKey.arrowLeft) {
      rtl ? _editor.moveRight(extend: shift) : _editor.moveLeft(extend: shift);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      rtl ? _editor.moveLeft(extend: shift) : _editor.moveRight(extend: shift);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _moveVertically(up: true, extend: shift);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _moveVertically(up: false, extend: shift);
    } else if (key == LogicalKeyboardKey.pageUp) {
      _movePage(down: false, extend: shift);
    } else if (key == LogicalKeyboardKey.pageDown) {
      _movePage(down: true, extend: shift);
    } else {
      return false;
    }
    return true;
  }

  /// Page Up/Down: scrolls a screen (less a little, to keep some context)
  /// and puts the caret where it was on the screen, so it moves by a page
  /// of text; at the document's start or end, to there. Shift selects.
  void _movePage({required bool down, required bool extend}) {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    final extent = _editor.selection.extent;
    final viewport = context.findRenderObject();
    if (viewport is! RenderBox || !viewport.hasSize) return;
    final box = _renderFor(extent.blockId);
    final caret = box?.localToGlobal(box.caretRect(extent.offset).center);
    final screen = viewport.localToGlobal(Offset.zero) & viewport.size;
    // The caret's place on the screen, or the middle when it is off it.
    final at = caret != null && screen.contains(caret) ? caret : screen.center;
    final goalX = _goalX ??= at.dx;
    final from = position.pixels;
    final to = (from + (down ? 1 : -1) * position.viewportDimension * 0.9)
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    position.jumpTo(to);
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final document = _editor.document;
      // Nothing left to scroll: to the very start or end.
      final target = (to - from).abs() < position.viewportDimension * 0.5
          ? (down ? document.end : document.start)
          : _positionAtGlobal(Offset(goalX, at.dy));
      if (target == null) return;
      _inVerticalMove = true;
      try {
        _editor.setSelection(
          extend
              ? DocSelection(base: _editor.selection.base, extent: target)
              : DocSelection.collapsed(target),
        );
      } finally {
        _inVerticalMove = false;
      }
    });
  }

  /// Moving and deleting by word, line and document, the way each platform
  /// does it. On Apple platforms: Alt+arrows by word, Cmd+Left/Right to the
  /// line's start/end, Cmd+Up/Down to the document's, Alt/Cmd+Backspace and
  /// Delete to the word/line edge. Elsewhere: Ctrl+arrows by word,
  /// Home/End by line, Ctrl+Home/End to the document's start/end,
  /// Ctrl+Backspace/Delete by word. Home/End move by line everywhere.
  VoidCallback? _movementShortcut(
    LogicalKeyboardKey key,
    bool apple,
    bool primary,
    bool alt,
    bool shift,
  ) {
    final byWord = apple ? alt && !primary : primary && !alt;
    final byLine = apple && primary && !alt;
    // In right-to-left text the arrows swap: Left moves forward.
    final rtl = _caretInRtl;
    final left = rtl
        ? LogicalKeyboardKey.arrowRight
        : LogicalKeyboardKey.arrowLeft;
    final right = rtl
        ? LogicalKeyboardKey.arrowLeft
        : LogicalKeyboardKey.arrowRight;
    const backspace = LogicalKeyboardKey.backspace;
    const delete = LogicalKeyboardKey.delete;
    if (byWord) {
      if (key == left) return () => _editor.moveWordLeft(extend: shift);
      if (key == right) return () => _editor.moveWordRight(extend: shift);
      if (key == backspace) return _editor.deleteWordBackward;
      if (key == delete) return _editor.deleteWordForward;
    }
    if (byLine) {
      if (key == left) return () => _moveToLineEdge(end: false, extend: shift);
      if (key == right) return () => _moveToLineEdge(end: true, extend: shift);
      if (key == LogicalKeyboardKey.arrowUp) {
        return () => _editor.moveToDocumentStart(extend: shift);
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        return () => _editor.moveToDocumentEnd(extend: shift);
      }
      if (key == backspace) return () => _deleteToLineEdge(end: false);
      if (key == delete) return () => _deleteToLineEdge(end: true);
    }
    if (key == LogicalKeyboardKey.home) {
      return primary && !apple
          ? () => _editor.moveToDocumentStart(extend: shift)
          : () => _moveToLineEdge(end: false, extend: shift);
    }
    if (key == LogicalKeyboardKey.end) {
      return primary && !apple
          ? () => _editor.moveToDocumentEnd(extend: shift)
          : () => _moveToLineEdge(end: true, extend: shift);
    }
    return null;
  }

  /// Whether the caret is in a right-to-left block, where the Left arrow
  /// moves forward.
  bool get _caretInRtl {
    final document = _editor.document;
    final id = _editor.selection.extent.blockId;
    final block = document.contains(id) ? document.blockById(id) : null;
    return block is ParagraphBlock &&
        _editor.directionOf(block) == BlockDirection.rtl;
  }

  /// The start ([end] false) or end of the visual line holding the caret.
  DocPosition? _lineEdge({required bool end}) {
    final extent = _editor.selection.extent;
    final box = _renderFor(extent.blockId);
    if (box == null) return null;
    final line = box.lineAt(extent.offset);
    return DocPosition(extent.blockId, end ? line.end : line.start);
  }

  void _moveToLineEdge({required bool end, required bool extend}) {
    final target = _lineEdge(end: end);
    if (target == null) return;
    _editor.setSelection(
      extend
          ? DocSelection(base: _editor.selection.base, extent: target)
          : DocSelection.collapsed(target),
    );
  }

  /// Cmd+Backspace / Cmd+Delete: deletes to the start or end of the line
  /// (or the selection; at the line's edge, one character as usual).
  void _deleteToLineEdge({required bool end}) {
    final selection = _editor.selection;
    final target = _lineEdge(end: end);
    if (!selection.isCollapsed ||
        target == null ||
        target == selection.extent ||
        _editor.document.blockById(target.blockId) is! ParagraphBlock) {
      return end ? _editor.deleteForward() : _editor.deleteBackward();
    }
    _editor.setSelection(DocSelection(base: selection.extent, extent: target));
    _editor.deleteSelection();
  }

  /// Cmd/Ctrl + B, I, U, Shift+X (strikethrough), E (code), K (link),
  /// \ (clear formatting), Shift+L/E/R/J (align left, center, right,
  /// justify).
  /// Read-only: copy, select all, find and Escape; nothing that edits.
  KeyEventResult _onReadOnlyKey(
    LogicalKeyboardKey key, {
    required bool primary,
    required bool shift,
  }) {
    final find = widget.controller.find;
    if (primary && !shift && key == LogicalKeyboardKey.keyC) {
      // In a browser, its copy event (see _listenToBrowserClipboard).
      if (kIsWeb) return KeyEventResult.ignored;
      copySelection();
    } else if (primary && key == LogicalKeyboardKey.keyA) {
      _editor.selectAll();
    } else if (primary && !shift && key == LogicalKeyboardKey.keyF ||
        key == LogicalKeyboardKey.keyH &&
            HardwareKeyboard.instance.isControlPressed &&
            defaultTargetPlatform != TargetPlatform.macOS &&
            defaultTargetPlatform != TargetPlatform.iOS) {
      // Ctrl+H (find and replace) opens just Find.
      find.open();
    } else if (primary && key == LogicalKeyboardKey.keyG) {
      if (!find.isOpen) find.open();
      shift ? find.previous() : find.next();
    } else if (key == LogicalKeyboardKey.escape && find.isOpen) {
      find.close();
    } else if (primary || !_arrowKey(key, shift)) {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  VoidCallback? _formattingShortcut(LogicalKeyboardKey key, bool shift) {
    if (shift) {
      final alignment = switch (key) {
        LogicalKeyboardKey.keyL => BlockAlignment.left,
        LogicalKeyboardKey.keyE => BlockAlignment.center,
        LogicalKeyboardKey.keyR => BlockAlignment.right,
        LogicalKeyboardKey.keyJ => BlockAlignment.justify,
        _ => null,
      };
      if (alignment != null) return () => _editor.setAlignment(alignment);
      return key == LogicalKeyboardKey.keyX
          ? () => _editor.toggleMark(Mark.strikethrough)
          : null;
    }
    return switch (key) {
      LogicalKeyboardKey.keyB => () => _editor.toggleMark(Mark.bold),
      LogicalKeyboardKey.keyI => () => _editor.toggleMark(Mark.italic),
      LogicalKeyboardKey.keyU => () => _editor.toggleMark(Mark.underline),
      LogicalKeyboardKey.keyE => () => _editor.toggleMark(Mark.code),
      // As in Google Docs.
      LogicalKeyboardKey.period => () => _editor.toggleMark(Mark.superscript),
      LogicalKeyboardKey.comma => () => _editor.toggleMark(Mark.subscript),
      LogicalKeyboardKey.backslash => _editor.clearFormatting,
      LogicalKeyboardKey.keyK => widget.onLinkRequested,
      _ => null,
    };
  }

  /// Cmd/Ctrl + Alt + 0/1/2/3: paragraph/headings; + Shift + 7/8/9:
  /// numbered list, bullet list, quote; + Alt + C: code block. Matched on
  /// physical keys, since Shift/Alt change the character on most layouts.
  VoidCallback? _blockShortcut(PhysicalKeyboardKey key, bool shift, bool alt) {
    final BlockType? type;
    if (alt && !shift) {
      type = switch (key) {
        PhysicalKeyboardKey.digit0 => BlockType.paragraph,
        PhysicalKeyboardKey.digit1 => BlockType.heading1,
        PhysicalKeyboardKey.digit2 => BlockType.heading2,
        PhysicalKeyboardKey.digit3 => BlockType.heading3,
        PhysicalKeyboardKey.keyC => BlockType.codeBlock,
        _ => null,
      };
    } else if (shift && !alt) {
      type = switch (key) {
        PhysicalKeyboardKey.digit7 => BlockType.numberedList,
        PhysicalKeyboardKey.digit8 => BlockType.bulletList,
        PhysicalKeyboardKey.digit9 => BlockType.quote,
        _ => null,
      };
    } else {
      type = null;
    }
    return type == null ? null : () => _editor.setBlockType(type!);
  }

  /// Up/down by visual line, using the layout: aim just above/below the
  /// caret at the goal column and hit-test there. In a table: to the cell
  /// above or below, and into or out of the table at the same column.
  void _moveVertically({required bool up, required bool extend}) {
    final extent = _editor.selection.extent;
    final box = _renderFor(extent.blockId);
    if (box == null && _editor.document.contains(extent.blockId)) {
      // The caret is scrolled far off: back to it first, then move.
      _scrollToBlock(
        extent.blockId,
        (_) => _moveVertically(up: up, extend: extend),
      );
      return;
    }
    void fallback() => up
        ? _editor.moveToPreviousBlock(extend: extend)
        : _editor.moveToNextBlock(extend: extend);
    if (box == null) return fallback();
    final caret = box.caretRect(extent.offset);
    final goalX = _goalX ??= box.localToGlobal(caret.center).dx;
    final y = up ? caret.top - 1 : caret.bottom + 1;
    final document = _editor.document;

    DocPosition? target;
    if (y >= 0 && y <= box.size.height) {
      // Another line in the same paragraph (or cell). A table cell can be
      // taller than its text: below the last line is not another line.
      final offset = box.offsetAt(
        Offset(box.globalToLocal(Offset(goalX, 0)).dx, y),
      );
      if (box.caretRect(offset).top != caret.top) {
        target = DocPosition(extent.blockId, offset);
      }
    }
    if (target == null) {
      // Past this block: the next block in the same cell (or among the
      // top-level blocks); from a cell's first/last block, the cell above
      // or below; from a table's first/last row, the block beside the
      // table.
      final siblings = document.siblingsOf(extent.blockId);
      final k = document.indexInParent(extent.blockId) + (up ? -1 : 1);
      final cell = document.cellLocation(extent.blockId);
      Block? neighbour;
      if (k >= 0 && k < siblings.length) {
        neighbour = siblings[k];
      } else if (cell != null) {
        final table = document.blocks[cell.tableIndex] as TableBlock;
        // Below a merged cell is the row after its last one.
        final row = up
            ? cell.row - 1
            : cell.row + table.cellAt(cell.row, cell.column).rowSpan;
        final index = cell.tableIndex + (up ? -1 : 1);
        if (row >= 0 && row < table.rowCount) {
          target = _positionInRow(table, row, goalX, up: up);
        } else if (index < 0) {
          target = document.start;
        } else if (index >= document.length) {
          target = document.end;
        } else {
          neighbour = document.blocks[index];
        }
      } else {
        target = up ? document.start : document.end;
      }
      if (neighbour is TableBlock) {
        target = _positionInRow(
          neighbour,
          up ? neighbour.rowCount - 1 : 0,
          goalX,
          up: up,
        );
      } else if (neighbour != null) {
        if (_renderFor(neighbour.id) case final neighbourBox?) {
          final localX = neighbourBox.globalToLocal(Offset(goalX, 0)).dx;
          final localY = up ? neighbourBox.size.height - 1 : 1.0;
          target = DocPosition(
            neighbour.id,
            neighbourBox.offsetAt(Offset(localX, localY)),
          );
        }
      }
    }
    if (target == null) return fallback();
    _inVerticalMove = true;
    try {
      _editor.setSelection(
        extend
            ? DocSelection(base: _editor.selection.base, extent: target)
            : DocSelection.collapsed(target),
      );
    } finally {
      _inVerticalMove = false;
    }
  }

  /// The position in [row] of [table] under the goal column [goalX]: in
  /// the cell nearest to it, on its last line when coming from below
  /// ([up]), else on its first.
  DocPosition? _positionInRow(
    TableBlock table,
    int row,
    double goalX, {
    required bool up,
  }) {
    TableBlockCell? best;
    var bestDistance = double.infinity;
    for (final (_, cell) in table.cellsInRow(row)) {
      final box = _cellBox(cell.id);
      if (box == null) continue;
      final x = box.globalToLocal(Offset(goalX, 0)).dx;
      final distance = x < 0 ? -x : math.max(0.0, x - box.size.width);
      if (distance < bestDistance) {
        best = cell;
        bestDistance = distance;
      }
    }
    if (best == null) return null;
    final block = up ? best.blocks.last : best.blocks.first;
    final box = _renderFor(block.id);
    if (box == null) return null;
    final x = box.globalToLocal(Offset(goalX, 0)).dx.clamp(0.0, box.size.width);
    return DocPosition(
      block.id,
      box.offsetAt(Offset(x, up ? box.size.height - 1 : 1)),
    );
  }

  // ---------------------------------------------------------------------------
  // Clipboard

  /// What an editor last copied. The system clipboard only holds plain
  /// text; while it still holds [_copiedText], pasting inserts this
  /// content instead, keeping formatting, pictures and tables.
  static List<Block>? _copiedContent;
  static String? _copiedText;

  /// The copied content, if [text] (being pasted) is what was copied.
  static List<Block>? _copiedContentFor(String? text) {
    final copied = _copiedText;
    if (text == null || copied == null || text.length < 2) return null;
    return _normalizeLineBreaks(text) == copied ? _copiedContent : null;
  }

  static String _normalizeLineBreaks(String text) =>
      text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

  /// What copying the selection puts on the clipboard (plain text and
  /// HTML, for other apps), remembering the content itself for pasting in
  /// an editor. Null when nothing is selected.
  ({String text, String html})? _copy() {
    final content = _editor.selectedContent;
    if (content.isEmpty) return null;
    final text = _editor.selectedText;
    _copiedContent = content;
    _copiedText = text;
    return (text: text, html: _editor.selectedHtml);
  }

  /// Copies the selection to the system clipboard as plain text and HTML,
  /// so other apps (mail, office suites, browsers) keep its formatting.
  Future<void> copySelection() async {
    final data = _copy();
    if (data == null) return;
    await RichClipboard.write(text: data.text, html: data.html);
  }

  /// Copies the selection, then deletes it.
  Future<void> cutSelection() async {
    if (_editor.selection.isCollapsed || _readOnly) return;
    final copied = copySelection();
    _editor.deleteSelection();
    await copied;
  }

  /// Pastes the system clipboard at the selection: what an editor copied
  /// as it was, else its HTML (from a web page or an office suite,
  /// cleaned by the HTML parser), else its plain text.
  Future<void> paste() async {
    if (_readOnly) return;
    final data = await RichClipboard.read();
    if (mounted) _paste(data);
  }

  /// Pastes [data]; false if there was nothing to paste.
  bool _paste(RichClipboardData data) {
    final text = data.text;
    final html = data.html;
    final copied = _copiedContentFor(text);
    if (copied != null) {
      _editor.insertContent(copied);
      return true;
    }
    if (html != null && html.trim().isNotEmpty && _editor.insertHtml(html)) {
      return true;
    }
    if (text == null || text.isEmpty) return false;
    _editor.insertText(_normalizeLineBreaks(text));
    return true;
  }

  /// Stops listening to the browser's copy, cut and paste events.
  VoidCallback? _stopBrowserClipboard;

  /// In a browser, Cmd/Ctrl+C, X and V (and the browser's menus) go
  /// through its clipboard events, which carry HTML and need no
  /// permission. Only the focused editor answers them.
  void _listenToBrowserClipboard() {
    _stopBrowserClipboard = listenToBrowserClipboard(
      onCopy: () => _focusNode.hasFocus ? _copy() : null,
      onCut: () {
        if (!_focusNode.hasFocus || _readOnly) return null;
        final data = _copy();
        if (data != null) _editor.deleteSelection();
        return data;
      },
      onPaste: (data) {
        if (!_focusNode.hasFocus || _readOnly) return false;
        _hideMenu();
        return _paste(data);
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Context menu and selection toolbar

  final ContextMenuController _menu = ContextMenuController();

  /// Shows Cut, Copy, Paste and Select all (as the platform draws them)
  /// above [primaryAnchor], or below [secondaryAnchor] if there is no room.
  void _showMenu(Offset primaryAnchor, [Offset? secondaryAnchor]) {
    _menu.show(
      context: context,
      // Any touch or click outside the menu (the toolbar, a font list, the
      // text) closes it, as in the platforms' own text fields.
      contextMenuBuilder: (context) => TapRegion(
        onTapOutside: (_) => _hideMenu(),
        child: AdaptiveTextSelectionToolbar.buttonItems(
          anchors: TextSelectionToolbarAnchors(
            primaryAnchor: primaryAnchor,
            secondaryAnchor: secondaryAnchor,
          ),
          buttonItems: _menuItems(),
        ),
      ),
    );
  }

  void _hideMenu() {
    if (!_menu.isShown) return;
    _menu.remove();
    _menuClosedAt = _touchClock.elapsed;
  }

  /// When the menu last closed: a tap on the caret that closed it (by
  /// touching outside it) should not open it again.
  Duration? _menuClosedAt;

  bool get _menuJustClosed {
    final closed = _menuClosedAt;
    return closed != null &&
        _touchClock.elapsed - closed < const Duration(milliseconds: 500);
  }

  List<ContextMenuButtonItem> _menuItems() {
    void run(FutureOr<void> Function() action) {
      _hideMenu();
      _focusNode.requestFocus();
      action();
    }

    final selected = !_editor.selection.isCollapsed;
    final editable = !_readOnly;
    return [
      if (selected && editable)
        ContextMenuButtonItem(
          type: ContextMenuButtonType.cut,
          onPressed: () => run(cutSelection),
        ),
      if (selected)
        ContextMenuButtonItem(
          type: ContextMenuButtonType.copy,
          onPressed: () => run(copySelection),
        ),
      if (editable)
        ContextMenuButtonItem(
          type: ContextMenuButtonType.paste,
          onPressed: () => run(paste),
        ),
      ContextMenuButtonItem(
        type: ContextMenuButtonType.selectAll,
        onPressed: () => run(_editor.selectAll),
      ),
    ];
  }

  /// Right-click: the menu, at the pointer. Outside the selection, the
  /// caret moves there first.
  void _onSecondaryTap(TapUpDetails details) {
    _focusNode.requestFocus();
    final position = _positionAtGlobal(details.globalPosition);
    final document = _editor.document;
    final (start, end) = document.ordered(_editor.selection);
    if (position != null &&
        (document.compare(position, start) < 0 ||
            document.compare(position, end) > 0)) {
      _editor.setSelection(DocSelection.collapsed(position));
    }
    _showMenu(details.globalPosition);
  }

  /// Editors showing their own menu; the browser's is off while any is.
  static int _ownMenus = 0;

  void _disableBrowserMenu() {
    if (!kIsWeb) return;
    if (_ownMenus++ == 0 && BrowserContextMenu.enabled) {
      BrowserContextMenu.disableContextMenu();
    }
  }

  void _enableBrowserMenu() {
    if (!kIsWeb) return;
    if (--_ownMenus == 0 && !BrowserContextMenu.enabled) {
      BrowserContextMenu.enableContextMenu();
    }
  }

  // ---------------------------------------------------------------------------
  // Pointer

  /// 1 = caret, 2 = word, 3 = paragraph.
  int _clickCount = 0;
  Duration? _lastClickTime;
  Offset? _lastClickPosition;

  /// What the last press selected (caret, word or paragraph); dragging
  /// extends the selection from it in the same unit, like desktop editors.
  DocSelection? _dragAnchor;
  int _dragUnit = 1;

  // Drag and drop inside the editor: pressing on the selection (or on a
  // picture) and dragging moves it; with Alt (Option), copies it.

  /// Where the press on the selection was, until the button is released.
  Offset? _moveFrom;

  /// For a press on selected text: where the caret goes if the mouse
  /// doesn't move (a plain click in the selection).
  DocPosition? _moveClick;

  /// Where the dragged content would drop, once the mouse has moved.
  DocPosition? _dropTarget;

  /// Whether dropping copies (Alt/Option held) rather than moves.
  static bool get _dropCopies => HardwareKeyboard.instance.isAltPressed;

  /// Whether a press at [global] ([position], on [image] if any) is on
  /// the selection, so dragging should move it.
  bool _pressesSelection(
    Offset global,
    DocPosition position,
    ImageBlock? image,
  ) {
    final selection = _editor.selection;
    final document = _editor.document;
    if (selection.isCollapsed || document.cellRange(selection) != null) {
      return false;
    }
    final (start, end) = document.ordered(selection);
    if (image != null) {
      return document.compare(DocPosition(image.id, 0), start) >= 0 &&
          document.compare(DocPosition(image.id, 1), end) <= 0;
    }
    return document.compare(position, start) > 0 &&
        document.compare(position, end) < 0;
  }

  void _dragDropTo(Offset global) {
    final target = _positionAtGlobal(global);
    if (target != null && target != _dropTarget) {
      setState(() => _dropTarget = target);
    }
  }

  void _endMove(PointerEvent event) {
    final target = _dropTarget;
    final click = _moveClick;
    _moveFrom = null;
    _moveClick = null;
    if (target != null) {
      setState(() => _dropTarget = null);
      if (event is PointerUpEvent) {
        _editor.moveSelectionTo(target, copy: _dropCopies);
      }
    } else if (click != null && event is PointerUpEvent) {
      _editor.setSelection(DocSelection.collapsed(click));
    }
  }

  // Files dragged onto the editor from outside the app.

  late final VoidCallback _stopFileDrops;

  /// A file drag from outside is over this editor (it set [_dropTarget]).
  bool _fileDragOver = false;

  /// Whether [global] is over this editor and it takes dropped pictures.
  bool _takesDropAt(Offset global) {
    if (!widget.dropImages || _readOnly || !mounted) return false;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return false;
    return (Offset.zero & box.size).contains(box.globalToLocal(global));
  }

  @override
  void fileDragOver(Offset position) {
    if (_takesDropAt(position)) {
      _fileDragOver = true;
      _dragDropTo(position);
    } else {
      fileDragLeft();
    }
  }

  @override
  void fileDragLeft() {
    if (!_fileDragOver) return;
    _fileDragOver = false;
    if (mounted) setState(() => _dropTarget = null);
  }

  @override
  Future<void> filesDropped(Offset position, List<DroppedFile> files) async {
    fileDragLeft();
    if (!_takesDropAt(position)) return;
    final target = _positionAtGlobal(position);
    if (target == null) return;
    final images = <Block>[];
    for (final file in files) {
      final type = file.imageType;
      if (type == null || file.bytes.length > widget.maxDroppedImageBytes) {
        continue;
      }
      final src = widget.onImageDropped != null
          ? await widget.onImageDropped!(file)
          : 'data:$type;base64,${base64Encode(file.bytes)}';
      if (src != null) images.add(ImageBlock(id: 'dropped', src: src));
    }
    if (images.isEmpty || !mounted) return;
    _editor.insertContentAt(target, images);
    _focusNode.requestFocus();
  }

  final Stopwatch _touchClock = Stopwatch()..start();

  /// A table column (or the table's edge) is being dragged: the pointer
  /// belongs to the table, not to text selection.
  bool _resizingTable = false;

  void _onPointerDown(PointerDownEvent event) {
    _lastPointerKind = event.kind;
    // A touch tap decides itself (see _onTouchTap).
    if (event.kind != PointerDeviceKind.touch &&
        event.buttons & kSecondaryButton == 0) {
      _hideMenu();
    }
    if (event.kind != PointerDeviceKind.touch &&
        (_showHandles || _showCaretHandle)) {
      setState(() {
        _showHandles = false;
        _showCaretHandle = false;
      });
    }
    // The table's resize handle, deeper in the tree, has already taken it.
    if (_resizingTable) {
      _dragAnchor = null;
      return;
    }
    // Touch taps go through the tap recognizer so scrolling doesn't move the
    // caret; mice, trackpads and styluses select immediately.
    if (event.kind == PointerDeviceKind.touch) return;
    if (event.buttons & kPrimaryButton == 0) return;
    if (_linkModifierPressed || _readOnly) {
      final href = _linkAtGlobal(event.position);
      if (href != null && widget.onLinkTap != null) {
        _dragAnchor = null;
        widget.onLinkTap!(href);
        return;
      }
    }
    if (_toggleCheckboxAt(event.position)) {
      _dragAnchor = null;
      return;
    }
    final line = _tableLineAt(event.position);
    if (line != null) {
      _pressLine(line, extend: HardwareKeyboard.instance.isShiftPressed);
      return;
    }
    _press(event.position, event.timeStamp);
  }

  // ---------------------------------------------------------------------
  // Checklist boxes: a click or tap ticks the item, without moving the
  // caret (not while read-only).

  bool _overCheckbox = false;

  /// The checklist item whose box is drawn under [global], if any.
  String? _checkboxAt(Offset global) {
    for (final block in _editor.document.leaves) {
      if (block is! ParagraphBlock || block.type != BlockType.checkList) {
        continue;
      }
      final box = _renderFor(block.id);
      if (box == null || !box.attached) continue;
      final local = box.globalToLocal(global);
      // The box sits in the marker column before the text (left of it,
      // or right in right-to-left text), beside its first line.
      final firstLine = box.caretRect(0);
      final before = _editor.directionOf(block) == BlockDirection.rtl
          ? local.dx - box.size.width
          : -local.dx;
      if (before > 0 &&
          before <= widget.styles.listMarkerWidth &&
          local.dy >= firstLine.top - 2 &&
          local.dy <= firstLine.bottom + 2) {
        return block.id;
      }
    }
    return null;
  }

  /// Ticks or unticks the item whose box is under [global]; returns
  /// whether there was one.
  bool _toggleCheckboxAt(Offset global) {
    if (_readOnly) return false;
    final id = _checkboxAt(global);
    if (id == null) return false;
    _hideMenu();
    _editor.toggleChecked(id);
    return true;
  }

  // ---------------------------------------------------------------------
  // Links: ⌘/Ctrl-click opens, and the pointer becomes a hand over a link
  // while that key is held.

  Offset? _hoverPosition;
  bool _overLink = false;

  /// ⌘ on Apple platforms, Ctrl elsewhere, like other editors.
  static bool get _linkModifierPressed {
    final keyboard = HardwareKeyboard.instance;
    return switch (defaultTargetPlatform) {
      TargetPlatform.macOS || TargetPlatform.iOS => keyboard.isMetaPressed,
      _ => keyboard.isControlPressed,
    };
  }

  /// The href of the link drawn under [global], if any.
  String? _linkAtGlobal(Offset global) {
    {
      // Text and images, also in table cells.
      for (final block in _editor.document.leaves) {
        final box = _renderFor(block.id);
        if (box == null || !box.attached) continue;
        final local = box.globalToLocal(global);
        if (!(Offset.zero & box.size).contains(local)) continue;
        final index = box.characterAt(local);
        if (index == null || block is! ParagraphBlock) return null;
        final content = block.content;
        for (final mark in content.marksOfChar(index)) {
          if (mark.type == MarkType.link) return mark.href;
        }
        return null;
      }
    }
    return null;
  }

  void _updateLinkCursor() {
    final position = _hoverPosition;
    final over =
        widget.onLinkTap != null &&
        position != null &&
        (_linkModifierPressed || _readOnly) &&
        _linkAtGlobal(position) != null;
    if (over != _overLink && mounted) setState(() => _overLink = over);
  }

  void _onHover(PointerHoverEvent event) {
    _hoverPosition = event.position;
    _updateLinkCursor();
    final overCheckbox = !_readOnly && _checkboxAt(event.position) != null;
    if (overCheckbox != _overCheckbox) {
      setState(() => _overCheckbox = overCheckbox);
    }
    _setLineHover(_tableLineAt(event.position));
  }

  void _onExit(PointerExitEvent event) {
    _hoverPosition = null;
    _updateLinkCursor();
    if (_overCheckbox) setState(() => _overCheckbox = false);
    _setLineHover(null);
  }

  /// Pressing or releasing ⌘/Ctrl without moving the mouse updates the
  /// cursor too. Never consumes the key.
  bool _onModifiersChanged(KeyEvent event) {
    if (_hoverPosition != null) _updateLinkCursor();
    return false;
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (event.kind == PointerDeviceKind.touch || _resizingTable) return;
    final lineDrag = _lineDrag;
    if (lineDrag != null && event.buttons & kPrimaryButton != 0) {
      _dragLineTo(lineDrag, event.position);
      return;
    }
    final moveFrom = _moveFrom;
    if (moveFrom != null && event.buttons & kPrimaryButton != 0) {
      // Past a few pixels, it's a drag of the selection.
      if (_dropTarget == null &&
          (event.position - moveFrom).distance < kPrecisePointerPanSlop) {
        return;
      }
      _dragDropTo(event.position);
      _autoScroll(event.position, _dragDropTo);
      return;
    }
    if (event.buttons & kPrimaryButton == 0 || _dragAnchor == null) return;
    _dragTo(event.position);
    _autoScroll(event.position, _dragTo);
  }

  void _onPointerUp(PointerEvent event) {
    if (event.kind != PointerDeviceKind.touch) _stopAutoScroll();
    if (_moveFrom != null) _endMove(event);
    if (_lineDrag != null) setState(() => _lineDrag = null);
  }

  void _onTouchTap(TapUpDetails details) {
    if (details.kind != PointerDeviceKind.touch) return;
    if (_readOnly) {
      // A tap on a link opens it.
      final href = _linkAtGlobal(details.globalPosition);
      if (href != null && widget.onLinkTap != null) {
        _hideMenu();
        widget.onLinkTap!(href);
        return;
      }
    }
    if (_toggleCheckboxAt(details.globalPosition)) return;
    final line = _tableLineAt(details.globalPosition);
    if (line != null) {
      _hideMenu();
      _pressLine(line, extend: false);
      _lineDrag = null;
      _showSelectionMenu();
      return;
    }
    final before = _editor.selection;
    final hadMenu = _menu.isShown || _menuJustClosed;
    _hideMenu();
    _press(details.globalPosition, _touchClock.elapsed);
    final selection = _editor.selection;
    if (!selection.isCollapsed) {
      // A double tap selected a word, a triple tap the paragraph.
      setState(() => _showHandles = true);
      _showSelectionMenu();
    } else if (_clickCount == 1 &&
        selection == before &&
        !hadMenu &&
        !_readOnly) {
      // A tap on the caret: Paste and Select all.
      _showSelectionMenu();
    }
    if (selection.isCollapsed && !_readOnly) {
      setState(() => _showCaretHandle = true);
    }
  }

  // ---------------------------------------------------------------------------
  // Whole rows and columns: a click just left of a table's row selects
  // the row, just above a column the column; drag or Shift-click for more.

  /// How far outside the table (and inside it) the strips reach.
  static const double _lineOutside = 14;
  static const double _lineInside = 4;

  /// The row or column strip under the pointer, for its cursor.
  _TableLine? _lineHover;

  /// The rows or columns being chosen by dragging, from [_TableLine.index].
  _TableLine? _lineDrag;

  /// Where the last row or column selection started, for Shift-click.
  _TableLine? _lineAnchor;

  void _setLineHover(_TableLine? line) {
    final was = _lineHover;
    if (was?.tableId == line?.tableId && was?.row == line?.row) {
      _lineHover = line;
      return;
    }
    if (mounted) setState(() => _lineHover = line);
  }

  /// The row strip (left of a table) or column strip (above it) under
  /// [global], if any.
  _TableLine? _tableLineAt(Offset global) {
    for (final block in _editor.document.blocks) {
      if (block is! TableBlock) continue;
      final edges = _tableEdges(block);
      if (edges == null) continue;
      final (:bounds, :rowTops, :columnLefts) = edges;
      final inRows = global.dy >= bounds.top && global.dy < bounds.bottom;
      final inColumns = global.dx >= bounds.left && global.dx < bounds.right;
      if (inRows &&
          global.dx >= bounds.left - _lineOutside &&
          global.dx < bounds.left + _lineInside) {
        return (
          tableId: block.id,
          row: true,
          index: _indexAt(rowTops, global.dy),
        );
      }
      if (inColumns &&
          global.dy >= bounds.top - _lineOutside &&
          global.dy < bounds.top + _lineInside) {
        return (
          tableId: block.id,
          row: false,
          index: _indexAt(columnLefts, global.dx),
        );
      }
    }
    return null;
  }

  /// Table [table]'s outline on screen and where each row and column
  /// starts (null for one only covered by merged cells), from its cells.
  ({Rect bounds, List<double?> rowTops, List<double?> columnLefts})?
  _tableEdges(TableBlock table) {
    final rowTops = List<double?>.filled(table.rowCount, null);
    final columnLefts = List<double?>.filled(table.columnCount, null);
    Rect? bounds;
    for (var r = 0; r < table.rowCount; r++) {
      for (final (c, cell) in table.cellsInRow(r)) {
        if (table.ownerOf(r, c) != (r, c)) continue;
        final box = _cellBox(cell.id);
        if (box == null) return null;
        final rect = box.localToGlobal(Offset.zero) & box.size;
        rowTops[r] = rect.top;
        columnLefts[c] = rect.left;
        bounds = bounds == null ? rect : bounds.expandToInclude(rect);
      }
    }
    return bounds == null
        ? null
        : (bounds: bounds, rowTops: rowTops, columnLefts: columnLefts);
  }

  /// The last row (or column) starting at or before [at].
  static int _indexAt(List<double?> starts, double at) {
    var index = 0;
    for (var i = 0; i < starts.length; i++) {
      final start = starts[i];
      if (start != null && start <= at) index = i;
    }
    return index;
  }

  void _pressLine(_TableLine line, {required bool extend}) {
    _requestKeyboard();
    _dragAnchor = null;
    _clickCount = 0;
    final anchor = _lineAnchor;
    final from =
        extend &&
            anchor != null &&
            anchor.tableId == line.tableId &&
            anchor.row == line.row
        ? anchor
        : line;
    _lineAnchor = from;
    setState(() => _lineDrag = from);
    _selectLines(from, line.index);
  }

  void _selectLines(_TableLine from, int to) {
    final table = _editor.document.blockById(from.tableId);
    if (table is! TableBlock) return;
    // The start may be from before rows or columns were deleted.
    final last = (from.row ? table.rowCount : table.columnCount) - 1;
    final a = math.min(from.index, last);
    final b = math.min(to, last);
    if (from.row) {
      _editor.selectTableRows(from.tableId, a, b);
    } else {
      _editor.selectTableColumns(from.tableId, a, b);
    }
  }

  /// While dragging from a strip: the rows (or columns) up to the one
  /// under the pointer, wherever it is beside or over the table.
  void _dragLineTo(_TableLine from, Offset global) {
    final table = _editor.document.blockById(from.tableId);
    if (table is! TableBlock) return;
    final edges = _tableEdges(table);
    if (edges == null) return;
    _selectLines(
      from,
      from.row
          ? _indexAt(edges.rowTops, global.dy)
          : _indexAt(edges.columnLefts, global.dx),
    );
  }

  // ---------------------------------------------------------------------------
  // Touch selection: long press, handles

  /// How the last pointer that touched the editor is driven.
  PointerDeviceKind _lastPointerKind = PointerDeviceKind.mouse;

  bool get _touching => _lastPointerKind == PointerDeviceKind.touch;

  /// Selection handles are shown (once a touch made a selection, until the
  /// selection collapses or a mouse is used).
  bool _showHandles = false;

  bool get _handlesVisible => _showHandles && !_editor.selection.isCollapsed;

  /// A tap placed the caret: show a handle under it to drag it with a
  /// finger, until the text changes or a mouse is used.
  bool _showCaretHandle = false;
  Document? _documentSeen;

  bool get _caretHandleVisible {
    if (!_showCaretHandle || !_editor.selection.isCollapsed) return false;
    final id = _editor.selection.extent.blockId;
    final document = _editor.document;
    return document.contains(id) && document.blockById(id) is ParagraphBlock;
  }

  /// Selection handles or the caret handle are shown.
  bool get _anyHandleVisible => _handlesVisible || _caretHandleVisible;

  /// The handles follow these, placed in the blocks holding the
  /// selection's start and end (see PureEditorBlockBox.handleLinks).
  final LayerLink _startLink = LayerLink();
  final LayerLink _endLink = LayerLink();
  final OverlayPortalController _handlesPortal = OverlayPortalController();

  /// Bumped after each frame with handles, so they follow text that moved.
  final ValueNotifier<int> _handlesTick = ValueNotifier(0);

  static const double _handleRadius = 9;

  List<LayerLink> _handleLinksFor(String blockId) {
    if (_caretHandleVisible) {
      return _editor.selection.extent.blockId == blockId
          ? [_startLink]
          : const [];
    }
    if (!_handlesVisible) return const [];
    final (start, end) = _editor.document.ordered(_editor.selection);
    return [
      if (start.blockId == blockId) _startLink,
      if (end.blockId == blockId) _endLink,
    ];
  }

  void _onLongPressStart(LongPressStartDetails details) {
    if (!_touching) return;
    _requestKeyboard();
    final position = _positionAtGlobal(details.globalPosition);
    if (position == null) return;
    final word = _unitAt(position, 2);
    _dragAnchor = word;
    _dragUnit = 2;
    _hideMenu();
    _editor.setSelection(word);
    setState(() => _showHandles = true);
    HapticFeedback.selectionClick();
  }

  void _onLongPressMove(LongPressMoveUpdateDetails details) {
    if (!_touching) return;
    _dragTo(details.globalPosition);
    _autoScroll(details.globalPosition, _dragTo);
  }

  void _onLongPressEnd(LongPressEndDetails details) {
    _stopAutoScroll();
    if (!_touching) return;
    setState(() => _showHandles = true);
    _showSelectionMenu();
  }

  /// The caret rectangle of [position] in global coordinates.
  Rect? _globalCaretRect(DocPosition position) {
    final box = _renderFor(position.blockId);
    if (box == null) return null;
    final rect = box.caretRect(position.offset);
    return rect.shift(box.localToGlobal(Offset.zero));
  }

  /// The cut/copy/paste toolbar above the selection (below it when there
  /// is no room above).
  void _showSelectionMenu() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final (start, end) = _editor.document.ordered(_editor.selection);
      final top = _globalCaretRect(start);
      final bottom = _globalCaretRect(end);
      if (top == null || bottom == null) return;
      _showMenu(
        Offset((top.left + bottom.right) / 2, top.top),
        Offset(
          (top.left + bottom.right) / 2,
          bottom.bottom +
              (_caretHandleVisible
                  ? _caretKnobGap + _handleRadius * 2
                  : _handlesVisible
                  ? _handleRadius * 2
                  : 0),
        ),
      );
    });
    // After the next frame, which may not otherwise come (a tap on the
    // caret handle changes nothing).
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  /// The selection end a handle is being dragged from: the other end stays.
  DocPosition? _handleFixedEnd;
  double _handleLineHeight = 0;

  void _onHandleDragStart(bool isStart) {
    final (start, end) = _editor.document.ordered(_editor.selection);
    _handleFixedEnd = isStart ? end : start;
    _handleLineHeight = _globalCaretRect(isStart ? start : end)?.height ?? 0;
    _hideMenu();
  }

  void _onHandleDragUpdate(DragUpdateDetails details) {
    _dragHandleTo(details.globalPosition);
    _autoScroll(details.globalPosition, _dragHandleTo);
  }

  void _dragHandleTo(Offset global) {
    final fixed = _handleFixedEnd;
    if (fixed == null) return;
    // The finger is on the knob, below the line: aim at the line itself.
    final target = global.translate(0, -_handleRadius - _handleLineHeight / 2);
    final position = _positionAtGlobal(target);
    if (position == null || position == fixed) return;
    _editor.setSelection(DocSelection(base: fixed, extent: position));
  }

  void _onHandleDragEnd() {
    _stopAutoScroll();
    _handleFixedEnd = null;
    _showSelectionMenu();
  }

  // The caret handle: a knob under the caret.

  /// Gap between the caret's bottom and the knob.
  static const double _caretKnobGap = 4;

  void _onCaretHandleDragStart() {
    final caret = _globalCaretRect(_editor.selection.extent);
    _handleLineHeight = caret?.height ?? 0;
    _hideMenu();
  }

  void _onCaretHandleDragUpdate(DragUpdateDetails details) {
    _dragCaretTo(details.globalPosition);
    _autoScroll(details.globalPosition, _dragCaretTo);
  }

  void _dragCaretTo(Offset global) {
    // The finger is on the knob, below the line: aim at the line itself.
    final target = global.translate(
      0,
      -_caretKnobGap - _handleRadius - _handleLineHeight / 2,
    );
    final position = _positionAtGlobal(target);
    if (position == null || position == _editor.selection.extent) return;
    _editor.setSelection(DocSelection.collapsed(position));
  }

  void _onCaretHandleDragEnd() => _stopAutoScroll();

  Widget _caretHandle(DocPosition position) {
    final caret = _renderFor(position.blockId)?.caretRect(position.offset);
    if (caret == null) return const SizedBox.shrink();
    const touchSize = 44.0;
    final color =
        widget.caretColor ??
        DefaultSelectionStyle.of(context).cursorColor ??
        const Color(0xFF1A73E8);
    return Positioned(
      left: 0,
      top: 0,
      child: CompositedTransformFollower(
        link: _startLink,
        showWhenUnlinked: false,
        offset: Offset(caret.center.dx - touchSize / 2, caret.bottom),
        child: GestureDetector(
          key: const ValueKey('caret-handle'),
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onTap: _showSelectionMenu,
          onPanStart: (_) => _onCaretHandleDragStart(),
          onPanUpdate: _onCaretHandleDragUpdate,
          onPanEnd: (_) => _onCaretHandleDragEnd(),
          onPanCancel: _onCaretHandleDragEnd,
          child: SizedBox(
            width: touchSize,
            height: _caretKnobGap + _handleRadius * 2 + 12,
            child: CustomPaint(
              painter: _CaretKnobPainter(
                color: color,
                gap: _caretKnobGap,
                radius: _handleRadius,
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Scrolling while a handle, a long press or the mouse drags a selection
  // past the top or bottom of the editor.

  Timer? _autoScrollTimer;
  Offset _autoScrollPointer = Offset.zero;
  void Function(Offset global)? _autoScrollFollow;

  /// How far from the editor's top or bottom edge scrolling starts.
  static const double _autoScrollZone = 48;

  /// The fastest scrolling, in pixels per tick (about 60 a second).
  static const double _autoScrollMaxStep = 20;

  /// Starts (or keeps up, or stops) scrolling for a drag at [global];
  /// after each step [follow] is called again with the pointer, so the
  /// selection keeps up with the text moving under it.
  void _autoScroll(Offset global, void Function(Offset global) follow) {
    _autoScrollPointer = global;
    _autoScrollFollow = follow;
    if (_autoScrollStep(global) == 0) return _stopAutoScroll();
    _autoScrollTimer ??= Timer.periodic(
      const Duration(milliseconds: 16),
      (_) => _autoScrollTick(),
    );
  }

  void _stopAutoScroll() {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = null;
    _autoScrollFollow = null;
  }

  void _autoScrollTick() {
    final step = _autoScrollStep(_autoScrollPointer);
    if (step == 0 || !mounted || !_scrollController.hasClients) {
      return _stopAutoScroll();
    }
    final position = _scrollController.position;
    final target = (position.pixels + step).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (target == position.pixels) return; // At the top or bottom.
    position.jumpTo(target);
    final follow = _autoScrollFollow;
    final pointer = _autoScrollPointer;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted && follow != null && _autoScrollFollow == follow) {
        follow(pointer);
      }
    });
  }

  /// How much to scroll per tick for a pointer at [global]: negative near
  /// the top (or above it), positive near the bottom, faster the closer
  /// (or further past) it is; 0 elsewhere.
  double _autoScrollStep(Offset global) {
    if (!_scrollController.hasClients) return 0;
    final viewport = _scrollController.position.context.notificationContext
        ?.findRenderObject();
    if (viewport is! RenderBox || !viewport.hasSize) return 0;
    final rect = viewport.localToGlobal(Offset.zero) & viewport.size;
    const zone = _autoScrollZone;
    double speed(double depth) =>
        _autoScrollMaxStep * (depth / zone).clamp(0.15, 1.0);
    if (global.dy < rect.top + zone) return -speed(rect.top + zone - global.dy);
    if (global.dy > rect.bottom - zone) {
      return speed(global.dy - (rect.bottom - zone));
    }
    return 0;
  }

  Widget _buildHandles(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: _handlesTick,
      builder: (context, _, _) {
        if (_caretHandleVisible) {
          return Stack(children: [_caretHandle(_editor.selection.extent)]);
        }
        if (!_handlesVisible) return const SizedBox.shrink();
        final (start, end) = _editor.document.ordered(_editor.selection);
        return Stack(
          children: [
            _handle(start, _startLink, isStart: true),
            _handle(end, _endLink, isStart: false),
          ],
        );
      },
    );
  }

  Widget _handle(
    DocPosition position,
    LayerLink link, {
    required bool isStart,
  }) {
    final caret = _renderFor(position.blockId)?.caretRect(position.offset);
    if (caret == null) return const SizedBox.shrink();
    const touchSize = 40.0;
    final color =
        widget.caretColor ??
        DefaultSelectionStyle.of(context).cursorColor ??
        const Color(0xFF1A73E8);
    return Positioned(
      left: 0,
      top: 0,
      child: CompositedTransformFollower(
        link: link,
        showWhenUnlinked: false,
        offset: Offset(caret.center.dx - touchSize / 2, caret.top),
        child: GestureDetector(
          key: ValueKey(
            isStart ? 'selection-handle-start' : 'selection-handle-end',
          ),
          behavior: HitTestBehavior.translucent,
          dragStartBehavior: DragStartBehavior.down,
          onPanStart: (_) => _onHandleDragStart(isStart),
          onPanUpdate: _onHandleDragUpdate,
          onPanEnd: (_) => _onHandleDragEnd(),
          onPanCancel: _onHandleDragEnd,
          child: SizedBox(
            width: touchSize,
            height: caret.height + _handleRadius * 2 + 8,
            child: CustomPaint(
              painter: _HandlePainter(
                color: color,
                lineHeight: caret.height,
                radius: _handleRadius,
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _press(Offset global, Duration time) {
    _requestKeyboard();
    final lastTime = _lastClickTime;
    final lastPosition = _lastClickPosition;
    final repeated =
        lastTime != null &&
        lastPosition != null &&
        time - lastTime <= kDoubleTapTimeout &&
        (global - lastPosition).distance <= kDoubleTapSlop;
    _clickCount = repeated ? (_clickCount % 3) + 1 : 1;
    _lastClickTime = time;
    _lastClickPosition = global;

    final position = _positionAtGlobal(global);
    if (position == null) return;
    final image = _imageAtGlobal(global);
    final shift = HardwareKeyboard.instance.isShiftPressed;
    if (_clickCount == 1 &&
        !shift &&
        !_readOnly &&
        _pressesSelection(global, position, image)) {
      // Maybe the start of a drag: decided when the mouse moves.
      _dragAnchor = null;
      _moveFrom = global;
      _moveClick = image == null ? position : null;
      return;
    }
    if (image != null && !shift) {
      final whole = DocSelection(
        base: DocPosition(image.id, 0),
        extent: DocPosition(image.id, 1),
      );
      _dragAnchor = whole;
      _dragUnit = 1;
      _editor.setSelection(whole);
      if (_clickCount == 2 && !_readOnly) widget.onImageRequested?.call();
      // Dragging a picture moves it.
      if (!_readOnly) {
        _dragAnchor = null;
        _moveFrom = global;
      }
      return;
    }
    if (_clickCount == 1 && HardwareKeyboard.instance.isShiftPressed) {
      final base = _editor.selection.base;
      _dragAnchor = DocSelection.collapsed(base);
      _dragUnit = 1;
      _editor.setSelection(DocSelection(base: base, extent: position));
      return;
    }
    final unit = _unitAt(position, _clickCount);
    _dragAnchor = unit;
    _dragUnit = _clickCount;
    _editor.setSelection(unit);
  }

  void _dragTo(Offset global) {
    final anchor = _dragAnchor;
    final position = _positionAtGlobal(global);
    if (anchor == null || position == null) return;
    final document = _editor.document;
    final (anchorStart, anchorEnd) = document.ordered(anchor);
    final (unitStart, unitEnd) = document.ordered(_unitAt(position, _dragUnit));
    _editor.setSelection(
      document.compare(unitStart, anchorStart) < 0
          ? DocSelection(base: anchorEnd, extent: unitStart)
          : DocSelection(base: anchorStart, extent: unitEnd),
    );
  }

  /// The caret (1), word (2) or whole paragraph (3) at [position].
  DocSelection _unitAt(DocPosition position, int unit) {
    final id = position.blockId;
    switch (unit) {
      case 2:
        final box = _renderFor(id);
        if (box == null) return DocSelection.collapsed(position);
        final word = box.wordAt(position.offset);
        return DocSelection(
          base: DocPosition(id, word.start),
          extent: DocPosition(id, word.end),
        );
      case 3:
        return DocSelection(
          base: DocPosition(id, 0),
          extent: DocPosition(id, _editor.document.blockById(id).length),
        );
      default:
        return DocSelection.collapsed(position);
    }
  }

  // ---------------------------------------------------------------------------
  // Hit-testing and geometry

  PureEditorBlockBox? _renderFor(String blockId) {
    final object = _blockKeys[blockId]?.currentContext?.findRenderObject();
    return object is PureEditorBlockBox && object.attached && object.hasSize
        ? object
        : null;
  }

  /// The image drawn under [global] (not just beside it), if any.
  ImageBlock? _imageAtGlobal(Offset global) {
    for (final block in _editor.document.leaves) {
      if (block is! ImageBlock) continue;
      final box = _renderFor(block.id);
      if (box == null) continue;
      if ((Offset.zero & box.size).contains(box.globalToLocal(global))) {
        return block;
      }
    }
    return null;
  }

  /// Image providers by src, so rebuilding doesn't decode embedded images
  /// again (a new MemoryImage is a new image to Flutter).
  final Map<String, ImageProvider?> _imageProviders = {};

  ImageProvider? _providerFor(String src) {
    if (_imageProviders.length > 64) {
      final inUse = {
        for (final b in _editor.document.leaves)
          if (b is ImageBlock) b.src,
      };
      _imageProviders.removeWhere((src, _) => !inUse.contains(src));
    }
    return _imageProviders.putIfAbsent(src, () => widget.imageProvider(src));
  }

  /// Document position under [global]. Points between blocks go to the
  /// nearest block; points above the first or below the last block go to the
  /// document start or end. Only blocks currently laid out are considered.
  DocPosition? _positionAtGlobal(Offset global) {
    final document = _editor.document;
    PureEditorBlockBox? best;
    String? bestId;
    var bestDistance = double.infinity;
    // Among blocks at the point's height (a picture the text flows around
    // and the text beside it), the one nearest sideways.
    var bestSideways = double.infinity;
    // Blocks below the point seen since one at its height.
    var below = 0;
    for (final block in document.blocks) {
      final box = _renderFor(block.id);
      if (box == null) continue;
      final local = box.globalToLocal(global);
      final dy = local.dy;
      final distance = dy < 0
          ? -dy
          : (dy > box.size.height ? dy - box.size.height : 0.0);
      final dx = local.dx;
      final sideways = dx < 0
          ? -dx
          : (dx > box.size.width ? dx - box.size.width : 0.0);
      if (distance < bestDistance ||
          distance == bestDistance && sideways < bestSideways) {
        best = box;
        bestId = block.id;
        bestDistance = distance;
        bestSideways = sideways;
      }
      if (distance == 0 && sideways == 0) break;
      // Past the blocks at the point's height: the rest are further down.
      // Not at once: beside a picture the text flows around, its caption
      // (lower down) comes before the text (see _items).
      if (bestDistance == 0 && dy < 0 && ++below > _maxFlowBlocks + 1) {
        break;
      }
    }
    if (best == null || bestId == null) return null;

    final local = best.globalToLocal(global);
    if (local.dy < 0 && bestId == document.blocks.first.id) {
      return document.start;
    }
    if (local.dy > best.size.height && bestId == document.blocks.last.id) {
      return document.end;
    }
    final block = document.blockById(bestId);
    if (block is TableBlock) return _positionInTable(block, best, global);
    final clamped = Offset(local.dx, local.dy.clamp(0, best.size.height - 0.5));
    return DocPosition(bestId, best.offsetAt(clamped));
  }

  /// Position for a point on (or near) [table]: in the cell under it (or
  /// the nearest cell), at the nearest of that cell's blocks; just
  /// before/after the table for points left/right of it.
  DocPosition _positionInTable(
    TableBlock table,
    PureEditorBlockBox tableBox,
    Offset global,
  ) {
    final local = tableBox.globalToLocal(global);
    if (local.dx < 0) return DocPosition(table.id, 0);
    if (local.dx > tableBox.size.width) return DocPosition(table.id, 1);
    TableBlockCell? bestCell;
    var bestDistance = double.infinity;
    for (final cell in table.cells) {
      final box = _cellBox(cell.id);
      if (box == null) continue;
      final distance = _distanceTo(box, global);
      if (distance < bestDistance) {
        bestCell = cell;
        bestDistance = distance;
      }
      if (distance == 0) break;
    }
    // The block in the cell nearest to the point, by height.
    PureEditorBlockBox? best;
    String? bestId;
    bestDistance = double.infinity;
    for (final block in bestCell?.blocks ?? const <Block>[]) {
      final box = _renderFor(block.id);
      if (box == null) continue;
      final dy = box.globalToLocal(global).dy;
      final distance = dy < 0 ? -dy : math.max(0.0, dy - box.size.height);
      if (distance < bestDistance) {
        best = box;
        bestId = block.id;
        bestDistance = distance;
      }
    }
    if (best == null || bestId == null) {
      return DocPosition(table.id, tableBox.offsetAt(local));
    }
    final p = best.globalToLocal(global);
    return DocPosition(
      bestId,
      best.offsetAt(
        Offset(
          p.dx.clamp(0.0, best.size.width),
          p.dy.clamp(0.0, best.size.height - 0.5),
        ),
      ),
    );
  }

  /// How far [global] is from [box] (0 inside it).
  static double _distanceTo(RenderBox box, Offset global) {
    final p = box.globalToLocal(global);
    final dx = p.dx < 0 ? -p.dx : math.max(0.0, p.dx - box.size.width);
    final dy = p.dy < 0 ? -p.dy : math.max(0.0, p.dy - box.size.height);
    return dx * dx + dy * dy;
  }

  GlobalKey _cellKeyFor(String cellId) => _cellKeys.putIfAbsent(
    cellId,
    () => GlobalKey(debugLabel: 'cell $cellId'),
  );

  /// The laid-out box of table cell [cellId], with its padding.
  RenderBox? _cellBox(String cellId) {
    final object = _cellKeys[cellId]?.currentContext?.findRenderObject();
    return object is RenderBox && object.attached && object.hasSize
        ? object
        : null;
  }

  /// The on-screen keyboard's height when last seen.
  double _keyboardInset = 0;

  /// When the on-screen keyboard opens or grows, the editor shrinks under
  /// it: bring the caret back into view (once the new layout is done).
  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final inset = View.of(context).viewInsets.bottom;
    final grew = inset > _keyboardInset;
    _keyboardInset = inset;
    if (!grew || !_focusNode.hasFocus) return;
    // Where the caret's bottom is in the scrolled content, measured now:
    // once the editor shrinks, its line may be too far down to be laid out.
    final caretBottom = _caretContentBottom();
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (caretBottom == null || !_scrollController.hasClients) {
        return _showCaretOnScreen();
      }
      final position = _scrollController.position;
      const margin = 8.0;
      final visibleEnd = position.pixels + position.viewportDimension;
      if (caretBottom + margin > visibleEnd) {
        position.jumpTo(
          (caretBottom + margin - position.viewportDimension).clamp(
            position.minScrollExtent,
            position.maxScrollExtent,
          ),
        );
      }
      SchedulerBinding.instance.addPostFrameCallback(
        (_) => _showCaretOnScreen(),
      );
    });
  }

  /// The caret's bottom edge as a scroll offset of the editor's list.
  double? _caretContentBottom() {
    if (!_scrollController.hasClients) return null;
    final extent = _editor.selection.extent;
    final box = _renderFor(extent.blockId);
    final viewport = _scrollController.position.context.notificationContext
        ?.findRenderObject();
    if (box == null || viewport is! RenderBox || !viewport.hasSize) {
      return null;
    }
    final caret = box.caretRect(extent.offset);
    final bottom = box.localToGlobal(caret.bottomLeft, ancestor: viewport).dy;
    return _scrollController.position.pixels + bottom;
  }

  void _showCaretOnScreen() {
    if (!mounted) return;
    final extent = _editor.selection.extent;
    _scrollToBlock(extent.blockId, (box) {
      box.showOnScreen(rect: box.caretRect(extent.offset).inflate(8));
      // Already after layout: the hidden text box follows the caret now.
      if (_focusNode.hasFocus) _updateImeGeometry();
    });
  }

  /// The most text blocks laid out next to one picture the text flows
  /// around; more than enough to cover a picture of usual size.
  static const _maxFlowBlocks = 30;

  Document? _itemsDocument;
  List<(int, int)> _itemsCache = const [];

  /// The pictures the text flows around, as of the last [_items].
  Set<String> _floating = const {};

  /// Each item's index in [_items], by its first block's id.
  Map<String, int> _itemIndex = const {};

  /// The list's items, as ranges of top-level block indices: one block
  /// each, but a picture the text flows around comes with its caption and
  /// the text blocks after it.
  List<(int, int)> _items(Document document) {
    if (identical(document, _itemsDocument)) return _itemsCache;
    final blocks = document.blocks;
    final items = <(int, int)>[];
    var i = 0;
    while (i < blocks.length) {
      final block = blocks[i];
      var end = i + 1;
      if (block is ImageBlock && block.align.isFloat) {
        if (end < blocks.length && _isCaption(blocks[end])) end++;
        final flowStart = end;
        while (end < blocks.length &&
            end - flowStart < _maxFlowBlocks &&
            blocks[end] is ParagraphBlock) {
          end++;
        }
      }
      items.add((i, end));
      i = end;
    }
    // A picture that starts or stops floating gets a new view rather than
    // moving its old one into or out of the group: the list builds its
    // items during layout, and a view moved then can't re-attach the
    // image bar's overlay (an assertion, and a red screen).
    final floating = {
      for (final block in blocks)
        if (block is ImageBlock && block.align.isFloat) block.id,
    };
    for (final id in floating.difference(_floating)) {
      _blockKeys.remove(id);
    }
    for (final id in _floating.difference(floating)) {
      _blockKeys.remove(id);
    }
    _floating = floating;
    _itemIndex = {
      for (var i = 0; i < items.length; i++) blocks[items[i].$1].id: i,
    };
    _itemsDocument = document;
    return _itemsCache = items;
  }

  static bool _isCaption(Block block) =>
      block is ParagraphBlock && block.type == BlockType.caption;

  Widget _itemView(
    _Look look,
    Document document,
    (int, int) item, {
    required ({int first, int last})? selected,
  }) {
    final (start, end) = item;
    final blocks = document.blocks;
    final ordinals = _ordinals(document);
    final spacing = widget.paragraphSpacing;
    Widget view(int i, {bool bare = false}) => _blockView(
      look,
      blocks,
      i,
      ordinals: ordinals,
      selected: selected,
      spacing: spacing,
      bare: bare,
    );
    final image = blocks[start];
    if (image is! ImageBlock || !image.align.isFloat) return view(start);
    final hasCaption = start + 1 < end && _isCaption(blocks[start + 1]);
    final flowStart = hasCaption ? start + 2 : start + 1;
    return FloatGroup(
      right: image.align == ImageAlign.floatRight,
      picture: view(start, bare: true),
      caption: hasCaption ? view(start + 1, bare: true) : null,
      flow: [for (var i = flowStart; i < end; i++) view(i)],
      bottomGap: end < blocks.length || flowStart < end ? spacing : 0,
      captionGap: spacing / 3,
    );
  }

  Document? _ordinalsDocument;
  List<int?> _ordinalsCache = const [];

  /// List numbers, recomputed only when the document changes.
  List<int?> _ordinals(Document document) {
    if (!identical(document, _ordinalsDocument)) {
      _ordinalsDocument = document;
      _ordinalsCache = listOrdinals(document.blocks);
    }
    return _ordinalsCache;
  }

  GlobalKey _keyFor(String blockId) =>
      _blockKeys.putIfAbsent(blockId, () => GlobalKey(debugLabel: blockId));

  // ---------------------------------------------------------------------------
  // Build

  @override
  Widget build(BuildContext context) {
    // Empty lines run the app's way.
    _editor.defaultDirection = Directionality.of(context) == TextDirection.rtl
        ? BlockDirection.rtl
        : BlockDirection.ltr;
    final document = widget.controller.document;
    final selection = widget.controller.selection;
    final (start, end) = document.ordered(selection);
    final startIndex = document.indexOf(start.blockId);
    final endIndex = document.indexOf(end.blockId);

    final style = DefaultTextStyle.of(context).style.merge(widget.style);
    final selectionStyle = DefaultSelectionStyle.of(context);
    final caretColor =
        widget.caretColor ??
        selectionStyle.cursorColor ??
        const Color(0xFF1A73E8);
    final selectionColor =
        widget.selectionColor ??
        selectionStyle.selectionColor ??
        const Color(0x661A73E8);
    final drop = _dropTarget;
    final showCaret =
        drop != null ||
        _focusNode.hasFocus &&
            _caretVisible &&
            selection.isCollapsed &&
            !_readOnly;
    final look = _Look(
      style: style,
      selection: selection,
      start: start,
      end: end,
      caretColor: caretColor,
      selectionColor: selectionColor,
      showCaret: showCaret,
      selectedImage: _editor.selectedImage?.id,
      caret: drop ?? selection.extent,
    );
    final topSelected = selection.isCollapsed
        ? null
        : (first: startIndex, last: endIndex);

    final editor = Focus(
      focusNode: _focusNode,
      autofocus: widget.autofocus,
      onKeyEvent: _onKey,
      child: MouseRegion(
        cursor: _resizingTable
            ? SystemMouseCursors.resizeColumn
            : (_lineDrag?.row ?? _lineHover?.row) == true
            ? SystemMouseCursors.resizeRight
            : (_lineDrag?.row ?? _lineHover?.row) == false
            ? SystemMouseCursors.resizeDown
            : _dropTarget != null
            ? (_dropCopies ? SystemMouseCursors.copy : SystemMouseCursors.move)
            : _overLink || _overCheckbox
            ? SystemMouseCursors.click
            : SystemMouseCursors.text,
        onHover: _onHover,
        onExit: _onExit,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _onPointerDown,
          onPointerMove: _onPointerMove,
          onPointerUp: _onPointerUp,
          onPointerCancel: _onPointerUp,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: _onTouchTap,
            onSecondaryTapUp: _onSecondaryTap,
            onLongPressStart: _onLongPressStart,
            onLongPressMoveUpdate: _onLongPressMove,
            onLongPressEnd: _onLongPressEnd,
            child: Semantics(
              container: true,
              label: widget.semanticsLabel,
              child: ListView.builder(
                controller: _scrollController,
                padding: widget.padding,
                itemCount: _items(document).length,
                // Items are keyed by their first block, so when blocks come
                // or go above one, the list moves its view rather than
                // building another item's in its place (the view's own
                // GlobalKey moving it then: in an app that builds the editor
                // during layout, a picture's image bar can't follow).
                findChildIndexCallback: (key) =>
                    key is ValueKey<String> ? _itemIndex[key.value] : null,
                itemBuilder: (context, i) {
                  final item = _items(document)[i];
                  return KeyedSubtree(
                    key: ValueKey(document.blocks[item.$1].id),
                    child: _itemView(
                      look,
                      document,
                      item,
                      selected: topSelected,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    if (_anyHandleVisible || _handlesPortal.isShowing) {
      // After layout: the handles' places depend on it, and the portal
      // may not be shown or hidden during build.
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (!_anyHandleVisible) {
          if (_handlesPortal.isShowing) _handlesPortal.hide();
          return;
        }
        if (!_handlesPortal.isShowing) _handlesPortal.show();
        _handlesTick.value++;
      });
    }
    final find = widget.controller.find;
    final withFind = widget.showFindBar && find.isOpen
        ? Stack(
            children: [
              editor,
              Positioned(
                top: 8,
                right: 8,
                left: 8,
                child: Align(
                  alignment: Alignment.topRight,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: FindBar(
                      controller: find,
                      canReplace: !_readOnly,
                      onClose: _focusNode.requestFocus,
                    ),
                  ),
                ),
              ),
            ],
          )
        : editor;
    final withHandles = OverlayPortal(
      controller: _handlesPortal,
      overlayChildBuilder: _buildHandles,
      child: OverlayPortal(
        controller: _slashPortal,
        overlayChildBuilder: _buildSlashMenu,
        child: withFind,
      ),
    );
    final background = widget.backgroundColor;
    return background == null
        ? withHandles
        : ColoredBox(color: background, child: withHandles);
  }

  /// The view of block [i] of [siblings] (the document's blocks, or a
  /// table cell's). [selected] gives the indices in [siblings] of the
  /// selection's first and last block, when the selection is (partly) in
  /// this list; [spacing] goes between blocks.
  /// The placeholder for [block] if it is the document's only block and
  /// empty.
  TextSpan? _placeholderFor(ParagraphBlock block, TextStyle style) {
    final text = widget.placeholder;
    if (text == null || text.isEmpty || block.length != 0) return null;
    final blocks = _editor.document.blocks;
    if (blocks.length != 1 || blocks.first.id != block.id) return null;
    final color = style.color ?? const Color(0xFF000000);
    return TextSpan(
      text: text,
      style: style
          .copyWith(color: color.withValues(alpha: color.a * 0.4))
          .merge(widget.placeholderStyle),
    );
  }

  Widget _blockView(
    _Look look,
    List<Block> siblings,
    int i, {
    required List<int?> ordinals,
    required ({int first, int last})? selected,
    required double spacing,
    bool bare = false,
  }) {
    final block = siblings[i];
    final start = look.start;
    final end = look.end;
    final inSelection =
        selected != null && i >= selected.first && i <= selected.last;
    final previous = i > 0 ? siblings[i - 1] : null;
    final next = i + 1 < siblings.length ? siblings[i + 1] : null;
    final bottom = next == null
        ? 0.0
        // A caption sits close under its picture.
        : block is ImageBlock &&
              next is ParagraphBlock &&
              next.type == BlockType.caption
        ? spacing / 3
        : spacing;
    switch (block) {
      case ImageBlock():
        final picture = ImageBlockView(
          key: _keyFor(block.id),
          image: block,
          provider: _providerFor(block.src),
          caretColor: look.caretColor,
          selectionColor: look.selectionColor,
          highlighted:
              inSelection &&
              (i > selected.first || start.offset == 0) &&
              (i < selected.last || end.offset == 1),
          // Not while it is being dragged somewhere else.
          showControls:
              look.selectedImage == block.id &&
              !_readOnly &&
              _dropTarget == null,
          handleLinks: _handleLinksFor(block.id),
          caretOffset: block.id == look.caret.blockId
              ? look.caret.offset
              : null,
          showCaret: look.showCaret,
          onResized: (width) => _editor.updateImage(block.id, width: width),
          onAlign: (align) => _editor.updateImage(block.id, align: align),
          onCaption: () {
            _editor.editCaption(block.id);
            _focusNode.requestFocus();
          },
          onEdit: widget.onImageRequested,
          onDelete: () {
            _editor.selectImage(block.id);
            _editor.deleteSelection();
            _focusNode.requestFocus();
          },
        );
        // In a picture's group (see _itemView), placed by the group.
        if (bare) return picture;
        return Padding(
          padding: EdgeInsets.only(bottom: bottom),
          child: Align(
            alignment: switch (block.align.side) {
              ImageAlign.right => Alignment.centerRight,
              ImageAlign.center => Alignment.center,
              _ => Alignment.centerLeft,
            },
            child: picture,
          ),
        );
      case DividerBlock():
        final fontSize = look.style.fontSize ?? 14;
        return Padding(
          padding: EdgeInsets.only(bottom: bottom),
          child: DividerBlockView(
            key: _keyFor(block.id),
            height: MediaQuery.textScalerOf(context).scale(fontSize * 1.5),
            color: widget.styles.dividerColor,
            thickness: widget.styles.dividerThickness,
            caretColor: look.caretColor,
            selectionColor: look.selectionColor,
            highlighted:
                inSelection &&
                (i > selected.first || start.offset == 0) &&
                (i < selected.last || end.offset == 1),
            caretOffset: block.id == look.caret.blockId
                ? look.caret.offset
                : null,
            showCaret: look.showCaret,
            handleLinks: _handleLinksFor(block.id),
            semanticsLabel: PureEditorStrings.of(context).horizontalLine,
          ),
        );
      case TableBlock():
        return Padding(
          padding: EdgeInsets.only(bottom: bottom),
          // Left-aligned at its own width (narrower than the page when its
          // columns have widths).
          child: Align(
            alignment: Alignment.centerLeft,
            child: _tableView(
              block,
              look,
              highlighted:
                  inSelection &&
                  (i > selected.first ||
                      (start.blockId == block.id && start.offset == 0)) &&
                  (i < selected.last ||
                      (end.blockId == block.id && end.offset == 1)),
            ),
          ),
        );
      case ParagraphBlock(:final format):
        final type = format.type;
        final grouped = type == BlockType.quote || type == BlockType.codeBlock;
        final sameAsNext = next is ParagraphBlock && next.type == type;
        final sameAsPrevious =
            previous is ParagraphBlock && previous.type == type;
        var textStyle = widget.styles.blockStyle(type, look.style);
        final checkedStyle = widget.styles.checkedItemStyle;
        if (format.checked && checkedStyle != null) {
          textStyle = textStyle.merge(checkedStyle);
        }
        final gap = next == null
            ? 0.0
            : grouped && sameAsNext
            ? 0.0
            : type.isList && next is ParagraphBlock && next.type.isList
            ? spacing / 2
            : spacing;
        return Padding(
          padding: EdgeInsets.only(bottom: bare ? 0 : gap),
          // Each block runs its own way: list markers, quote bars and the
          // start side follow it.
          child: Directionality(
            textDirection: _editor.directionOf(block) == BlockDirection.rtl
                ? TextDirection.rtl
                : TextDirection.ltr,
            child: BlockFrame(
              format: format,
              textStyle: textStyle,
              styles: widget.styles,
              ordinal: ordinals[i],
              onToggleChecked: _readOnly
                  ? null
                  : () => _editor.toggleChecked(block.id),
              checkboxLabel: block.text,
              groupStart: !sameAsPrevious,
              groupEnd: !sameAsNext,
              child: ParagraphBlockView(
                key: _keyFor(block.id),
                content: block.content,
                style: textStyle,
                textAlign: switch (format.alignment) {
                  BlockAlignment.start => TextAlign.start,
                  BlockAlignment.left => TextAlign.left,
                  BlockAlignment.center => TextAlign.center,
                  BlockAlignment.right => TextAlign.right,
                  BlockAlignment.justify => TextAlign.justify,
                },
                styles: widget.styles,
                caretColor: look.caretColor,
                selectionColor: look.selectionColor,
                selection: inSelection
                    ? TextRange(
                        start: i == selected.first ? start.offset : 0,
                        end: i == selected.last ? end.offset : block.length,
                      )
                    : null,
                selectsLineBreak: inSelection && i < selected.last,
                composing:
                    block.id == _imeBlockId &&
                        !_composing.isCollapsed &&
                        _composing.end <= block.length
                    ? _composing
                    : null,
                caretOffset: block.id == look.caret.blockId
                    ? look.caret.offset
                    : null,
                showCaret: look.showCaret,
                handleLinks: _handleLinksFor(block.id),
                findMatches: widget.controller.find.matchesIn(block.id),
                findMatchColor: widget.findMatchColor,
                placeholder: _placeholderFor(block, textStyle),
                semantics: _paragraphSemantics(
                  block,
                  look,
                  ordinal: ordinals[i],
                ),
              ),
            ),
          ),
        );
    }
  }

  /// What screen readers are told about paragraph [block].
  ParagraphSemantics _paragraphSemantics(
    ParagraphBlock block,
    _Look look, {
    int? ordinal,
  }) {
    final selection = look.selection;
    final extent = selection.extent;
    final hasCaret = extent.blockId == block.id;
    TextSelection? inBlock;
    if (hasCaret) {
      final base = selection.base;
      final baseOffset = base.blockId == block.id
          ? base.offset
          // From another block: before it, or after it.
          : (look.start == base ? 0 : block.length);
      inBlock = TextSelection(
        baseOffset: baseOffset,
        extentOffset: extent.offset,
      );
    }
    final type = block.type;
    return ParagraphSemantics(
      blockId: block.id,
      actions: _semanticsActions,
      editable: !_readOnly,
      focused: hasCaret && _focusNode.hasFocus,
      selection: inBlock,
      headingLevel: switch (type) {
        BlockType.heading1 => 1,
        BlockType.heading2 => 2,
        BlockType.heading3 => 3,
        _ => 0,
      },
      prefix: type == BlockType.bulletList || type == BlockType.numberedList
          ? widget.styles.listMarker(type, block.indent, ordinal)
          : null,
      hint: block.length == 0 && _placeholderFor(block, look.style) != null
          ? widget.placeholder
          : null,
    );
  }

  Widget _tableView(TableBlock table, _Look look, {required bool highlighted}) {
    final document = _editor.document;
    final selection = look.selection;
    final cellRange = document.cellRange(selection);
    final selectedCells = cellRange?.table.id == table.id ? cellRange : null;
    // A selection inside one cell is drawn by that cell's blocks; selected
    // cells are tinted by the table instead.
    final selectionCell = selection.isCollapsed
        ? null
        : document.cellOf(look.start.blockId);
    final inOneCell =
        selectionCell != null &&
        document.cellOf(look.end.blockId)?.id == selectionCell.id;
    final headerLook = look.copyWith(
      style: look.style.copyWith(fontWeight: FontWeight.bold),
    );
    return TableBlockView(
      key: _keyFor(table.id),
      table: table,
      styles: widget.styles,
      caretColor: look.caretColor,
      selectionColor: look.selectionColor,
      highlighted: highlighted,
      selectedCells: selectedCells,
      caretOffset: table.id == look.caret.blockId ? look.caret.offset : null,
      showCaret: look.showCaret,
      cellKey: (cell) => _cellKeyFor(cell.id),
      handleLinks: _handleLinksFor(table.id),
      showGuides: !_readOnly,
      onColumnWidthsChanged: _readOnly
          ? null
          : (widths) => _editor.setTableColumnWidths(table.id, widths),
      onResizeStart: () => setState(() => _resizingTable = true),
      onResizeEnd: () => setState(() => _resizingTable = false),
      cellBuilder: (cell, row, column) {
        final selected = inOneCell && selectionCell.id == cell.id
            ? (
                first: document.indexInParent(look.start.blockId),
                last: document.indexInParent(look.end.blockId),
              )
            : null;
        final ordinals = listOrdinals(cell.blocks);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var k = 0; k < cell.blocks.length; k++)
              _blockView(
                table.headerRow && row == 0 ? headerLook : look,
                cell.blocks,
                k,
                ordinals: ordinals,
                selected: selected,
                spacing: widget.paragraphSpacing / 2,
              ),
          ],
        );
      },
    );
  }
}

/// What every block view needs to know about the editor's state and look.
class _Look {
  const _Look({
    required this.style,
    required this.selection,
    required this.start,
    required this.end,
    required this.caretColor,
    required this.selectionColor,
    required this.showCaret,
    required this.selectedImage,
    required this.caret,
  });

  final TextStyle style;
  final DocSelection selection;

  /// The selection's ends in document order.
  final DocPosition start;
  final DocPosition end;
  final Color caretColor;
  final Color selectionColor;
  final bool showCaret;

  /// The id of the image selected on its own (showing its controls).
  final String? selectedImage;

  /// Where the caret is drawn: the selection's extent, or where dragged
  /// content would drop.
  final DocPosition caret;

  _Look copyWith({TextStyle? style}) => _Look(
    style: style ?? this.style,
    selection: selection,
    start: start,
    end: end,
    caretColor: caretColor,
    selectionColor: selectionColor,
    showCaret: showCaret,
    selectedImage: selectedImage,
    caret: caret,
  );
}

/// A touch selection handle: a thin bar along the line and a round knob
/// under it, to drag with a finger.
class _HandlePainter extends CustomPainter {
  _HandlePainter({
    required this.color,
    required this.lineHeight,
    required this.radius,
  });

  final Color color;
  final double lineHeight;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final x = size.width / 2;
    canvas.drawRect(Rect.fromLTWH(x - 1, 0, 2, lineHeight), paint);
    canvas.drawCircle(Offset(x, lineHeight + radius), radius, paint);
  }

  @override
  bool shouldRepaint(_HandlePainter old) =>
      old.color != color ||
      old.lineHeight != lineHeight ||
      old.radius != radius;
}

/// The caret handle: a short stem under the caret and a round knob, to
/// drag the caret with a finger.
class _CaretKnobPainter extends CustomPainter {
  _CaretKnobPainter({
    required this.color,
    required this.gap,
    required this.radius,
  });

  final Color color;
  final double gap;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final x = size.width / 2;
    canvas.drawRect(Rect.fromLTWH(x - 1, 0, 2, gap + radius), paint);
    canvas.drawCircle(Offset(x, gap + radius), radius, paint);
  }

  @override
  bool shouldRepaint(_CaretKnobPainter old) =>
      old.color != color || old.gap != gap || old.radius != radius;
}

/// A table's row ([row] true) or column, by [index].
typedef _TableLine = ({String tableId, bool row, int index});

/// Screen reader actions in a paragraph, done by the editor.
class _SemanticsActions implements ParagraphSemanticsActions {
  _SemanticsActions(this._state);

  final _PureEditorState _state;
  Editor get _editor => _state._editor;

  @override
  void activate(String blockId) {
    _state._focusNode.requestFocus();
    _state._requestKeyboard();
    if (_editor.selection.extent.blockId != blockId &&
        _editor.document.contains(blockId)) {
      final block = _editor.document.blockById(blockId);
      _editor.setSelection(
        DocSelection.collapsed(DocPosition(blockId, block.length)),
      );
    }
  }

  @override
  void setSelection(String blockId, TextSelection selection) {
    if (!_editor.document.contains(blockId)) return;
    final length = _editor.document.blockById(blockId).length;
    int clamp(int offset) => offset.clamp(0, length);
    _editor.setSelection(
      DocSelection(
        base: DocPosition(blockId, clamp(selection.baseOffset)),
        extent: DocPosition(blockId, clamp(selection.extentOffset)),
      ),
    );
  }

  @override
  void moveCaret({
    required bool forward,
    required bool byWord,
    required bool extend,
  }) {
    switch ((forward, byWord)) {
      case (true, false):
        _editor.moveRight(extend: extend);
      case (false, false):
        _editor.moveLeft(extend: extend);
      case (true, true):
        _editor.moveWordRight(extend: extend);
      case (false, true):
        _editor.moveWordLeft(extend: extend);
    }
  }

  @override
  void copy() => _state.copySelection();

  @override
  void cut() => _state.cutSelection();

  @override
  void paste() => _state.paste();
}
