import 'package:flutter/services.dart';

import 'file_drop.dart';

/// Answered by this package's native code (macOS, Windows).
const _channel = MethodChannel('editor_flutter/drop');

VoidCallback start(FileDropListener listener) {
  _channel.setMethodCallHandler((call) async {
    final args = call.arguments as Map<Object?, Object?>?;
    final position = Offset(
      (args?['x'] as num?)?.toDouble() ?? 0,
      (args?['y'] as num?)?.toDouble() ?? 0,
    );
    switch (call.method) {
      case 'over':
        listener.fileDragOver(position);
      case 'left':
        listener.fileDragLeft();
      case 'drop':
        listener.filesDropped(position, [
          for (final file in args?['files'] as List<Object?>? ?? const [])
            if (file case {
              'name': final String name,
              'bytes': final Uint8List bytes,
            })
              DroppedFile(name: name, bytes: bytes),
        ]);
    }
  });
  _invoke('start');
  return () {
    _invoke('stop');
    _channel.setMethodCallHandler(null);
  };
}

Future<void> _invoke(String method) async {
  try {
    await _channel.invokeMethod<void>(method);
  } on MissingPluginException {
    // No native code for this platform (Linux, phones, tests).
  }
}
