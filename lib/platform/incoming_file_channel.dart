import 'package:flutter/services.dart';

class IncomingFile {
  IncomingFile(this.path, this.name, this.size);
  final String path, name;
  final int size;
}

/// Receives files shared to / opened with the app from Android intents.
class IncomingFileChannel {
  IncomingFileChannel(this.onFile, {required this.onLoading, required this.onError});
  final void Function(IncomingFile) onFile;

  /// A file is being copied, which can take a while for cloud files.
  final void Function() onLoading;
  final void Function() onError;
  static const _channel = MethodChannel('imageinfo/incoming');

  static IncomingFile? _parse(Object? m) {
    if (m is! Map) return null;
    final path = m['path'] as String?;
    if (path == null) return null;
    return IncomingFile(path, (m['name'] as String?) ?? 'image', (m['size'] as num?)?.toInt() ?? 0);
  }

  void _handle(Object? m) {
    if (m is! Map) return;
    if (m['state'] == 'loading') return onLoading();
    if (m['state'] == 'error') return onError();
    final f = _parse(m);
    if (f != null) onFile(f);
  }

  Future<void> start() async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'incoming') _handle(call.arguments);
    });
    try {
      _handle(await _channel.invokeMethod<Object?>('getInitial'));
    } on MissingPluginException {
      // Not running on Android (tests).
    }
  }
}
