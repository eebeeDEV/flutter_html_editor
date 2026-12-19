import 'package:editor_core/editor_core.dart';
import 'package:flutter/widgets.dart';

import '../editor_styles.dart';

/// The decoration around a text block: list bullet/number and nesting
/// inset, quote bar, code block background. The text itself is [child]
/// (a `ParagraphBlockView`), which keeps doing all caret, selection and
/// hit-testing work; clicks on the frame land on the nearest text position.
class BlockFrame extends StatelessWidget {
  const BlockFrame({
    super.key,
    required this.format,
    required this.textStyle,
    required this.styles,
    required this.child,
    this.ordinal,
    this.groupStart = true,
    this.groupEnd = true,
  });

  final BlockFormat format;

  /// The block's text style, so the list marker lines up with the text.
  final TextStyle textStyle;
  final PureEditorStyles styles;
  final Widget child;

  /// Number of a numbered list item.
  final int? ordinal;

  /// Whether this is the first / last of consecutive blocks of the same
  /// type, for quotes and code blocks drawn as one box.
  final bool groupStart;
  final bool groupEnd;

  @override
  Widget build(BuildContext context) {
    final type = format.type;
    if (type.isList) {
      return Padding(
        padding: EdgeInsets.only(left: format.indent * styles.listIndent),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: styles.listMarkerWidth,
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text(
                  styles.listMarker(type, format.indent, ordinal),
                  style: textStyle,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                ),
              ),
            ),
            Expanded(child: child),
          ],
        ),
      );
    }
    return switch (type) {
      BlockType.quote => Container(
        padding: const EdgeInsets.only(left: 14),
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: styles.quoteBorderColor, width: 3),
          ),
        ),
        child: child,
      ),
      BlockType.codeBlock => Container(
        padding: EdgeInsets.fromLTRB(
          12,
          groupStart ? 10 : 0,
          12,
          groupEnd ? 10 : 0,
        ),
        decoration: BoxDecoration(
          color: styles.codeBlockBackground,
          borderRadius: BorderRadius.vertical(
            top: groupStart ? const Radius.circular(6) : Radius.zero,
            bottom: groupEnd ? const Radius.circular(6) : Radius.zero,
          ),
        ),
        child: child,
      ),
      BlockType.heading1 || BlockType.heading2 || BlockType.heading3 => Padding(
        padding: EdgeInsets.only(top: groupStart ? 6 : 0),
        child: child,
      ),
      _ => child,
    };
  }
}
