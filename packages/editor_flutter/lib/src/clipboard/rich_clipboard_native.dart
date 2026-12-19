import 'package:flutter/services.dart';

import 'rich_clipboard.dart';

/// Answered by this package's native code (macOS, iOS, Android).
const _channel = MethodChannel('editor_flutter/clipboard');

Future<void> write(String text, String? html) async {
  try {
    await _channel.invokeMethod<void>('write', {'text': text, 'html': html});
  } on MissingPluginException {
    // No native code for this platform (Windows, Linux, tests).
    await Clipboard.setData(ClipboardData(text: text));
  }
}

Future<RichClipboardData> read() async {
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
