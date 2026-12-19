import 'dart:js_interop';
import 'dart:ui';

import 'file_drop.dart';

// The few browser APIs used here, declared directly (no package needed).

@JS('document')
external _EventTarget get _document;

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

extension type _DragEvent._(JSObject _) implements JSObject {
  external double get clientX;
  external double get clientY;
  external JSObject? get relatedTarget;
  external _DataTransfer? get dataTransfer;
  external void preventDefault();
}

extension type _DataTransfer._(JSObject _) implements JSObject {
  external JSArray<JSString> get types;
  external _FileList get files;
  external set dropEffect(String value);
}

extension type _FileList._(JSObject _) implements JSObject {
  external int get length;
  external _File? item(int index);
}

extension type _File._(JSObject _) implements JSObject {
  external String get name;
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

/// Whether the drag carries files (not text or a link being dragged).
bool _hasFiles(_DragEvent event) =>
    event.dataTransfer?.types.toDart.any((t) => t.toDart == 'Files') ?? false;

VoidCallback start(FileDropListener listener) {
  // Page coordinates are Flutter's logical pixels when the app fills the
  // page, as it does by default.
  Offset at(_DragEvent event) => Offset(event.clientX, event.clientY);

  final over = ((_DragEvent event) {
    if (!_hasFiles(event)) return;
    // Without this the browser opens the file instead of letting us drop.
    event.preventDefault();
    event.dataTransfer?.dropEffect = 'copy';
    listener.fileDragOver(at(event));
  }).toJS;
  final leave = ((_DragEvent event) {
    // Moving between the page's own elements fires this too; leaving the
    // page has nothing to move to.
    if (event.relatedTarget == null) listener.fileDragLeft();
  }).toJS;
  final drop = ((_DragEvent event) {
    if (!_hasFiles(event)) return;
    event.preventDefault();
    final position = at(event);
    final list = event.dataTransfer!.files;
    final files = [for (var i = 0; i < list.length; i++) ?list.item(i)];
    () async {
      final dropped = <DroppedFile>[];
      for (final file in files) {
        final buffer = await file.arrayBuffer().toDart;
        dropped.add(
          DroppedFile(name: file.name, bytes: buffer.toDart.asUint8List()),
        );
      }
      listener.filesDropped(position, dropped);
    }();
  }).toJS;

  _document.addEventListener('dragover', over, false);
  _document.addEventListener('dragleave', leave, false);
  _document.addEventListener('drop', drop, false);
  return () {
    _document.removeEventListener('dragover', over, false);
    _document.removeEventListener('dragleave', leave, false);
    _document.removeEventListener('drop', drop, false);
  };
}
