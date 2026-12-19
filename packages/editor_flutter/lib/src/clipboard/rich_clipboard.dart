import 'package:flutter/foundation.dart';

import 'rich_clipboard_native.dart'
    if (dart.library.js_interop) 'rich_clipboard_web.dart'
    as platform;

/// What the system clipboard holds: plain text, and HTML when the app that
/// copied it offered some (browsers, office suites, this editor).
@immutable
class RichClipboardData {
  const RichClipboardData({this.text, this.html});

  final String? text;
  final String? html;

  bool get isEmpty =>
      (text == null || text!.isEmpty) && (html == null || html!.isEmpty);
}

/// The system clipboard with HTML as well as plain text: Flutter's own
/// [Clipboard] only carries plain text.
///
/// Native code in this package handles macOS, iOS and Android, and Dart
/// calls Windows' clipboard directly (dart:ffi); browsers use their
/// clipboard API (reading may ask the user for permission). Linux falls
/// back to plain text.
abstract final class RichClipboard {
  /// Puts [text], and [html] if given, on the clipboard, replacing what was
  /// there.
  static Future<void> write({required String text, String? html}) =>
      platform.write(text, html);

  /// What the clipboard holds now.
  static Future<RichClipboardData> read() => platform.read();
}

/// What a copy or cut puts on the clipboard; null lets the browser do its
/// default (nothing to copy, or the editor doesn't have focus).
typedef BrowserCopyHandler = ({String text, String html})? Function();

/// Handles a paste; false lets the browser do its default.
typedef BrowserPasteHandler = bool Function(RichClipboardData data);

/// In a browser, calls the handlers on the page's copy, cut and paste
/// events (from keyboard shortcuts and the browser's menus), which carry
/// HTML and need no permission. Does nothing elsewhere. Returns a function
/// that stops listening.
VoidCallback listenToBrowserClipboard({
  required BrowserCopyHandler onCopy,
  required BrowserCopyHandler onCut,
  required BrowserPasteHandler onPaste,
}) => platform.listen(onCopy, onCut, onPaste);
