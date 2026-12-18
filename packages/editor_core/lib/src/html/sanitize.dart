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
