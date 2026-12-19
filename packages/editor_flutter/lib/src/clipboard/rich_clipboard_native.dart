import 'dart:io';

import 'package:flutter/services.dart';

import 'rich_clipboard.dart';
import 'windows_clipboard.dart';

/// Answered by this package's native code (macOS, iOS, Android).
const _channel = MethodChannel('editor_flutter/clipboard');

Future<void> write(String text, String? html) async {
  // Windows: straight to its clipboard from Dart (dart:ffi).
  if (Platform.isWindows && await writeWindowsClipboard(text, html)) return;
  try {
    await _channel.invokeMethod<void>('write', {'text': text, 'html': html});
  } on MissingPluginException {
    // No native code for this platform (Windows, Linux, tests).
    await Clipboard.setData(ClipboardData(text: text));
  }
}

Future<RichClipboardData> read() async {
  if (Platform.isWindows) {
    final data = await readWindowsClipboard();
    if (data != null) return data;
  }
  try {
    final data = await _channel.invokeMapMethod<String, String?>('read');
    return RichClipboardData(text: data?['text'], html: data?['html']);
  } on MissingPluginException {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    return RichClipboardData(text: data?.text);
  }
}

VoidCallback listen(
  BrowserCopyHandler onCopy,
  BrowserCopyHandler onCut,
  BrowserPasteHandler onPaste,
) => () {};
