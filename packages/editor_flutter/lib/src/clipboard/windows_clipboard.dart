// The Windows clipboard with HTML, called straight from Dart through
// dart:ffi (part of the SDK): no plugin to compile, no package.
//
// Text goes as CF_UNICODETEXT (UTF-16, CRLF line ends), HTML as the
// registered "HTML Format" (see CfHtml).
import 'dart:ffi';
import 'dart:typed_data';

import 'cf_html.dart';
import 'rich_clipboard.dart';

typedef _Handle = Pointer<Void>;

final _user32 = DynamicLibrary.open('user32.dll');
final _kernel32 = DynamicLibrary.open('kernel32.dll');

final _openClipboard = _user32
    .lookupFunction<Int32 Function(_Handle), int Function(_Handle)>(
      'OpenClipboard',
    );
final _closeClipboard = _user32
    .lookupFunction<Int32 Function(), int Function()>('CloseClipboard');
final _emptyClipboard = _user32
    .lookupFunction<Int32 Function(), int Function()>('EmptyClipboard');
final _getClipboardData = _user32
    .lookupFunction<_Handle Function(Uint32), _Handle Function(int)>(
      'GetClipboardData',
    );
final _setClipboardData = _user32
    .lookupFunction<
      _Handle Function(Uint32, _Handle),
      _Handle Function(int, _Handle)
    >('SetClipboardData');
final _isFormatAvailable = _user32
    .lookupFunction<Int32 Function(Uint32), int Function(int)>(
      'IsClipboardFormatAvailable',
    );
final _registerFormat = _user32
    .lookupFunction<
      Uint32 Function(Pointer<Uint16>),
      int Function(Pointer<Uint16>)
    >('RegisterClipboardFormatW');
final _getForegroundWindow = _user32
    .lookupFunction<_Handle Function(), _Handle Function()>(
      'GetForegroundWindow',
    );
final _getWindowProcessId = _user32
    .lookupFunction<
      Uint32 Function(_Handle, Pointer<Uint32>),
      int Function(_Handle, Pointer<Uint32>)
    >('GetWindowThreadProcessId');
final _isWindowVisible = _user32
    .lookupFunction<Int32 Function(_Handle), int Function(_Handle)>(
      'IsWindowVisible',
    );
final _enumWindows = _user32
    .lookupFunction<
      Int32 Function(
        Pointer<NativeFunction<Int32 Function(_Handle, IntPtr)>>,
        IntPtr,
      ),
      int Function(
        Pointer<NativeFunction<Int32 Function(_Handle, IntPtr)>>,
        int,
      )
    >('EnumWindows');

final _getCurrentProcessId = _kernel32
    .lookupFunction<Uint32 Function(), int Function()>('GetCurrentProcessId');
final _globalAlloc = _kernel32
    .lookupFunction<_Handle Function(Uint32, Size), _Handle Function(int, int)>(
      'GlobalAlloc',
    );
final _globalFree = _kernel32
    .lookupFunction<_Handle Function(_Handle), _Handle Function(_Handle)>(
      'GlobalFree',
    );
final _globalLock = _kernel32
    .lookupFunction<_Handle Function(_Handle), _Handle Function(_Handle)>(
      'GlobalLock',
    );
final _globalUnlock = _kernel32
    .lookupFunction<Int32 Function(_Handle), int Function(_Handle)>(
      'GlobalUnlock',
    );
final _globalSize = _kernel32
    .lookupFunction<Size Function(_Handle), int Function(_Handle)>(
      'GlobalSize',
    );

const _cfUnicodeText = 13;
const _gmemMoveable = 0x0002;
const _gmemFixed = 0x0000;

/// The registered id of "HTML Format" (the same in every app).
final int _htmlFormat = _withWideString('HTML Format', _registerFormat);

T _withWideString<T>(String text, T Function(Pointer<Uint16>) use) {
  final units = [...text.codeUnits, 0];
  // GMEM_FIXED memory is its own pointer.
  final memory = _globalAlloc(_gmemFixed, units.length * 2);
  if (memory == nullptr) throw StateError('Out of memory.');
  try {
    final pointer = memory.cast<Uint16>();
    pointer.asTypedList(units.length).setAll(0, units);
    return use(pointer);
  } finally {
    _globalFree(memory);
  }
}

/// Puts [text] and [html] on the clipboard; false if it couldn't (the
/// caller then falls back to plain text).
Future<bool> writeWindowsClipboard(String text, String? html) async {
  // The clipboard needs an owner window of ours: with none, Windows
  // refuses the data.
  final owner = _ownWindow();
  if (owner == null || !await _open(owner)) return false;
  try {
    if (_emptyClipboard() == 0) return false;
    final crlf = text.replaceAll('\r\n', '\n').replaceAll('\n', '\r\n');
    final units = Uint16List.fromList([...crlf.codeUnits, 0]);
    if (!_put(_cfUnicodeText, units.buffer.asUint8List())) return false;
    if (html != null && html.isNotEmpty) {
      _put(_htmlFormat, Uint8List.fromList([...CfHtml.encode(html), 0]));
    }
    return true;
  } finally {
    _closeClipboard();
  }
}

/// What the clipboard holds, or null if it couldn't be opened.
Future<RichClipboardData?> readWindowsClipboard() async {
  if (!await _open(nullptr)) return null;
  try {
    String? html;
    final htmlBytes = _get(_htmlFormat);
    if (htmlBytes != null) html = CfHtml.decode(htmlBytes);
    String? text;
    final textBytes = _get(_cfUnicodeText);
    if (textBytes != null) {
      final units = textBytes.buffer.asUint16List(
        textBytes.offsetInBytes,
        textBytes.lengthInBytes ~/ 2,
      );
      final zero = units.indexOf(0);
      text = String.fromCharCodes(
        zero < 0 ? units : units.sublist(0, zero),
      ).replaceAll('\r\n', '\n');
    }
    return RichClipboardData(text: text, html: html);
  } finally {
    _closeClipboard();
  }
}

/// Opens the clipboard, trying again for a moment while another app has
/// it open.
Future<bool> _open(_Handle owner) async {
  for (var attempt = 0; attempt < 10; attempt++) {
    if (_openClipboard(owner) != 0) return true;
    await Future<void>.delayed(const Duration(milliseconds: 15));
  }
  return false;
}

/// Copies [bytes] into memory the clipboard takes over.
bool _put(int format, Uint8List bytes) {
  final memory = _globalAlloc(_gmemMoveable, bytes.length);
  if (memory == nullptr) return false;
  final pointer = _globalLock(memory);
  if (pointer == nullptr) {
    _globalFree(memory);
    return false;
  }
  pointer.cast<Uint8>().asTypedList(bytes.length).setAll(0, bytes);
  _globalUnlock(memory);
  if (_setClipboardData(format, memory) == nullptr) {
    _globalFree(memory);
    return false;
  }
  return true; // The clipboard owns it now.
}

/// A copy of the clipboard's data in [format], or null.
Uint8List? _get(int format) {
  if (_isFormatAvailable(format) == 0) return null;
  final memory = _getClipboardData(format);
  if (memory == nullptr) return null;
  final pointer = _globalLock(memory);
  if (pointer == nullptr) return null;
  try {
    final size = _globalSize(memory);
    return Uint8List.fromList(pointer.cast<Uint8>().asTypedList(size));
  } finally {
    _globalUnlock(memory);
  }
}

/// A visible top-level window of this app: the one in front if it is
/// ours (it usually is while someone copies), else the first found.
_Handle? _ownWindow() {
  final me = _getCurrentProcessId();
  bool ours(_Handle window) {
    // GMEM_FIXED memory for the process id it writes.
    final out = _globalAlloc(_gmemFixed, 4);
    if (out == nullptr) return false;
    try {
      _getWindowProcessId(window, out.cast<Uint32>());
      return out.cast<Uint32>().value == me;
    } finally {
      _globalFree(out);
    }
  }

  final front = _getForegroundWindow();
  if (front != nullptr && ours(front)) return front;

  _Handle? found;
  int visit(_Handle window, int _) {
    if (_isWindowVisible(window) != 0 && ours(window)) {
      found = window;
      return 0; // Stop.
    }
    return 1;
  }

  // EnumWindows calls back on this thread, before it returns.
  final callback = NativeCallable<Int32 Function(_Handle, IntPtr)>.isolateLocal(
    visit,
    exceptionalReturn: 0,
  );
  try {
    _enumWindows(callback.nativeFunction, 0);
  } finally {
    callback.close();
  }
  return found;
}
