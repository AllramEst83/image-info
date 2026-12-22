import 'package:flutter/services.dart';

class IncomingFile {
  IncomingFile(this.path, this.name, this.size);
  final String path, name;
  final int size;
}

/// Receives files shared to / opened with the app from Android intents.
class IncomingFileChannel {
  IncomingFileChannel(this.onFile);
  final void Function(IncomingFile) onFile;
  static const _channel = MethodChannel('imageinfo/incoming');

  static IncomingFile? _parse(Object? m) {
    if (m is! Map) return null;
    final path = m['path'] as String?;
    if (path == null) return null;
    return IncomingFile(path, (m['name'] as String?) ?? 'image', (m['size'] as num?)?.toInt() ?? 0);
  }

  Future<void> start() async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'incoming') {
        final f = _parse(call.arguments);
        if (f != null) onFile(f);
      }
    });
    try {
      final f = _parse(await _channel.invokeMethod<Object?>('getInitial'));
      if (f != null) onFile(f);
    } on MissingPluginException {
      // Not running on Android (tests).
    }
  }
}
