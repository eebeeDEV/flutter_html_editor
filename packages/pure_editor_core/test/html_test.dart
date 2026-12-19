import 'package:pure_editor_core/pure_editor_core.dart';
import 'package:test/test.dart';

/// Parse then serialize, without the trailing newline.
String roundTrip(String input) => serializeHtml(parseHtml(input)).trim();

void main() {
  group('serializeHtml', () {
    test('nests marks and reuses open tags', () {
      final doc = Document([
        ParagraphBlock(
          id: 'p',
          content: InlineText([
            TextRun('bold ', {Mark.bold}),
            TextRun('both', {Mark.bold, Mark.italic}),
            TextRun(' plain'),
          ]),
        ),
      ]);
      expect(
        serializeHtml(doc).trim(),
        '<p><strong>bold <em>both</em></strong> plain</p>',
      );
    });

    test('link is outermost', () {
      final doc = Document([
        ParagraphBlock(
          id: 'p',
          content: InlineText.plain('x', {Mark.code, const Mark.link('/a')}),
        ),
      ]);
      expect(
        serializeHtml(doc).trim(),
        '<p><a href="/a"><code>x</code></a></p>',
      );
    });

    test('escapes text and attributes', () {
      final doc = Document([
        ParagraphBlock(
          id: 'p',
          content: InlineText([
            TextRun('<b>&"', {const Mark.link('/?a=1&b="2"')}),
          ]),
        ),
      ]);
      expect(
        serializeHtml(doc).trim(),
        '<p><a href="/?a=1&amp;b=&quot;2&quot;">&lt;b&gt;&amp;"</a></p>',
      );
    });

    test('empty paragraph becomes <p><br></p>', () {
      expect(serializeHtml(Document.empty()).trim(), '<p><br></p>');
    });
  });

  group('parseHtml', () {
    test('round-trips its own output', () {
      const html =
          '<p><strong>bold <em>both</em></strong> plain</p>\n'
          '<p><br></p>\n'
          '<p><a href="https://example.com/?q=1&amp;r=2">link</a> '
          '<u>u</u> <s>s</s> <code>c</code></p>';
      expect(roundTrip(html), html);
    });

    test('tag aliases', () {
      expect(
        roundTrip('<b>b</b><i>i</i><ins>u</ins><del>s</del><kbd>k</kbd>'),
        '<p><strong>b</strong><em>i</em><u>u</u><s>s</s><code>k</code></p>',
      );
    });

    test(
      'unsupported block tags start paragraphs; nesting adds no blank lines',
      () {
        expect(
          roundTrip(
            '<div><div><section>Title</section></div><div>a</div><p>b</p></div>',
          ),
          '<p>Title</p>\n<p>a</p>\n<p>b</p>',
        );
      },
    );

    test('br splits a paragraph; <p><br></p> is an empty paragraph', () {
      expect(
        roundTrip('<p>a<br>b</p><p><br></p><p>c</p>'),
        '<p>a</p>\n<p>b</p>\n<p><br></p>\n<p>c</p>',
      );
    });

    test('text outside tags becomes a paragraph', () {
      expect(roundTrip('just text'), '<p>just text</p>');
      expect(roundTrip(''), '<p><br></p>');
    });

    test('collapses whitespace like a browser', () {
      expect(
        roundTrip('<p>\n  hello   <b> big </b>\n world  </p>'),
        '<p>hello <strong>big </strong>world</p>',
      );
    });

    test('keeps whitespace and lines in <pre>', () {
      expect(
        roundTrip('<pre>\na  b\n  c</pre>'),
        '<pre><code>a  b\n  c</code></pre>',
      );
    });

    test('decodes entities', () {
      final doc = parseHtml(
        '<p>&lt;3 &amp; &eacute;&#233;&#xE9; &nbsp;&bogus;</p>',
      );
      expect(doc.toPlainText(), '<3 & ééé \u00A0&bogus;');
    });

    test('inline styles (Google Docs / Word paste)', () {
      expect(
        roundTrip(
          '<b style="font-weight:normal;" id="docs-internal-guid">'
          '<span style="font-weight:700">B</span>'
          '<span style="font-style:italic">I</span>'
          '<span style="text-decoration:underline line-through">US</span>'
          'plain</b>',
        ),
        '<p><strong>B</strong><em>I</em><u><s>US</s></u>plain</p>',
      );
    });

    test('mismatched and unclosed tags do not leak marks', () {
      expect(
        roundTrip('<p><b>a<i>b</b>c</p><p>d'),
        '<p><strong>a<em>b</em></strong>c</p>\n<p>d</p>',
      );
    });

    test('ignores comments, doctype and unknown tags (keeps their text)', () {
      expect(
        roundTrip('<!DOCTYPE html><!-- note --><custom-tag>hi</custom-tag>'),
        '<p>hi</p>',
      );
    });
  });

  group('sanitizing', () {
    final attacks = <String, String>{
      'script': '<p>a<script>alert(1)</script>b</p>',
      'style': '<style>p{color:red}</style><p>ab</p>',
      'event handler': '<p onclick="alert(1)">ab</p>',
      'iframe': '<p>a<iframe src="https://evil"></iframe>b</p>',
      'svg': '<p>a<svg><script>alert(1)</script></svg>b</p>',
      'unclosed script': '<p>ab</p><script>alert(1)',
    };
    test('img keeps only src, alt, width and alignment (no onerror)', () {
      final out = roundTrip(
        '<p>a<img src=x onerror="alert(1)" onload="alert(2)">b</p>',
      );
      expect(out, isNot(contains('alert')));
      expect(out, contains('<img src="x" alt=""'));
      final dangerous = roundTrip('<img src="javascript:alert(1)">');
      expect(dangerous, '<p><br></p>');
    });
    for (final MapEntry(:key, :value) in attacks.entries) {
      test('drops $key', () {
        final out = roundTrip(value);
        expect(out, '<p>ab</p>');
      });
    }

    final badLinks = [
      'javascript:alert(1)',
      'JaVaScRiPt:alert(1)',
      '  javascript:alert(1)',
      'java\tscript:alert(1)',
      'java&#x09;script:alert(1)',
      '&#106;avascript:alert(1)',
      'data:text/html,<script>alert(1)</script>',
      'vbscript:msgbox(1)',
    ];
    for (final href in badLinks) {
      test('drops unsafe link "$href" but keeps its text', () {
        expect(roundTrip('<a href="$href">x</a>'), '<p>x</p>');
      });
    }

    test('keeps safe links', () {
      for (final href in [
        'https://a.com',
        'http://a.com',
        'mailto:me@a.com',
        'tel:+123',
        '/relative',
        '#anchor',
        '?q=a:b',
      ]) {
        expect(sanitizeHref(href), href, reason: href);
      }
    });
  });

  test('Editor API: parse → edit → serialize', () {
    final e = Editor(document: parseHtml('<p>Hello <b>world</b></p>'));
    e.setSelection(DocSelection.collapsed(e.document.end));
    e.insertText('!');
    expect(
      serializeHtml(e.document).trim(),
      '<p>Hello <strong>world!</strong></p>',
    );
  });
}
