import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/services.dart';

import 'rich_clipboard.dart';

// The few browser APIs used here, declared directly (no package needed).

@JS('navigator.clipboard')
external _Clipboard? get _clipboard;

@JS('document')
external _EventTarget get _document;

extension type _Clipboard._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> write(JSArray<_ClipboardItem> items);
  external JSPromise<JSArray<_ClipboardItem>> read();
}

@JS('ClipboardItem')
extension type _ClipboardItem._(JSObject _) implements JSObject {
  external factory _ClipboardItem(JSObject items);
  external JSArray<JSString> get types;
  external JSPromise<_Blob> getType(String type);
}

@JS('Blob')
extension type _Blob._(JSObject _) implements JSObject {
  external factory _Blob(JSArray<JSAny> parts, JSObject options);
  external JSPromise<JSString> text();
}

extension type _EventTarget._(JSObject _) implements JSObject {
  external void addEventListener(
    String type,
    JSFunction listener,
    bool useCapture,
  );
  external void removeEventListener(
    String type,
    JSFunction listener,
    bool useCapture,
  );
}

extension type _ClipboardEvent._(JSObject _) implements JSObject {
  external _DataTransfer? get clipboardData;
  external void preventDefault();
}

extension type _DataTransfer._(JSObject _) implements JSObject {
  external String getData(String format);
  external void setData(String format, String data);
}

_Blob _blob(String text, String type) =>
    _Blob([text.toJS].toJS, JSObject()..['type'] = type.toJS);

Future<void> write(String text, String? html) async {
  final clipboard = _clipboard;
  if (clipboard != null && html != null && html.isNotEmpty) {
    try {
      final items = JSObject()
        ..['text/plain'] = _blob(text, 'text/plain')
        ..['text/html'] = _blob(html, 'text/html');
      await clipboard.write([_ClipboardItem(items)].toJS).toDart;
      return;
    } catch (_) {
      // Refused (no permission, or no ClipboardItem): plain text below.
    }
  }
  await Clipboard.setData(ClipboardData(text: text));
}

Future<RichClipboardData> read() async {
  final clipboard = _clipboard;
  if (clipboard != null) {
    try {
      final items = (await clipboard.read().toDart).toDart;
      String? text;
      String? html;
      for (final item in items) {
        final types = item.types.toDart.map((t) => t.toDart).toSet();
        if (html == null && types.contains('text/html')) {
          html = (await (await item.getType('text/html').toDart).text().toDart)
              .toDart;
        }
        if (text == null && types.contains('text/plain')) {
          text = (await (await item.getType('text/plain').toDart).text().toDart)
              .toDart;
        }
      }
      return RichClipboardData(text: text, html: html);
    } catch (_) {
      // Refused (the user said no, or the browser can't): plain text below.
    }
  }
  try {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    return RichClipboardData(text: data?.text);
  } catch (_) {
    return const RichClipboardData();
  }
}

VoidCallback listen(
  BrowserCopyHandler onCopy,
  BrowserCopyHandler onCut,
  BrowserPasteHandler onPaste,
) {
  JSFunction copyListener(BrowserCopyHandler handler) => ((JSObject event) {
    final data = handler();
    final transfer = (event as _ClipboardEvent).clipboardData;
    if (data == null || transfer == null) return;
    transfer
      ..setData('text/plain', data.text)
      ..setData('text/html', data.html);
    event.preventDefault();
  }).toJS;

  final copy = copyListener(onCopy);
  final cut = copyListener(onCut);
  final paste = ((JSObject event) {
    final transfer = (event as _ClipboardEvent).clipboardData;
    if (transfer == null) return;
    final data = RichClipboardData(
      text: transfer.getData('text/plain'),
      html: transfer.getData('text/html'),
    );
    if (onPaste(data)) event.preventDefault();
  }).toJS;

  // Capture: before the browser's hidden text input sees them.
  _document
    ..addEventListener('copy', copy, true)
    ..addEventListener('cut', cut, true)
    ..addEventListener('paste', paste, true);
  return () {
    _document
      ..removeEventListener('copy', copy, true)
      ..removeEventListener('cut', cut, true)
      ..removeEventListener('paste', paste, true);
  };
}
