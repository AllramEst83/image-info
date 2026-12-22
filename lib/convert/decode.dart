import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../core/format_detector.dart';
import 'psd_reader.dart';
import 'raster.dart';
import 'writers.dart' show ConvertException;

/// Decodes a file (any format except HEIC, which needs the platform codec) at full size.
Raster decodeRaster(Uint8List bytes, ImageFormat format, {double? dpiX, double? dpiY}) {
  Raster r;
  switch (format) {
    case ImageFormat.psd:
      try {
        r = decodePsdComposite(bytes);
      } on PsdReadException catch (e) {
        throw ConvertException('psd_${e.reason}');
      }
    case ImageFormat.heic:
    case ImageFormat.unknown:
      throw ConvertException('failed');
    default:
      final image = switch (format) {
        ImageFormat.png => img.decodePng(bytes),
        ImageFormat.jpeg => img.decodeJpg(bytes),
        ImageFormat.gif => img.decodeGif(bytes),
        ImageFormat.bmp => img.decodeBmp(bytes),
        ImageFormat.tiff => img.decodeTiff(bytes),
        ImageFormat.webp => img.decodeWebP(bytes),
        _ => null,
      };
      if (image == null) throw ConvertException('failed');
      if (format == ImageFormat.tiff && bytes[0] == 0x4D && image.format == img.Format.uint16) {
        // The decoder leaves big-endian 16-bit samples byte-swapped; refuse rather than corrupt.
        throw ConvertException('tiff_be16');
      }
      r = Raster.fromImage(image);
      if (format == ImageFormat.tiff) r.icc ??= readTiffIcc(bytes);
  }
  r.dpiX ??= dpiX;
  r.dpiY ??= dpiY;
  return r;
}

/// ICC profile (tag 34675) from the first IFD of a TIFF, which the decoder doesn't expose.
Uint8List? readTiffIcc(Uint8List b) {
  try {
    final le = b[0] == 0x49;
    final e = le ? Endian.little : Endian.big;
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
