/// HTML character reference decoding: numeric (`&#233;`, `&#xE9;`) and the
/// named entities that commonly appear in pasted or exported HTML.
library;

final _entity = RegExp(
  r'&(#[0-9]{1,7}|#[xX][0-9a-fA-F]{1,6}|[a-zA-Z][a-zA-Z0-9]{1,31});?',
);

String decodeEntities(String text) {
  if (!text.contains('&')) return text;
  return text.replaceAllMapped(_entity, (m) {
    final body = m[1]!;
    if (body.startsWith('#')) {
      final hex = body.length > 1 && (body[1] == 'x' || body[1] == 'X');
      final code = int.tryParse(
        hex ? body.substring(2) : body.substring(1),
        radix: hex ? 16 : 10,
      );
      return String.fromCharCode(_validCodePoint(code));
    }
    final named = _named[body];
    return named ?? m[0]!;
  });
}

int _validCodePoint(int? code) {
  if (code == null ||
      code == 0 ||
      code > 0x10FFFF ||
      (code >= 0xD800 && code <= 0xDFFF)) {
    return 0xFFFD;
  }
  return code;
}

const _named = {
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'apos': "'",
  'nbsp': '\u00A0',
  'copy': '©',
  'reg': '®',
  'trade': '™',
  'hellip': '…',
  'mdash': '—',
  'ndash': '–',
  'lsquo': '‘',
  'rsquo': '’',
  'sbquo': '‚',
  'ldquo': '“',
  'rdquo': '”',
  'bdquo': '„',
  'laquo': '«',
  'raquo': '»',
  'bull': '•',
  'middot': '·',
  'deg': '°',
  'plusmn': '±',
  'times': '×',
  'divide': '÷',
  'euro': '€',
  'pound': '£',
  'yen': '¥',
  'cent': '¢',
  'sect': '§',
  'para': '¶',
  'shy': '\u00AD',
  'ensp': '\u2002',
  'emsp': '\u2003',
  'thinsp': '\u2009',
  'zwj': '\u200D',
  'zwnj': '\u200C',
  'larr': '←',
  'rarr': '→',
  'uarr': '↑',
  'darr': '↓',
  'auml': 'ä',
  'ouml': 'ö',
  'uuml': 'ü',
  'Auml': 'Ä',
  'Ouml': 'Ö',
  'Uuml': 'Ü',
  'szlig': 'ß',
  'eacute': 'é',
  'egrave': 'è',
  'ecirc': 'ê',
  'aacute': 'á',
  'agrave': 'à',
  'acirc': 'â',
  'ccedil': 'ç',
  'ntilde': 'ñ',
  'oacute': 'ó',
  'iacute': 'í',
  'uacute': 'ú',
  'Eacute': 'É',
};
