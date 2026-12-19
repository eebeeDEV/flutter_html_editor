import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'file_drop_native.dart'
    if (dart.library.js_interop) 'file_drop_web.dart'
    as platform;

/// A file dragged onto the app from outside it (Finder, Explorer, the
/// desktop, another browser tab) and dropped.
@immutable
class DroppedFile {
  const DroppedFile({required this.name, required this.bytes});

  /// Its file name, without the folder.
  final String name;
  final Uint8List bytes;

  /// `image/png`, `image/jpeg`, `image/gif` or `image/webp` when the
  /// bytes are such a picture (whatever the name says), else null.
  String? get imageType => imageTypeOf(bytes);

  @override
  String toString() => 'DroppedFile($name, ${bytes.length} bytes)';
}

/// The type of the picture in [bytes], from their first bytes: PNG, JPEG,
/// GIF or WebP; null for anything else.
String? imageTypeOf(Uint8List bytes) {
  bool startsWith(List<int> prefix, [int at = 0]) {
    if (bytes.length < at + prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[at + i] != prefix[i]) return false;
    }
    return true;
  }

  if (startsWith(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
    return 'image/png';
  }
  if (startsWith(const [0xFF, 0xD8, 0xFF])) return 'image/jpeg';
  if (startsWith('GIF87a'.codeUnits) || startsWith('GIF89a'.codeUnits)) {
    return 'image/gif';
  }
  if (startsWith('RIFF'.codeUnits) && startsWith('WEBP'.codeUnits, 8)) {
    return 'image/webp';
  }
  return null;
}

/// What a file drag over the app tells a listener: where it is (in
/// global logical coordinates, like pointer events), that it left, or the
/// files dropped and where.
abstract interface class FileDropListener {
  void fileDragOver(Offset position);
  void fileDragLeft();
  void filesDropped(Offset position, List<DroppedFile> files);
}

/// Reports files dragged onto the app from outside it to [listener], until
/// the returned function is called. In a browser from the page's drag
/// events; on macOS from this package's native code; on Windows from the
/// window's dropped-files message (no drag-over updates there). Elsewhere
/// nothing is reported.
VoidCallback listenToFileDrops(FileDropListener listener) {
  _listeners.add(listener);
  if (_listeners.length == 1) _stopPlatform = platform.start(_dispatch);
  return () {
    _listeners.remove(listener);
    if (_listeners.isEmpty) {
      _stopPlatform?.call();
      _stopPlatform = null;
    }
  };
}

final _listeners = <FileDropListener>[];
VoidCallback? _stopPlatform;

/// Hands what the platform reports to every listener.
final FileDropListener _dispatch = _Dispatch();

class _Dispatch implements FileDropListener {
  @override
  void fileDragOver(Offset position) {
    for (final l in [..._listeners]) {
      l.fileDragOver(position);
    }
  }

  @override
  void fileDragLeft() {
    for (final l in [..._listeners]) {
      l.fileDragLeft();
    }
  }

  @override
  void filesDropped(Offset position, List<DroppedFile> files) {
    for (final l in [..._listeners]) {
      l.filesDropped(position, files);
    }
  }
}

/// For tests: reports a drag over [position] (or, with [files], a drop
/// there) as if it came from the platform. With neither, the drag leaves.
@visibleForTesting
void debugSimulateFileDrop({Offset? position, List<DroppedFile>? files}) {
  if (position == null) return _dispatch.fileDragLeft();
  if (files == null) return _dispatch.fileDragOver(position);
  _dispatch.filesDropped(position, files);
}
