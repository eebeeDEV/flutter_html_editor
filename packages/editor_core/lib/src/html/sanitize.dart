/// Link sanitizing. A link target is only kept if it cannot run code.
library;

const _allowedSchemes = {'http', 'https', 'mailto', 'tel'};

/// Returns [href] if it is safe to use as a link target, else null.
///
/// Allowed: `http:`, `https:`, `mailto:`, `tel:`, and scheme-less URLs
/// (relative paths, `#anchors`, `//host/...`). Rejected: everything else,
/// including `javascript:`, `data:` and `vbscript:`, also when disguised
/// with mixed case, leading spaces, or control characters/whitespace inside
/// the scheme (browsers ignore those, e.g. `java\tscript:`).
///
/// [href] must already have HTML entities decoded.
String? sanitizeHref(String href) {
  final trimmed = href.trim();
  if (trimmed.isEmpty) return null;
  // What a browser would see as the scheme: drop ASCII control chars and
  // whitespace before checking.
  final compact = trimmed.replaceAll(RegExp(r'[\x00-\x20\x7F]'), '');
  final colon = compact.indexOf(':');
  final firstDelimiter = compact.indexOf(RegExp(r'[/?#]'));
  final hasScheme =
      colon > 0 && (firstDelimiter == -1 || colon < firstDelimiter);
  if (!hasScheme) return trimmed;
  final scheme = compact.substring(0, colon).toLowerCase();
  return _allowedSchemes.contains(scheme) ? trimmed : null;
}

/// Returns [src] if it is safe to use as an image source, else null.
///
/// Allowed: `http:`, `https:` and scheme-less (relative) URLs, and pictures
/// embedded as `data:image/png|jpeg|gif|webp|bmp|avif;base64,...`
/// (whitespace inside the data is removed). Rejected: everything else,
/// including `javascript:`, other `data:` types and SVG data, which can
/// carry scripts when opened on its own.
///
/// [src] must already have HTML entities decoded.
String? sanitizeImageSrc(String src) {
  final trimmed = src.trim();
  final compact = trimmed.replaceAll(RegExp(r'[\x00-\x20\x7F]'), '');
  if (compact.toLowerCase().startsWith('data:')) {
    final match = RegExp(
      r'^data:image/(png|jpeg|jpg|gif|webp|bmp|avif);base64,([A-Za-z0-9+/]+=*)$',
      caseSensitive: false,
    ).firstMatch(compact);
    return match == null ? null : compact;
  }
  final safe = sanitizeHref(trimmed);
  if (safe == null) return null;
  final colon = compact.indexOf(':');
  final firstDelimiter = compact.indexOf(RegExp(r'[/?#]'));
  final hasScheme =
      colon > 0 && (firstDelimiter == -1 || colon < firstDelimiter);
  if (!hasScheme) return safe.startsWith('#') ? null : safe;
  final scheme = compact.substring(0, colon).toLowerCase();
  return scheme == 'http' || scheme == 'https' ? safe : null;
}

/// Returns [family] if it is a plausible font family name, else null.
///
/// Font names end up inside a `style` attribute, so only letters, digits,
/// spaces, hyphens, underscores and dots are allowed: no quotes, semicolons,
/// parentheses or `<`, which could break out of the CSS or HTML. Surrounding
/// quotes (as in `"Times New Roman"`) are removed first.
String? sanitizeFontFamily(String family) {
  var name = family.trim();
  if (name.length >= 2 &&
      (name.startsWith('"') && name.endsWith('"') ||
          name.startsWith("'") && name.endsWith("'"))) {
    name = name.substring(1, name.length - 1).trim();
  }
  if (name.isEmpty || name.length > 64) return null;
  if (!RegExp(r'^[A-Za-z0-9 ._-]+$').hasMatch(name)) return null;
  const keywords = {'inherit', 'initial', 'unset', 'revert', 'default'};
  if (keywords.contains(name.toLowerCase())) return null;
  return name;
}

/// The family as CSS: quoted when it contains spaces.
String cssFontFamily(String family) =>
    family.contains(' ') ? "'$family'" : family;

/// Smallest and largest font size accepted from HTML or the API, in px.
const minFontSize = 4.0;
const maxFontSize = 400.0;

/// Parses a CSS font size into px: `18px`, `12pt` (= 16px), `1.5em`/`rem`
/// (relative to 16px) and the keywords `small`…`xx-large`. Null if not
/// understood or out of range.
double? parseCssFontSize(String value) {
  final v = value.trim().toLowerCase();
  const keywords = {
    'xx-small': 9.0,
    'x-small': 10.0,
    'small': 13.0,
    'medium': 16.0,
    'large': 18.0,
    'x-large': 24.0,
    'xx-large': 32.0,
  };
  final keyword = keywords[v];
  if (keyword != null) return keyword;
  final match = RegExp(r'^(\d+(?:\.\d+)?)\s*(px|pt|em|rem)$').firstMatch(v);
  if (match == null) return null;
  final number = double.parse(match[1]!);
  final px = switch (match[2]) {
    'pt' => number * 4 / 3,
    'em' || 'rem' => number * 16,
    _ => number,
  };
  if (px < minFontSize || px > maxFontSize) return null;
  return (px * 100).roundToDouble() / 100;
}

/// `18.0` → `18px`, `14.67` → `14.67px`.
String formatCssPx(double px) {
  final rounded = (px * 100).roundToDouble() / 100;
  return rounded == rounded.roundToDouble()
      ? '${rounded.toInt()}px'
      : '${rounded}px';
}

/// Parses a CSS colour into 0xRRGGBB: `#rgb`, `#rrggbb`, `#rrggbbaa`,
/// `rgb()`/`rgba()` (numbers or percentages, comma or space separated) and
/// the common named colours. Null if not understood, or if it is (nearly)
/// transparent, which shows no colour at all.
int? parseCssColor(String value) {
  final v = value.trim().toLowerCase();
  if (v.startsWith('#')) {
    final hex = v.substring(1);
    if (!RegExp(r'^[0-9a-f]+$').hasMatch(hex)) return null;
    switch (hex.length) {
      case 3 || 4:
        if (hex.length == 4 && int.parse(hex[3], radix: 16) < 2) return null;
        return int.parse(
          hex.substring(0, 3).split('').map((c) => '$c$c').join(),
          radix: 16,
        );
      case 6:
        return int.parse(hex, radix: 16);
      case 8:
        if (int.parse(hex.substring(6), radix: 16) < 26) return null;
        return int.parse(hex.substring(0, 6), radix: 16);
    }
    return null;
  }
  final function = RegExp(r'^rgba?\((.*)\)$').firstMatch(v);
  if (function != null) {
    final parts = function[1]!
        .split(RegExp(r'[\s,/]+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.length < 3 || parts.length > 4) return null;
    int? channel(String p) {
      final percent = p.endsWith('%');
      final n = double.tryParse(percent ? p.substring(0, p.length - 1) : p);
      if (n == null) return null;
      return (percent ? n * 2.55 : n).round().clamp(0, 255);
    }

    if (parts.length == 4) {
      final a = parts[3];
      final percent = a.endsWith('%');
      final n = double.tryParse(percent ? a.substring(0, a.length - 1) : a);
      if (n == null || (percent ? n / 100 : n) < 0.1) return null;
    }
    final rgb = parts.take(3).map(channel).toList();
    if (rgb.contains(null)) return null;
    return rgb[0]! << 16 | rgb[1]! << 8 | rgb[2]!;
  }
  return _namedColors[v];
}

/// 0xRRGGBB → `#rrggbb`.
String formatCssColor(int rgb) =>
    '#${(rgb & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

const _namedColors = {
  'black': 0x000000,
  'white': 0xFFFFFF,
  'gray': 0x808080,
  'grey': 0x808080,
  'silver': 0xC0C0C0,
  'darkgray': 0xA9A9A9,
  'darkgrey': 0xA9A9A9,
  'lightgray': 0xD3D3D3,
  'lightgrey': 0xD3D3D3,
  'red': 0xFF0000,
  'darkred': 0x8B0000,
  'maroon': 0x800000,
  'orange': 0xFFA500,
  'darkorange': 0xFF8C00,
  'yellow': 0xFFFF00,
  'gold': 0xFFD700,
  'lime': 0x00FF00,
  'green': 0x008000,
  'darkgreen': 0x006400,
  'olive': 0x808000,
  'teal': 0x008080,
  'cyan': 0x00FFFF,
  'aqua': 0x00FFFF,
  'blue': 0x0000FF,
  'navy': 0x000080,
  'darkblue': 0x00008B,
  'purple': 0x800080,
  'magenta': 0xFF00FF,
  'fuchsia': 0xFF00FF,
  'pink': 0xFFC0CB,
  'brown': 0xA52A2A,
  // Light colours, common as table cell and page backgrounds.
  'lightblue': 0xADD8E6,
  'lightskyblue': 0x87CEFA,
  'skyblue': 0x87CEEB,
  'powderblue': 0xB0E0E6,
  'lightsteelblue': 0xB0C4DE,
  'aliceblue': 0xF0F8FF,
  'lightcyan': 0xE0FFFF,
  'paleturquoise': 0xAFEEEE,
  'azure': 0xF0FFFF,
  'lightgreen': 0x90EE90,
  'palegreen': 0x98FB98,
  'honeydew': 0xF0FFF0,
  'mintcream': 0xF5FFFA,
  'lightyellow': 0xFFFFE0,
  'lemonchiffon': 0xFFFACD,
  'cornsilk': 0xFFF8DC,
  'ivory': 0xFFFFF0,
  'beige': 0xF5F5DC,
  'khaki': 0xF0E68C,
  'palegoldenrod': 0xEEE8AA,
  'wheat': 0xF5DEB3,
  'papayawhip': 0xFFEFD5,
  'peachpuff': 0xFFDAB9,
  'bisque': 0xFFE4C4,
  'moccasin': 0xFFE4B5,
  'linen': 0xFAF0E6,
  'oldlace': 0xFDF5E6,
  'seashell': 0xFFF5EE,
  'lightsalmon': 0xFFA07A,
  'lightcoral': 0xF08080,
  'mistyrose': 0xFFE4E1,
  'lightpink': 0xFFB6C1,
  'lavenderblush': 0xFFF0F5,
  'lavender': 0xE6E6FA,
  'thistle': 0xD8BFD8,
  'plum': 0xDDA0DD,
  'whitesmoke': 0xF5F5F5,
  'gainsboro': 0xDCDCDC,
  'snow': 0xFFFAFA,
  'ghostwhite': 0xF8F8FF,
  'floralwhite': 0xFFFAF0,
};
