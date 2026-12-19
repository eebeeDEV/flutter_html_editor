import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:flutter/material.dart';

import 'blocks/image_block_view.dart';
import 'editor_controller.dart';
import 'editor_dialog.dart';
import 'editor_strings.dart';

/// A picture chosen by the app, e.g. from a file picker: its `src`
/// (usually a `data:image/...;base64,...` URI, which embeds it in the
/// document) and a name to show.
typedef PickedImage = ({String src, String name});

/// Asks for an image address (or a file, with [pickImage]) and a
/// description. Edits the selected image, or inserts a new one at the
/// caret. Then focuses [refocus], usually the editor.
///
/// The address is checked with `sanitizeImageSrc`; `example.com/a.png`
/// becomes `https://example.com/a.png`.
Future<void> showImageDialog(
  BuildContext context,
  PureEditorController controller, {
  FocusNode? refocus,
  Future<PickedImage?> Function()? pickImage,
  PureEditorImageProvider imageProvider = defaultPureEditorImageProvider,
}) async {
  final editor = controller.editor;
  final current = editor.selectedImage;
  // The dialog opens above the app: it gets the texts of where it opens.
  final strings = PureEditorStrings.of(context);
  final result = await showDialog<({String src, String alt})>(
    context: context,
    builder: (context) => PureEditorStringsScope(
      strings: strings,
      child: _ImageDialog(
        initial: current,
        pickImage: pickImage,
        imageProvider: imageProvider,
      ),
    ),
  );
  if (result != null) {
    if (current != null && editor.document.contains(current.id)) {
      editor.updateImage(current.id, src: result.src, alt: result.alt);
    } else {
      editor.insertImage(result.src, alt: result.alt);
    }
  }
  refocus?.requestFocus();
}

class _ImageDialog extends StatefulWidget {
  const _ImageDialog({
    this.initial,
    this.pickImage,
    required this.imageProvider,
  });

  final ImageBlock? initial;
  final Future<PickedImage?> Function()? pickImage;
  final PureEditorImageProvider imageProvider;

  @override
  State<_ImageDialog> createState() => _ImageDialogState();
}

class _ImageDialogState extends State<_ImageDialog> {
  late final _address = TextEditingController(
    text: _isEmbedded(widget.initial?.src) ? '' : widget.initial?.src ?? '',
  );
  late final _alt = TextEditingController(text: widget.initial?.alt ?? '');

  /// A picture from [_ImageDialog.pickImage] (or an embedded picture being
  /// edited, with no name), used instead of the address.
  PickedImage? _picked;
  String? _error;

  /// The source shown in the preview.
  String? _previewSrc;

  static bool _isEmbedded(String? src) => src?.startsWith('data:') ?? false;

  @override
  void initState() {
    super.initState();
    final src = widget.initial?.src;
    if (_isEmbedded(src)) _picked = (src: src!, name: '');
    _previewSrc = src;
  }

  @override
  void dispose() {
    _address.dispose();
    _alt.dispose();
    super.dispose();
  }

  /// The source from the address field, made absolute and checked.
  String? _addressSrc() {
    var input = _address.text.trim();
    if (input.isEmpty) return null;
    final looksLikeDomain =
        !input.contains(':') &&
        !input.startsWith(RegExp(r'[/#?.]')) &&
        RegExp(r'^[\w-]+(\.[\w-]+)+(/|$)').hasMatch(input);
    if (looksLikeDomain) input = 'https://$input';
    return sanitizeImageSrc(input);
  }

  Future<void> _pick() async {
    final picked = await widget.pickImage?.call();
    if (picked == null || !mounted) return;
    final src = sanitizeImageSrc(picked.src);
    setState(() {
      if (src == null) {
        _error = PureEditorStrings.of(context).unsupportedImageFile;
        return;
      }
      _picked = (src: src, name: picked.name);
      _previewSrc = src;
      _error = null;
      // A description of the previous picture no longer fits; the file name
      // (without extension) is a start for a new one.
      final oldAlt = widget.initial?.alt ?? '';
      if (_alt.text.isEmpty || (oldAlt.isNotEmpty && _alt.text == oldAlt)) {
        _alt.text = picked.name.replaceFirst(RegExp(r'\.[^.]*$'), '');
      }
    });
  }

  void _apply() {
    final src = _picked?.src ?? _addressSrc();
    if (src == null) {
      setState(
        () => _error = _address.text.trim().isEmpty
            ? PureEditorStrings.of(context).enterImageAddress
            : PureEditorStrings.of(context).imageAddressNotAllowed,
      );
      return;
    }
    Navigator.of(context).pop((src: src, alt: _alt.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final picked = _picked;
    final preview = _previewSrc == null
        ? null
        : widget.imageProvider(_previewSrc!);
    final colors = Theme.of(context).colorScheme;
    final strings = PureEditorStrings.of(context);
    return EditorDialog(
      title: widget.initial == null ? strings.insertImage : strings.editImage,
      width: 420,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EditorField(
            label: picked == null ? strings.imageAddress : strings.picture,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: picked == null
                      ? TextField(
                          controller: _address,
                          autofocus: true,
                          keyboardType: TextInputType.url,
                          decoration: InputDecoration(
                            hintText: 'https://example.com/picture.png',
                            errorText: _error,
                          ),
                          onChanged: (_) => setState(() {
                            _error = null;
                            _previewSrc = _addressSrc();
                          }),
                          onSubmitted: (_) => _apply(),
                        )
                      : InputDecorator(
                          decoration: InputDecoration(
                            errorText: _error,
                            contentPadding: const EdgeInsets.fromLTRB(
                              10,
                              2,
                              2,
                              2,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.image_outlined,
                                size: 18,
                                color: colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  picked.name.isEmpty
                                      ? strings.embeddedImage
                                      : picked.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              IconButton(
                                tooltip: strings.useAddressInstead,
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.close, size: 16),
                                onPressed: () => setState(() {
                                  _picked = null;
                                  _previewSrc = _addressSrc();
                                }),
                              ),
                            ],
                          ),
                        ),
                ),
                if (widget.pickImage != null) ...[
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: _pick,
                    icon: const Icon(Icons.upload_file, size: 18),
                    label: Text(strings.chooseFile),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          EditorField(
            label: strings.imageDescription,
            child: TextField(
              controller: _alt,
              decoration: InputDecoration(
                hintText: strings.imageDescriptionHint,
              ),
              onSubmitted: (_) => _apply(),
            ),
          ),
          if (preview != null) ...[
            const SizedBox(height: 16),
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: SizedBox(
                  height: 140,
                  child: Image(
                    image: preview,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stack) => Center(
                      child: Text(
                        strings.imageCantLoad,
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(strings.cancel),
        ),
        FilledButton(
          onPressed: _apply,
          child: Text(widget.initial == null ? strings.insert : strings.save),
        ),
      ],
    );
  }
}
