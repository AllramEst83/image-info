import 'package:flutter/services.dart';

class SavedFile {
  SavedFile(this.uri, this.location);
  final String uri, location;
}

/// Saves files into the device's shared storage through MediaStore.
class FilesChannel {
  static const _channel = MethodChannel('imageinfo/files');

  /// Returns null if saving failed or is not supported.
  static Future<SavedFile?> saveImage(String path, String name, String mime) async {
    try {
      final m = await _channel.invokeMapMethod<String, String>('saveImage', {'path': path, 'name': name, 'mime': mime});
      if (m == null) return null;
      return SavedFile(m['uri'] ?? '', m['location'] ?? '');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
