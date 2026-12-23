import 'dart:convert';
import 'dart:typed_data';

import '../../convert/decode.dart' show bmpHasAlpha, gifFirstFrame;
import '../../core/byte_reader.dart';
import '../model.dart';
import 'exif_extractor.dart';
import 'icc_extractor.dart';
import 'xmp_extractor.dart';

Extraction extractGif(Uint8List b, [Extraction? into]) {
  final out = into ?? Extraction();
  final image = out.group(GroupId.image);
  final anim = out.group(GroupId.animation);
  final r = ByteReader(b, endian: Endian.little, offset: 6);
  out.width = r.u16();
  out.height = r.u16();
  final packed = r.u8();
  r.skip(2);
  if (packed & 0x80 != 0) {
    image.add('palette', '${1 << ((packed & 7) + 1)}');
    r.skip(3 * (1 << ((packed & 7) + 1)));
  }
  image.add('bit_depth', '${((packed >> 4) & 7) + 1}');
  image.add('compression', 'LZW');
  image.add('version', String.fromCharCodes(b, 0, 6));

  var frames = 0;
  var delayCs = 0;
  int? loops;
  var alpha = false;

  void skipSub() {
    while (r.remaining > 0) {
      final n = r.u8();
      if (n == 0) break;
      r.skip(n);
    }
  }

  try {
    while (r.remaining > 0) {
      final block = r.u8();
      if (block == 0x3B) break;
      if (block == 0x2C) {
        r.skip(8);
        final f = r.u8();
        if (f & 0x80 != 0) r.skip(3 * (1 << ((f & 7) + 1)));
        r.skip(1);
        skipSub();
        frames++;
      } else if (block == 0x21) {
        final label = r.u8();
        if (label == 0xF9) {
          r.skip(1);
          final flags = r.u8();
          delayCs += r.u16();
          r.skip(1);
          if (flags & 1 != 0) alpha = true;
          r.skip(1);
        } else if (label == 0xFF) {
          final n = r.u8();
          final id = r.ascii(n);
          if (id.startsWith('NETSCAPE')) {
            if (b[r.pos] >= 3 && b[r.pos + 1] == 1) loops = b[r.pos + 2] | (b[r.pos + 3] << 8);
          }
          skipSub();
        } else if (label == 0xFE) {
          final c = <int>[];
          while (true) {
            final n = r.u8();
            if (n == 0) break;
            c.addAll(r.take(n));
          }
          out.group(GroupId.text).add('comment', latin1.decode(c, allowInvalid: true));
        } else {
          skipSub();
        }
      } else {
        break;
      }
    }
  } catch (_) {}

  // A picture that doesn't cover the whole canvas leaves the rest transparent.
  final f = gifFirstFrame(b);
  if (f != null && (f.width < out.width! || f.height < out.height!)) alpha = true;
  out.bitDepth = 8;
  out.hasAlpha = alpha;
  out.frames = frames < 1 ? 1 : frames;
  image.add('alpha', alpha ? 'true' : 'false', kind: EntryKind.bool);
  if (frames > 1) {
    anim.add('frames', '$frames');
    anim.add('duration', '${(delayCs / 100).toStringAsFixed(2)} s');
    anim.add('loops', loops == null ? '1' : (loops == 0 ? 'infinite' : '$loops'));
  }
  return out;
}

Extraction extractBmp(Uint8List b, [Extraction? into]) {
  final out = into ?? Extraction();
  final image = out.group(GroupId.image);
  final r = ByteReader(b, endian: Endian.little, offset: 14);
  final size = r.u32();
  if (size == 12) {
    out.width = r.u16();
    out.height = r.u16();
    r.skip(2);
    image.add('bit_depth', '${r.u16()}');
    out.unsupportedVariant = true; // old OS/2 header
    image.add('compression', 'None');
  } else {
    out.width = r.i32();
    final h = r.i32();
    out.height = h.abs();
    r.skip(2);
    final bpp = r.u16();
    final comp = r.u32();
    r.skip(4);
    final xp = r.i32();
    final yp = r.i32();
    final colors = r.u32();
    out.bitDepth = 8;
    out.hasAlpha = bmpHasAlpha(b);
    out.unsupportedVariant = comp == 4 || comp == 5 || comp > 6;
    image.add('bit_depth', '$bpp');
    const names = {0: 'None', 1: 'RLE 8-bit', 2: 'RLE 4-bit', 3: 'Bit fields', 4: 'JPEG', 5: 'PNG', 6: 'Bit fields (alpha)'};
    image.add('compression', names[comp] ?? '$comp');
    image.add('alpha', out.hasAlpha ? 'true' : 'false', kind: EntryKind.bool);
    image.add('row_order', h < 0 ? 'Top-down' : 'Bottom-up');
    if (colors > 0) image.add('palette', '$colors');
    if (xp > 0) out.dpiX = xp * 0.0254;
    if (yp > 0) out.dpiY = yp * 0.0254;
  }
  return out;
}

Future<Extraction> extractWebp(Uint8List b, [Extraction? into]) async {
  final out = into ?? Extraction();
  final image = out.group(GroupId.image);
  final anim = out.group(GroupId.animation);
  final r = ByteReader(b, endian: Endian.little, offset: 12);
  var frames = 0;
  while (r.remaining >= 8) {
    final tag = r.ascii(4);
    final size = r.u32();
    final start = r.pos;
    if (start + size > b.length) break;
    final body = Uint8List.sublistView(b, start, start + size);
    final c = ByteReader(body, endian: Endian.little);
    try {
      switch (tag) {
        case 'VP8 ':
          image.add('compression', 'Lossy (VP8)');
          c.skip(6);
          out.width ??= c.u16() & 0x3FFF;
          out.height ??= c.u16() & 0x3FFF;
        case 'VP8L':
          image.add('compression', 'Lossless (VP8L)');
          c.skip(1);
          final bits = c.u32();
          out.width ??= (bits & 0x3FFF) + 1;
          out.height ??= ((bits >> 14) & 0x3FFF) + 1;
          out.hasAlpha = (bits >> 28) & 1 == 1;
          image.add('alpha', (bits >> 28) & 1 == 1 ? 'true' : 'false', kind: EntryKind.bool);
        case 'VP8X':
          final flags = c.u8();
          c.skip(3);
          out.width = (c.u8() | (c.u8() << 8) | (c.u8() << 16)) + 1;
          out.height = (c.u8() | (c.u8() << 8) | (c.u8() << 16)) + 1;
          out.hasAlpha = flags & 0x10 != 0;
          image.add('alpha', flags & 0x10 != 0 ? 'true' : 'false', kind: EntryKind.bool);
          image.add('animated', flags & 0x02 != 0 ? 'true' : 'false', kind: EntryKind.bool);
        case 'ANIM':
          c.skip(4);
          final l = c.u16();
          anim.add('loops', l == 0 ? 'infinite' : '$l');
        case 'ANMF':
          frames++;
        case 'EXIF':
          await extractExif(stripExifHeader(body) ?? body, out);
        case 'XMP ':
          extractXmp(utf8.decode(body, allowMalformed: true), out);
        case 'ICCP':
          extractIcc(body, out);
      }
    } catch (_) {}
    r.pos = start + size + (size & 1);
  }
  out.bitDepth = 8;
  if (frames > 0) {
    out.frames = frames;
    anim.add('frames', '$frames');
  }
  return out;
}

Future<Extraction> extractHeic(Uint8List b, [Extraction? into]) async {
  final out = into ?? Extraction();
  final d = ByteData.sublistView(b);
  // The boxes sit in the header part. The largest 'ispe' is the full picture in practice.
  final limit = b.length < 4 * 1024 * 1024 ? b.length : 4 * 1024 * 1024;
  var bw = 0, bh = 0, bits = 8, rotation = 0;
  for (var i = 4; i + 20 < limit; i++) {
    final c = b[i];
    if (c == 0x69 && b[i + 1] == 0x73 && b[i + 2] == 0x70 && b[i + 3] == 0x65) {
      final w = d.getUint32(i + 8), h = d.getUint32(i + 12);
      if (w < 100000 && h < 100000 && w * h > bw * bh) {
        bw = w;
        bh = h;
      }
    } else if (c == 0x69 && b[i + 1] == 0x72 && b[i + 2] == 0x6F && b[i + 3] == 0x74 && d.getUint32(i - 4) == 9) {
      rotation = b[i + 4] & 3; // 'irot': quarter turns
    } else if (c == 0x70 && b[i + 1] == 0x69 && b[i + 2] == 0x78 && b[i + 3] == 0x69 && b[i + 8] > 0) {
      if (b[i + 9] > bits && b[i + 9] <= 16) bits = b[i + 9]; // 'pixi': bits per channel
    }
  }
  if (bw > 0) {
    out.width = rotation.isOdd ? bh : bw;
    out.height = rotation.isOdd ? bw : bh;
  }
  out.bitDepth = bits;
  final brand = String.fromCharCodes(b, 8, 12);
  out.group(GroupId.image)
    ..add('bit_depth', '$bits')
    ..add('compression', brand == 'avif' ? 'AV1 / AVIF' : 'HEVC / HEIF');
  // EXIF is stored as "Exif\0\0" followed by a TIFF block somewhere in the data.
  for (var i = 12; i + 14 < b.length; i++) {
    if (b[i] != 0x45 || b[i + 1] != 0x78 || b[i + 2] != 0x69 || b[i + 3] != 0x66 || b[i + 4] != 0 || b[i + 5] != 0) {
      continue;
    }
    final m = b[i + 6];
    if ((m == 0x49 || m == 0x4D) && b[i + 7] == m) {
      await extractExif(Uint8List.sublistView(b, i + 6), out);
      break;
    }
  }
  return out;
}
