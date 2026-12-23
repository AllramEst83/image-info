import 'package:flutter/services.dart';

class SavedFile {
  SavedFile(this.uri, this.location);
  final String uri, location;
}

class SaveException implements Exception {
  SaveException(this.reason);
  final String reason; // 'failed' | 'unsupported'
}

/// Saves files into the device's shared storage through MediaStore.
class FilesChannel {
  static const _channel = MethodChannel('imageinfo/files');

  static Future<SavedFile> saveImage(String path, String name, String mime) async {
    try {
      final m = await _channel.invokeMapMethod<String, String>('saveImage', {'path': path, 'name': name, 'mime': mime});
      if (m == null) throw SaveException('failed');
      return SavedFile(m['uri'] ?? '', m['location'] ?? '');
    } on PlatformException catch (e) {
      throw SaveException(e.code == 'unsupported' ? 'unsupported' : 'failed');
    } on MissingPluginException {
      throw SaveException('unsupported');
    }
  }
}
