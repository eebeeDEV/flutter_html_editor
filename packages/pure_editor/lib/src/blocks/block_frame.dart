import 'package:pure_editor_core/pure_editor_core.dart';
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
    this.onToggleChecked,
    this.checkboxLabel,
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

  /// A screen reader ticks or unticks the checklist item; null while
  /// read-only.
  final VoidCallback? onToggleChecked;

  /// What screen readers call a checklist item's box: the item's text.
  final String? checkboxLabel;

  @override
  Widget build(BuildContext context) {
    final type = format.type;
    if (type.isList) {
      return Padding(
        padding: EdgeInsetsDirectional.only(
          start: format.indent * styles.listIndent,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: styles.listMarkerWidth,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: type == BlockType.checkList
                    ? Semantics(
                        container: true,
                        checked: format.checked,
                        enabled: onToggleChecked != null,
                        label: checkboxLabel,
                        onTap: onToggleChecked,
                        child: _CheckBox(
                          checked: format.checked,
                          textStyle: textStyle,
                          styles: styles,
                        ),
                      )
                    // The paragraph reads its bullet or number itself.
                    : ExcludeSemantics(
                        child: Text(
                          styles.listMarker(type, format.indent, ordinal),
                          style: textStyle,
                          textAlign: TextAlign.end,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.visible,
                        ),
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
        padding: const EdgeInsetsDirectional.only(start: 14),
        decoration: BoxDecoration(
          border: BorderDirectional(
            start: BorderSide(color: styles.quoteBorderColor, width: 3),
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

/// A checklist item's box, as high as its first line of text and at the
/// end of the marker column (next to the text). The editor view handles clicks on it.
class _CheckBox extends StatelessWidget {
  const _CheckBox({
    required this.checked,
    required this.textStyle,
    required this.styles,
  });

  final bool checked;
  final TextStyle textStyle;
  final PureEditorStyles styles;

  @override
  Widget build(BuildContext context) {
    final fontSize = textStyle.fontSize ?? 14;
    final lineHeight = fontSize * (textStyle.height ?? 1.2);
    final side = (fontSize * 1.05).clamp(12.0, 22.0);
    return SizedBox(
      height: MediaQuery.textScalerOf(context).scale(lineHeight),
      child: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: CustomPaint(
          size: Size.square(side),
          painter: _CheckBoxPainter(
            checked: checked,
            border: styles.checkboxColorOn(textStyle),
            fill: styles.checkedColorOn(textStyle),
          ),
        ),
      ),
    );
  }
}

class _CheckBoxPainter extends CustomPainter {
  const _CheckBoxPainter({
    required this.checked,
    required this.border,
    required this.fill,
  });

  final bool checked;
  final Color border;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    final box = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(1),
      Radius.circular(size.width * 0.2),
    );
    if (!checked) {
      canvas.drawRRect(
        box,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = border,
      );
      return;
    }
    canvas.drawRRect(box, Paint()..color = fill);
    final w = size.width;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.24, w * 0.52)
        ..lineTo(w * 0.42, w * 0.70)
        ..lineTo(w * 0.77, w * 0.32),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.13
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFFFFFFFF),
    );
  }

  @override
  bool shouldRepaint(_CheckBoxPainter old) =>
      old.checked != checked || old.border != border || old.fill != fill;
}
