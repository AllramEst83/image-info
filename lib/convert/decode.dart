import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../core/format_detector.dart';
import 'psd_reader.dart';
import 'raster.dart';
import 'tiff_reader.dart';
import 'writers.dart' show ConvertException;

/// Decodes a file (any format except HEIC, which needs the platform codec) at full size.
/// Incomplete files are refused, because the missing part would silently become black.
Raster decodeRaster(Uint8List bytes, ImageFormat format, {double? dpiX, double? dpiY}) {
  Raster r;
  switch (format) {
    case ImageFormat.psd:
      try {
        r = decodePsdComposite(bytes);
      } on PsdReadException catch (e) {
        throw ConvertException(switch (e.reason) {
          'truncated' => 'damaged',
          'no_composite' => 'no_composite',
          _ => 'unsupported',
        });
      }
    case ImageFormat.tiff:
      try {
        r = decodeTiff(bytes);
      } on TiffReadException catch (e) {
        throw ConvertException(e.reason == 'truncated' ? 'damaged' : 'unsupported');
      }
      r.icc ??= readTiffIcc(bytes);
    case ImageFormat.heic:
    case ImageFormat.unknown:
      throw ConvertException('failed');
    default:
      if (!isComplete(bytes, format)) throw ConvertException('damaged');
      img.Image? image;
      try {
        image = switch (format) {
          ImageFormat.png => img.decodePng(bytes),
          ImageFormat.jpeg => img.decodeJpg(bytes),
          ImageFormat.gif => img.decodeGif(bytes),
          ImageFormat.bmp => img.decodeBmp(bytes),
          ImageFormat.webp => img.decodeWebP(bytes),
          _ => null,
        };
      } catch (_) {
        throw ConvertException('damaged');
      }
      if (image == null) throw ConvertException('failed');
      r = Raster.fromImage(image);
      if (format == ImageFormat.bmp && !bmpHasAlpha(bytes)) r = r.withoutAlpha();
      if (format == ImageFormat.gif) r = _onCanvas(bytes, r);
      // Gray JPEGs are decoded as RGB; a gray profile only fits real gray pixels.
      if (r.iccSpace == 'GRAY') r = r.toGrayIfPossible();
  }
  r.dpiX ??= dpiX;
  r.dpiY ??= dpiY;
  return r;
}

/// Whether a BMP really stores transparency. Without an alpha mask the fourth byte is unused.
bool bmpHasAlpha(Uint8List b) {
  if (b.length < 70) return false;
  final d = ByteData.sublistView(b);
  return d.getUint16(28, Endian.little) == 32 &&
      d.getUint32(14, Endian.little) >= 56 &&
      d.getUint32(66, Endian.little) != 0;
}

/// Checks that the file's own structure says it is all there.
bool isComplete(Uint8List b, ImageFormat f) {
  try {
    final d = ByteData.sublistView(b);
    switch (f) {
      case ImageFormat.png:
        for (var p = 8; p + 12 <= b.length;) {
          if (d.getUint32(p + 4) == 0x49454E44) return true; // IEND
          p += 12 + d.getUint32(p);
        }
        return false;
      case ImageFormat.jpeg:
        var p = 2;
        while (p + 4 <= b.length) {
          if (b[p] != 0xFF) return false;
          final m = b[p + 1];
          if (m == 0xFF || m == 0x01 || (m >= 0xD0 && m <= 0xD8)) {
            p += m == 0xFF ? 1 : 2;
            continue;
          }
          p += 2 + d.getUint16(p + 2);
          if (m == 0xDA) {
            for (; p + 1 < b.length; p++) {
              if (b[p] == 0xFF && b[p + 1] == 0xD9) return true; // end marker
            }
          }
        }
        return false;
      case ImageFormat.gif:
        return gifFirstFrame(b) != null;
      case ImageFormat.webp:
        return d.getUint32(4, Endian.little) + 8 <= b.length;
      case ImageFormat.bmp:
        const le = Endian.little;
        final compression = d.getUint32(30, le);
        if (compression != 0 && compression != 3 && compression != 6) return true;
        final row = (d.getInt32(18, le) * d.getUint16(28, le) + 31) ~/ 32 * 4;
        return d.getUint32(10, le) + row * d.getInt32(22, le).abs() <= b.length;
      default:
        return true;
    }
  } on RangeError {
    return false;
  }
}

/// Position and size of the first frame, or null if its data is incomplete.
({int left, int top, int width, int height})? gifFirstFrame(Uint8List b) {
  try {
    final d = ByteData.sublistView(b);
    int table(int flags) => flags & 0x80 == 0 ? 0 : 3 << ((flags & 7) + 1);
    var p = 13 + table(b[10]);
    int skipBlocks(int p) {
      while (b[p] != 0) {
        p += b[p] + 1;
      }
      return p + 1;
    }

    while (true) {
      if (b[p] == 0x21) {
        p = skipBlocks(p + 2);
      } else if (b[p] == 0x2C) {
        int at(int o) => d.getUint16(p + o, Endian.little);
        final frame = (left: at(1), top: at(3), width: at(5), height: at(7));
        skipBlocks(p + 10 + table(b[p + 9]) + 1);
        return frame;
      } else {
        return null;
      }
    }
  } on RangeError {
    return null;
  }
}

/// Puts a GIF frame that is smaller than the picture back in its place.
Raster _onCanvas(Uint8List b, Raster r) {
  final d = ByteData.sublistView(b);
  final w = d.getUint16(6, Endian.little), h = d.getUint16(8, Endian.little);
  final f = gifFirstFrame(b)!;
  if (w == r.width && h == r.height) return r;
  if (r.width != f.width || r.height != f.height || f.left + f.width > w || f.top + f.height > h) {
    throw ConvertException('unsupported');
  }
  final src = r.toRgb();
  final out = Uint8List(w * h * 4);
  for (var y = 0; y < r.height; y++) {
    for (var x = 0; x < r.width; x++) {
      final s = (y * r.width + x) * src.channels, o = ((y + f.top) * w + x + f.left) * 4;
      out[o] = src.data[s];
      out[o + 1] = src.data[s + 1];
      out[o + 2] = src.data[s + 2];
      out[o + 3] = src.channels == 4 ? src.data[s + 3] : 255;
    }
  }
  return Raster(width: w, height: h, bits: 8, channels: 4, data: out);
}

/// ICC profile (tag 34675) from the first IFD of a TIFF.
Uint8List? readTiffIcc(Uint8List b) {
  try {
    final e = b[0] == 0x49 ? Endian.little : Endian.big;
    final d = ByteData.sublistView(b);
    final ifd = d.getUint32(4, e);
    final n = d.getUint16(ifd, e);
    for (var i = 0; i < n; i++) {
      final o = ifd + 2 + i * 12;
      if (d.getUint16(o, e) == 34675) {
        final count = d.getUint32(o + 4, e);
        final off = count <= 4 ? o + 8 : d.getUint32(o + 8, e);
        return Uint8List.fromList(b.sublist(off, off + count));
      }
    }
  } catch (_) {}
  return null;
}
