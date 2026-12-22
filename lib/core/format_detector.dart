import 'dart:typed_data';

enum ImageFormat { png, jpeg, gif, bmp, webp, tiff, psd, heic, unknown }

extension ImageFormatInfo on ImageFormat {
  String get label => switch (this) {
        ImageFormat.png => 'PNG',
        ImageFormat.jpeg => 'JPEG',
        ImageFormat.gif => 'GIF',
        ImageFormat.bmp => 'BMP',
        ImageFormat.webp => 'WebP',
        ImageFormat.tiff => 'TIFF',
        ImageFormat.psd => 'PSD',
        ImageFormat.heic => 'HEIC/HEIF',
        ImageFormat.unknown => 'Unknown',
      };

  String get mime => switch (this) {
        ImageFormat.png => 'image/png',
        ImageFormat.jpeg => 'image/jpeg',
        ImageFormat.gif => 'image/gif',
        ImageFormat.bmp => 'image/bmp',
        ImageFormat.webp => 'image/webp',
        ImageFormat.tiff => 'image/tiff',
        ImageFormat.psd => 'image/vnd.adobe.photoshop',
        ImageFormat.heic => 'image/heic',
        ImageFormat.unknown => 'application/octet-stream',
      };

  /// True when Flutter's own codec can show the file directly.
  bool get flutterDecodable => switch (this) {
        ImageFormat.png ||
        ImageFormat.jpeg ||
        ImageFormat.gif ||
        ImageFormat.bmp ||
        ImageFormat.webp ||
        ImageFormat.heic =>
          true,
        _ => false,
      };
}

/// Detects the format from magic bytes, never from the file extension.
ImageFormat detectFormat(Uint8List b) {
  bool starts(List<int> sig, [int at = 0]) {
    if (b.length < at + sig.length) return false;
    for (var i = 0; i < sig.length; i++) {
      if (b[at + i] != sig[i]) return false;
    }
    return true;
  }

  if (starts([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) return ImageFormat.png;
  if (starts([0xFF, 0xD8, 0xFF])) return ImageFormat.jpeg;
  if (starts('GIF8'.codeUnits)) return ImageFormat.gif;
  if (starts('8BPS'.codeUnits)) return ImageFormat.psd;
  if (starts('BM'.codeUnits)) return ImageFormat.bmp;
  if (starts('RIFF'.codeUnits) && starts('WEBP'.codeUnits, 8)) return ImageFormat.webp;
  if (starts([0x49, 0x49, 0x2A, 0x00]) || starts([0x4D, 0x4D, 0x00, 0x2A])) {
    return ImageFormat.tiff;
  }
  if (starts('ftyp'.codeUnits, 4) && b.length >= 12) {
    final brand = String.fromCharCodes(b, 8, 12);
    const heic = {'heic', 'heix', 'hevc', 'hevx', 'mif1', 'msf1', 'heim', 'heis', 'avif'};
    if (heic.contains(brand)) return ImageFormat.heic;
  }
  return ImageFormat.unknown;
}
