import 'dart:convert';

/// Windows' "HTML Format" on the clipboard: UTF-8 text starting with a
/// header of byte offsets, then the HTML, where comments mark the part
/// that was copied:
///
/// ```text
/// Version:0.9
/// StartHTML:0000000105
/// EndHTML:0000000199
/// StartFragment:0000000141
/// EndFragment:0000000163
/// <html><body>
/// <!--StartFragment--><b>Hi</b><!--EndFragment-->
/// </body></html>
/// ```
///
/// Kept apart from the Windows calls so it can be tested anywhere.
abstract final class CfHtml {
  static const _startMarker = '<!--StartFragment-->';
  static const _endMarker = '<!--EndFragment-->';

  /// [html] (a fragment, as the editor copies it) in the format, as UTF-8
  /// bytes without the closing zero.
  static List<int> encode(String html) {
    const before = '<html><body>\r\n$_startMarker';
    const after = '$_endMarker\r\n</body></html>';
    // Every offset has 10 digits, so the header's length is known before
    // the offsets are.
    String header(int startHtml, int endHtml, int startFrag, int endFrag) =>
        'Version:0.9\r\n'
        'StartHTML:${_digits(startHtml)}\r\n'
        'EndHTML:${_digits(endHtml)}\r\n'
        'StartFragment:${_digits(startFrag)}\r\n'
        'EndFragment:${_digits(endFrag)}\r\n';
    final headerLength = header(0, 0, 0, 0).length;
    final beforeBytes = utf8.encode(before);
    final fragment = utf8.encode(html);
    final afterBytes = utf8.encode(after);
    final startFragment = headerLength + beforeBytes.length;
    final endFragment = startFragment + fragment.length;
    final endHtml = endFragment + afterBytes.length;
    return [
      ...ascii.encode(
        header(headerLength, endHtml, startFragment, endFragment),
      ),
      ...beforeBytes,
      ...fragment,
      ...afterBytes,
    ];
  }

  /// The HTML in [bytes] (the clipboard's data, up to any closing zero):
  /// from StartHTML to EndHTML, so styles and the table around copied
  /// cells come along, else the fragment, else whatever follows the
  /// header. Null when it holds no HTML.
  static String? decode(List<int> bytes) {
    final zero = bytes.indexOf(0);
    if (zero >= 0) bytes = bytes.sublist(0, zero);
    // The header is ASCII; read it from the start, line by line.
    final offsets = <String, int>{};
    var headerEnd = 0;
    while (headerEnd < bytes.length) {
      var lineEnd = headerEnd;
      while (lineEnd < bytes.length &&
          bytes[lineEnd] != 0x0A &&
          bytes[lineEnd] != 0x0D) {
        lineEnd++;
      }
      final line = latin1.decode(bytes.sublist(headerEnd, lineEnd));
      final colon = line.indexOf(':');
      if (colon <= 0 || line.startsWith('<')) break;
      final value = int.tryParse(line.substring(colon + 1).trim());
      if (value != null) offsets[line.substring(0, colon)] = value;
      headerEnd = lineEnd;
      while (headerEnd < bytes.length &&
          (bytes[headerEnd] == 0x0A || bytes[headerEnd] == 0x0D)) {
        headerEnd++;
      }
    }

    String? slice(String start, String end) {
      final a = offsets[start];
      final b = offsets[end];
      if (a == null || b == null || a < 0 || b < a || b > bytes.length) {
        return null;
      }
      return utf8.decode(bytes.sublist(a, b), allowMalformed: true);
    }

    final html =
        slice('StartHTML', 'EndHTML') ??
        slice('StartFragment', 'EndFragment') ??
        utf8.decode(bytes.sublist(headerEnd), allowMalformed: true);
    final cleaned = html
        .replaceAll(_startMarker, '')
        .replaceAll(_endMarker, '')
        .trim();
    return cleaned.isEmpty ? null : cleaned;
  }

  static String _digits(int value) => value.toString().padLeft(10, '0');
}
