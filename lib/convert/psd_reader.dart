import 'dart:typed_data';

import '../core/byte_reader.dart';
import '../core/inflate.dart';
import '../metadata/extractors/psd_pixels.dart' show PsdVersionInfo, bytesPerSample, psdDpi;
import 'raster.dart';

class PsdReadException implements Exception {
  PsdReadException(this.reason);
  final String reason;
}

/// Decodes the merged (composite) image of a PSD at full size and full bit depth.
/// Throws when the file is incomplete or has no usable merged image.
Raster decodePsdComposite(Uint8List b) {
  try {
    return _decode(b);
  } on RangeError {
    throw PsdReadException('truncated');
  }
}

Raster _decode(Uint8List b) {
  final r = ByteReader(b);
  if (r.ascii(4) != '8BPS') throw PsdReadException('not_psd');
  if (r.u16() != 1) throw PsdReadException('psb');
  r.skip(6);
  final channels = r.u16();
  final h = r.u32();
  final w = r.u32();
  final depth = r.u16();
  final mode = r.u16();
  final bps = bytesPerSample(depth);
  if (bps == null) throw PsdReadException('depth');
  if (mode != 1 && mode != 3) throw PsdReadException('color_mode');
  final colors = mode == 1 ? 1 : 3;
  if (channels < colors) throw PsdReadException('channels');

  r.skip(r.u32()); // color mode data
  final resLen = r.u32();
  final resEnd = r.pos + resLen;
  double? dx, dy;
  Uint8List? icc;
  PsdVersionInfo? version;
  while (r.pos + 12 <= resEnd) {
    if (r.ascii(4) != '8BIM') break;
    final id = r.u16();
    final nameLen = r.u8();
    r.skip(nameLen + ((1 + nameLen) & 1));
    final len = r.u32();
    final start = r.pos;
    if (start + len > resEnd) break;
    if (id == 0x03ED) {
      (dx, dy) = psdDpi(Uint8List.sublistView(b, start, start + len));
    } else if (id == 0x0421) {
      version = PsdVersionInfo.parse(Uint8List.sublistView(b, start, start + len));
    } else if (id == 0x040F) {
      icc = Uint8List.fromList(b.sublist(start, start + len));
    }
    r.pos = start + len + (len & 1);
  }
  r.pos = resEnd;
  if (version != null && !version.hasMergedImage) throw PsdReadException('no_composite');

  // Layer & mask info: only needed to know whether channel 4 is real transparency.
  final lmLen = r.u32();
  final lmStart = r.pos;
  var mergedAlpha = false;
  if (lmLen > 0) {
    final liLen = r.u32();
    if (liLen > 0) {
      mergedAlpha = r.i16() < 0;
    } else {
      r.pos = lmStart + 4;
      r.skip(r.u32());
      while (r.pos + 12 <= lmStart + lmLen) {
        r.skip(4);
        final key = r.ascii(4);
        final len = r.u32();
        if (key == 'Lr16' || key == 'Lr32' || key == 'Layr') {
          mergedAlpha = r.i16() < 0;
          break;
        }
        r.pos += (len + 3) & ~3;
      }
    }
  }
  r.pos = lmStart + lmLen;

  final alpha = mergedAlpha && channels > colors;
  final count = colors + (alpha ? 1 : 0);
  final comp = r.u16();
  final planes = <Uint8List>[]; // each w*h*bps bytes, big-endian samples

  if (comp == 0) {
    for (var k = 0; k < count; k++) {
      final start = r.pos + k * w * h * bps;
      if (start + w * h * bps > b.length) throw PsdReadException('truncated');
      planes.add(Uint8List.sublistView(b, start, start + w * h * bps));
    }
  } else if (comp == 1) {
    final lens = <List<int>>[];
    for (var k = 0; k < channels; k++) {
      lens.add([for (var y = 0; y < h; y++) r.u16()]);
    }
    var p = r.pos;
    for (var k = 0; k < count; k++) {
      planes.add(_unpackPlane(b, p, lens[k], w, h, bps));
      p += lens[k].fold<int>(0, (a, c) => a + c);
    }
  } else if (comp == 2 || comp == 3) {
    // Whole composite is one zlib stream, channels one after another.
    final planeBytes = w * h * bps;
    final all = inflateLimited(Uint8List.sublistView(b, r.pos), planeBytes * channels).bytes;
    if (all.length < planeBytes * count) throw PsdReadException('truncated');
    for (var k = 0; k < count; k++) {
      final plane = Uint8List.fromList(all.sublist(k * planeBytes, (k + 1) * planeBytes));
      if (comp == 3) _unpredict(plane, w, h, bps);
      planes.add(plane);
    }
  } else {
    throw PsdReadException('compression');
  }

  final nc = count;
  final out = Uint8List(w * h * nc * bps);
  for (var k = 0; k < nc; k++) {
    final pl = planes[k];
    for (var i = 0; i < w * h; i++) {
      final o = (i * nc + k) * bps;
      out[o] = pl[i * bps];
      if (bps == 2) out[o + 1] = pl[i * bps + 1];
    }
  }
  // Gray mode with alpha => 2 channels; RGB with alpha => 4.
  final raster = Raster(width: w, height: h, bits: depth, channels: nc, data: out, icc: icc, dpiX: dx, dpiY: dy);
  if (version?.isPhotoshop ?? false) removeWhiteMatte(raster);
  return raster;
}

/// Photoshop stores the merged image of a transparent document blended onto white. This
/// undoes it, but only if every pixel fits that pattern, since other apps don't do this.
void removeWhiteMatte(Raster r) {
  if (!r.hasAlpha) return;
  final d = r.data;
  final nc = r.channels, bps = r.bytesPerSample, max = (1 << r.bits) - 1;
  final n = r.width * r.height;
  int rd(int i) => bps == 1 ? d[i] : (d[i * 2] << 8) | d[i * 2 + 1];
  for (var i = 0; i < n; i++) {
    final o = i * nc, a = rd(o + nc - 1);
    if (a == max) continue;
    for (var c = 0; c < nc - 1; c++) {
      if (rd(o + c) < max - a - 1) return;
    }
  }
  for (var i = 0; i < n; i++) {
    final o = i * nc, a = rd(o + nc - 1);
    if (a == max || a == 0) continue;
    for (var c = 0; c < nc - 1; c++) {
      final v = (((rd(o + c) - (max - a)) * max + a ~/ 2) ~/ a).clamp(0, max);
      if (bps == 1) {
        d[o + c] = v;
      } else {
        d[(o + c) * 2] = v >> 8;
        d[(o + c) * 2 + 1] = v & 0xFF;
      }
    }
  }
}

Uint8List _unpackPlane(Uint8List src, int pos, List<int> rowLens, int w, int h, int bps) {
  final out = Uint8List(w * h * bps);
  final rowBytes = w * bps;
  for (var y = 0; y < h; y++) {
    final end = pos + rowLens[y];
    if (end > src.length) throw PsdReadException('truncated');
    var o = y * rowBytes;
    final rowEnd = o + rowBytes;
    var p = pos;
    while (p < end && p < src.length && o < rowEnd) {
      final n = src[p++];
      if (n < 128) {
        final c = n + 1;
        for (var i = 0; i < c && o < rowEnd && p < src.length; i++) {
          out[o++] = src[p++];
        }
      } else if (n > 128) {
        final c = 257 - n;
        final v = p < src.length ? src[p++] : 0;
        for (var i = 0; i < c && o < rowEnd; i++) {
          out[o++] = v;
        }
      }
    }
    if (o < rowEnd) throw PsdReadException('truncated');
    pos = end;
  }
  return out;
}

void _unpredict(Uint8List d, int w, int h, int bps) {
  final rb = w * bps;
  for (var y = 0; y < h; y++) {
    final o = y * rb;
    if (bps == 1) {
      for (var x = 1; x < w; x++) {
        d[o + x] = (d[o + x] + d[o + x - 1]) & 0xFF;
      }
    } else {
      for (var x = 1; x < w; x++) {
        final a = (d[o + (x - 1) * 2] << 8) | d[o + (x - 1) * 2 + 1];
        final c = (d[o + x * 2] << 8) | d[o + x * 2 + 1];
        final s = (a + c) & 0xFFFF;
        d[o + x * 2] = s >> 8;
        d[o + x * 2 + 1] = s & 0xFF;
      }
    }
  }
}
