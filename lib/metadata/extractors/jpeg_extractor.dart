import 'dart:convert';
import 'dart:typed_data';

import '../../core/byte_reader.dart';
import '../model.dart';
import 'exif_extractor.dart';
import 'icc_extractor.dart';
import 'xmp_extractor.dart';

Future<Extraction> extractJpeg(Uint8List b, [Extraction? into]) async {
  final out = into ?? Extraction();
  final image = out.group(GroupId.image);
  final iccParts = <int, Uint8List>{};
  var pos = 2;
  var sawSof = false;
  Uint8List? exif;

  while (pos + 4 <= b.length) {
    if (b[pos] != 0xFF) {
      pos++;
      continue;
    }
    final marker = b[pos + 1];
    if (marker == 0xFF) {
      pos++;
      continue;
    }
    if (marker == 0xD8 || (marker >= 0xD0 && marker <= 0xD7) || marker == 0x01) {
      pos += 2;
      continue;
    }
    if (marker == 0xD9 || marker == 0xDA) break;
    final len = (b[pos + 2] << 8) | b[pos + 3];
    final seg = pos + 4;
    final end = pos + 2 + len;
    if (len < 2 || end > b.length) break;
    final body = Uint8List.sublistView(b, seg, end);

    final isSof = marker >= 0xC0 && marker <= 0xCF && marker != 0xC4 && marker != 0xC8 && marker != 0xCC;
    if (isSof && !sawSof && body.length >= 6) {
      sawSof = true;
      final r = ByteReader(body);
      final precision = r.u8();
      out.height = r.u16();
      out.width = r.u16();
      final n = r.u8();
      final progressive = const {0xC2, 0xC6, 0xCA, 0xCE}.contains(marker);
      out.bitDepth = precision;
      out.colorModel = n == 1 ? ColorModel.gray : (n == 4 ? ColorModel.cmyk : ColorModel.rgb);
      image.add('bit_depth', '$precision');
      image.add('channels', '$n');
      image.add('color_mode', switch (n) { 1 => 'Grayscale', 3 => 'YCbCr', 4 => 'CMYK / YCCK', _ => '$n components' });
      image.add('compression', marker >= 0xC9 ? 'JPEG (arithmetic)' : 'JPEG (Huffman)');
      image.add('interlace', progressive ? 'Progressive' : 'Baseline');
      if (n == 3 && body.length >= 9) {
        const sub = {0x11: '4:4:4', 0x21: '4:2:2', 0x22: '4:2:0', 0x41: '4:1:1', 0x12: '4:4:0'};
        final s = body[7];
        image.add('subsampling', sub[s] ?? '0x${s.toRadixString(16)}');
      }
    } else if (marker == 0xE0 && body.length >= 14 && ascii.decode(body.sublist(0, 4), allowInvalid: true) == 'JFIF') {
      final units = body[7];
      final xd = (body[8] << 8) | body[9];
      final yd = (body[10] << 8) | body[11];
      if (xd == 0 || yd == 0) {
        // Zero means the resolution is not known.
      } else if (units == 1) {
        out.dpiX = xd.toDouble();
        out.dpiY = yd.toDouble();
      } else if (units == 2) {
        out.dpiX = xd * 2.54;
        out.dpiY = yd * 2.54;
      }
    } else if (marker == 0xE1) {
      exif ??= stripExifHeader(body);
      const xmpSig = 'http://ns.adobe.com/xap/1.0/\u0000';
      final head = latin1.decode(body.sublist(0, body.length < 29 ? body.length : 29), allowInvalid: true);
      if (head.startsWith(xmpSig)) {
        extractXmp(utf8.decode(body.sublist(xmpSig.length), allowMalformed: true), out);
      }
    } else if (marker == 0xE2 && body.length > 14 && latin1.decode(body.sublist(0, 11), allowInvalid: true) == 'ICC_PROFILE') {
      iccParts[body[12]] = Uint8List.sublistView(body, 14);
    } else if (marker == 0xFE) {
      out.group(GroupId.text).add('comment', utf8.decode(body, allowMalformed: true));
    }
    pos = end;
  }

  if (iccParts.isNotEmpty) {
    final keys = iccParts.keys.toList()..sort();
    final bb = BytesBuilder();
    for (final k in keys) {
      bb.add(iccParts[k]!);
    }
    extractIcc(bb.toBytes(), out);
  }
  if (exif != null) await extractExif(exif, out);
  return out;
}
