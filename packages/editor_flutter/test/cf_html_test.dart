import 'dart:convert';

import 'package:editor_flutter/editor_flutter.dart';
import 'package:editor_flutter/src/clipboard/cf_html.dart';
import 'package:flutter_test/flutter_test.dart';

/// The header's value for [key].
int offset(String data, String key) =>
    int.parse(RegExp('$key:(\\d+)').firstMatch(data)!.group(1)!);

void main() {
  test('the offsets point at the HTML and the fragment, in bytes', () {
    const html = '<p>Café <b>ünïcode</b> 🎉</p>';
    final bytes = CfHtml.encode(html);
    final text = latin1.decode(bytes);
    String between(String a, String b) =>
        utf8.decode(bytes.sublist(offset(text, a), offset(text, b)));

    expect(text, startsWith('Version:0.9\r\nStartHTML:'));
    expect(between('StartFragment', 'EndFragment'), html);
    expect(between('StartHTML', 'EndHTML'), startsWith('<html><body>'));
    expect(between('StartHTML', 'EndHTML'), endsWith('</body></html>'));
    expect(offset(text, 'EndHTML'), bytes.length);
  });

  test('round trip', () {
    for (final html in [
      '<p>plain</p>',
      '<table><tr><td>a</td></tr></table>',
      '<p>Ελληνικά, 日本語, 👩‍💻</p>',
    ]) {
      final decoded = CfHtml.decode([...CfHtml.encode(html), 0]);
      expect(decoded, contains(html));
      expect(
        serializeHtml(parseHtml(decoded!)),
        serializeHtml(parseHtml(html)),
      );
    }
  });

  test("a browser's copy: the fragment comes from its markers", () {
    const page =
        '<html>\r\n<body>\r\n<!--StartFragment--><span style="color: '
        'rgb(198, 40, 40);">red</span> text<!--EndFragment-->\r\n'
        '</body>\r\n</html>';
    final body = utf8.encode(page);
    const headerLength = 105; // 'Version:1.0' header, below.
    final fragStart =
        headerLength +
        utf8.encode(page.split('<!--StartFragment-->')[0]).length +
        '<!--StartFragment-->'.length;
    final fragEnd =
        headerLength + utf8.encode(page.split('<!--EndFragment-->')[0]).length;
    String d(int v) => v.toString().padLeft(10, '0');
    final header =
        'Version:1.0\r\nStartHTML:${d(headerLength)}\r\n'
        'EndHTML:${d(headerLength + body.length)}\r\n'
        'StartFragment:${d(fragStart)}\r\nEndFragment:${d(fragEnd)}\r\n';
    expect(header.length, headerLength);
    final html = CfHtml.decode([...ascii.encode(header), ...body, 0])!;
    expect(html, isNot(contains('StartFragment')));
    final doc = parseHtml(html);
    expect(doc.toPlainText(), 'red text');
  });

  test("Word's copy: a whole document with styles in its head", () {
    const page =
        '<html xmlns:o="urn:schemas-microsoft-com:office:office">\r\n'
        '<head><meta charset="utf-8"><style><!-- p.MsoNormal {margin:0cm;} '
        '--></style></head>\r\n<body lang=EN-US>\r\n<!--StartFragment-->'
        '<p class=MsoNormal><b>Bold</b> and <i>italic</i><o:p></o:p></p>'
        '<!--EndFragment-->\r\n</body>\r\n</html>';
    final body = utf8.encode(page);
    String d(int v) => v.toString().padLeft(10, '0');
    // Offsets of -1 for the fragment: some apps give only the HTML.
    final header =
        'Version:0.9\r\nStartHTML:${d(105)}\r\n'
        'EndHTML:${d(105 + body.length)}\r\n'
        'StartFragment:-000000001\r\nEndFragment:-000000001\r\n';
    expect(header.length, 105);
    final html = CfHtml.decode([...ascii.encode(header), ...body])!;
    final doc = parseHtml(html);
    expect(doc.toPlainText(), 'Bold and italic');
  });

  test('no header, no offsets or nothing: what follows, or null', () {
    expect(CfHtml.decode(utf8.encode('<p>raw</p>')), '<p>raw</p>');
    expect(CfHtml.decode(const []), isNull);
    expect(
      CfHtml.decode(ascii.encode('Version:0.9\r\nStartHTML:-1\r\n')),
      isNull,
    );
  });
}
