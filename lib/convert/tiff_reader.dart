import 'dart:typed_data';

import '../core/inflate.dart';
import 'raster.dart';

class TiffReadException implements Exception {
  TiffReadException(this.reason);
  final String reason; // 'unsupported' | 'truncated'
  @override
  String toString() => 'TiffReadException($reason)';
}

/// Pixel layout of the first page of a TIFF. [parse] only accepts combinations that
/// [decodeTiff] reads correctly; everything else throws instead of giving wrong pixels.
class TiffLayout {
  TiffLayout._({
    required this.endian,
    required this.width,
    required this.height,
    required this.bits,
    required this.samples,
    required this.photometric,
    required this.compression,
    required this.predictor,
    required this.planar,
    required this.reverseBits,
    required this.orientation,
    required this.tiled,
    required this.blockWidth,
    required this.blockHeight,
    required this.offsets,
    required this.counts,
    required this.alphaSample,
    required this.premultiplied,
    required this.colorMap,
  });

  final Endian endian;
  final int width, height, bits, samples, photometric, compression, predictor, orientation;
  final bool planar, reverseBits, tiled;
  final int blockWidth, blockHeight;
  final List<int> offsets;
  final List<int>? counts;
  final int? alphaSample; // index of the alpha sample, null when there is none
  final bool premultiplied;
  final List<int>? colorMap;

  bool get palette => photometric == 3;
  int get colorSamples => photometric == 2 ? 3 : 1;

  /// Channels that are neither colour nor transparency (such as a saved selection).
  bool get hasUnusedSamples => samples > colorSamples + (alphaSample == null ? 0 : 1);

  static TiffLayout parse(Uint8List b) {
    try {
      return _parse(b);
    } on RangeError {
      throw TiffReadException('truncated');
    }
  }

  static TiffLayout _parse(Uint8List b) {
    final d = ByteData.sublistView(b);
    final e = b[0] == 0x49 ? Endian.little : Endian.big;
    final ifd = d.getUint32(4, e);
    final n = d.getUint16(ifd, e);
    final tags = <int, (int, int, int)>{}; // tag -> type, count, position of the value slot
    for (var i = 0; i < n; i++) {
      final o = ifd + 2 + i * 12;
      tags[d.getUint16(o, e)] = (d.getUint16(o + 2, e), d.getUint32(o + 4, e), o + 8);
    }

    List<int>? ints(int tag) {
      final t = tags[tag];
      if (t == null) return null;
      final (type, count, slot) = t;
      final size = switch (type) { 1 => 1, 3 => 2, 4 => 4, _ => throw TiffReadException('unsupported') };
      final at = size * count <= 4 ? slot : d.getUint32(slot, e);
      if (at + size * count > b.length) throw TiffReadException('truncated');
      return [
        for (var i = 0; i < count; i++)
          switch (type) {
            1 => b[at + i],
            3 => d.getUint16(at + i * 2, e),
            _ => d.getUint32(at + i * 4, e),
          }
      ];
    }

    int one(int tag, int fallback) {
      final v = ints(tag);
      return v == null || v.isEmpty ? fallback : v.first;
    }

    void need(bool ok) {
      if (!ok) throw TiffReadException('unsupported');
    }

    final w = one(256, 0), h = one(257, 0);
    need(w > 0 && h > 0);
    final samples = one(277, 1);
    final bitList = ints(258) ?? const [1];
    final bits = bitList.first;
    need(bitList.every((v) => v == bits));
    final photo = one(262, -1);
    need(photo >= 0 && photo <= 3);
    final colors = photo == 2 ? 3 : 1;
    need(samples >= colors && samples <= 16);
    need(bits == 8 || (bits == 16 && photo != 3) || ((bits == 1 || bits == 2 || bits == 4) && samples == 1));
    need(photo != 2 || bits >= 8);
    need((ints(339) ?? const [1]).every((v) => v == 1)); // unsigned integers only
    final compression = one(259, 1);
    need(const {1, 5, 8, 32946, 32773}.contains(compression));
    final predictor = one(317, 1);
    need(predictor == 1 || (predictor == 2 && bits >= 8));
    final planar = one(284, 1) == 2 && samples > 1;
    final fill = one(266, 1);
    need(fill == 1 || fill == 2);

    int? alpha;
    var premultiplied = false;
    // Writers that leave the tag out while adding exactly one channel mean transparency, and
    // that is how other readers show it.
    final extra = ints(338) ?? (photo != 3 && samples == colors + 1 ? const [2] : const <int>[]);
    for (var i = 0; i < extra.length && colors + i < samples; i++) {
      if (extra[i] == 1 || extra[i] == 2) {
        alpha = colors + i;
        premultiplied = extra[i] == 1;
        break;
      }
    }

    List<int>? map;
    if (photo == 3) {
      map = ints(320);
      need(map != null && map.length >= 3 * (1 << bits));
    }

    final tiled = tags.containsKey(322);
    final bw = tiled ? one(322, 0) : w;
    final bh = tiled ? one(323, 0) : one(278, h).clamp(1, h);
    need(bw > 0 && bh > 0);
    // Some writers list tiles under the strip tags. libtiff treats the two as one field.
    final offsets = (tiled ? ints(324) : null) ?? ints(273);
    final counts = (tiled ? ints(325) : null) ?? ints(279);
    need(offsets != null && (counts != null || compression == 1));
    final across = (w + bw - 1) ~/ bw, down = (h + bh - 1) ~/ bh;
    final blocks = across * down * (planar ? samples : 1);
    if (offsets!.length < blocks || (counts != null && counts.length < blocks)) {
      throw TiffReadException('truncated');
    }
    // One block is decoded at a time; refuse absurd sizes from damaged headers.
    need(bw * bh * (planar ? 1 : samples) * bits ~/ 8 <= 1200 * 1024 * 1024);

    final orientation = one(274, 1);
    return TiffLayout._(
      endian: e,
      width: w,
      height: h,
      bits: bits,
      samples: samples,
      photometric: photo,
      compression: compression,
      predictor: compression == 5 || compression == 8 || compression == 32946 ? predictor : 1,
      planar: planar,
      reverseBits: fill == 2,
      orientation: orientation >= 1 && orientation <= 8 ? orientation : 1,
      tiled: tiled,
      blockWidth: bw,
      blockHeight: bh,
      offsets: offsets,
      counts: counts,
      alphaSample: alpha,
      premultiplied: premultiplied,
      colorMap: map,
    );
  }
}

/// Decodes the first page, turned the right way up.
///
/// [strict] refuses files with missing or damaged data (for conversion); otherwise the
/// missing part stays empty (for previews). [step] > 1 keeps only every n-th pixel, so a
/// preview of a huge file doesn't need memory for the full picture.
Raster decodeTiff(Uint8List b, {bool strict = true, int step = 1}) {
  final t = TiffLayout.parse(b);
  final srcBps = t.bits == 16 ? 2 : 1;
  final outW = (t.width + step - 1) ~/ step, outH = (t.height + step - 1) ~/ step;
  final colors = t.palette ? 3 : t.colorSamples;
  final nc = colors + (t.alphaSample == null ? 0 : 1);
  final out = Uint8List(outW * outH * nc * srcBps);

  final across = (t.width + t.blockWidth - 1) ~/ t.blockWidth;
  final down = (t.height + t.blockHeight - 1) ~/ t.blockHeight;
  final perBlock = t.planar ? 1 : t.samples;
  final perPlane = across * down;
  final hi = srcBps == 2 && t.endian == Endian.little ? 1 : 0;
  final lo = 1 - hi;
  final invert = t.photometric == 0 ? 0xFF : 0;
  final scale = t.bits < 8 && !t.palette ? 255 ~/ ((1 << t.bits) - 1) : 1;
  final map = t.colorMap;
  final mapSize = 1 << (t.bits > 8 ? 8 : t.bits);

  // Output channel -> source sample.
  final wanted = [for (var c = 0; c < t.colorSamples; c++) c, ?t.alphaSample];

  for (var plane = 0; plane < (t.planar ? t.samples : 1); plane++) {
    if (t.planar && !wanted.contains(plane)) continue;
    for (var by = 0; by < down; by++) {
      for (var bx = 0; bx < across; bx++) {
        final x0 = bx * t.blockWidth, y0 = by * t.blockHeight;
        final rows = t.tiled ? t.blockHeight : _min(t.blockHeight, t.height - y0);
        final data = _block(b, t, plane * perPlane + by * across + bx, rows, perBlock, strict);
        final copyW = _min(t.blockWidth, t.width - x0), copyH = _min(rows, t.height - y0);
        final firstX = (step - x0 % step) % step, firstY = (step - y0 % step) % step;
        for (var k = 0; k < wanted.length; k++) {
          final sample = wanted[k];
          if (t.planar && sample != plane) continue;
          final from = t.planar ? 0 : sample;
          final flip = k < t.colorSamples ? invert : 0;
          final dstC = k < t.colorSamples ? k : colors;
          for (var y = firstY; y < copyH; y += step) {
            var s = (y * t.blockWidth + firstX) * perBlock * srcBps + from * srcBps;
            var o = (((y0 + y) ~/ step) * outW + (x0 + firstX) ~/ step) * nc * srcBps;
            final sStep = perBlock * srcBps * step, oStep = nc * srcBps;
            if (map != null && k == 0) {
              for (var x = firstX; x < copyW; x += step, s += sStep, o += oStep) {
                final i = data[s];
                out[o] = map[i] >> 8;
                out[o + 1] = map[i + mapSize] >> 8;
                out[o + 2] = map[i + mapSize * 2] >> 8;
              }
            } else if (srcBps == 1) {
              for (var x = firstX; x < copyW; x += step, s += sStep, o += oStep) {
                out[o + dstC] = (data[s] * scale) ^ flip;
              }
            } else {
              for (var x = firstX; x < copyW; x += step, s += sStep, o += oStep) {
                out[o + dstC * 2] = data[s + hi] ^ flip;
                out[o + dstC * 2 + 1] = data[s + lo] ^ flip;
              }
            }
          }
        }
      }
    }
  }

  final r = Raster(width: outW, height: outH, bits: srcBps * 8, channels: nc, data: out);
  if (t.premultiplied) _unpremultiply(r, strict);
  return applyOrientation(r, t.orientation);
}

int _min(int a, int b) => a < b ? a : b;

/// One strip or tile, decompressed, with one byte (or two) per sample.
Uint8List _block(Uint8List b, TiffLayout t, int index, int rows, int perBlock, bool strict) {
  final rowBytes = (t.blockWidth * perBlock * t.bits + 7) ~/ 8;
  final expected = rowBytes * rows;
  final start = t.offsets[index];
  final end = start + (t.counts?[index] ?? expected);
  if (strict && (start >= b.length || end > b.length)) throw TiffReadException('truncated');
  final safeStart = _min(start, b.length);
  var src = Uint8List.sublistView(b, safeStart, end.clamp(safeStart, b.length));
  if (t.reverseBits) src = _reverse(src);

  Uint8List data;
  switch (t.compression) {
    case 1:
      data = src;
    case 5:
      data = _lzw(src, expected);
    case 32773:
      data = _packBits(src, expected);
    default:
      data = inflateLimited(src, expected).bytes;
  }
  if (data.length < expected) {
    if (strict) throw TiffReadException('truncated');
    data = Uint8List(expected)..setRange(0, data.length, data);
  }

  if (t.predictor == 2) {
    // The decompressed buffer is ours, so it can be changed in place.
    for (var y = 0; y < rows; y++) {
      final o = y * rowBytes;
      if (t.bits == 8) {
        for (var i = o + perBlock; i < o + rowBytes; i++) {
          data[i] = (data[i] + data[i - perBlock]) & 0xFF;
        }
      } else {
        final hi = t.endian == Endian.little ? 1 : 0, lo = 1 - hi;
        for (var i = o + perBlock * 2; i < o + rowBytes; i += 2) {
          final p = i - perBlock * 2;
          final v = ((data[i + hi] << 8) | data[i + lo]) + ((data[p + hi] << 8) | data[p + lo]);
          data[i + hi] = (v >> 8) & 0xFF;
          data[i + lo] = v & 0xFF;
        }
      }
    }
  }

  if (t.bits < 8) {
    final wide = Uint8List(t.blockWidth * rows);
    final mask = (1 << t.bits) - 1;
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < t.blockWidth; x++) {
        final bit = x * t.bits;
        wide[y * t.blockWidth + x] = (data[y * rowBytes + (bit >> 3)] >> (8 - t.bits - (bit & 7))) & mask;
      }
    }
    return wide;
  }
  return data;
}

Uint8List _reverse(Uint8List s) {
  final out = Uint8List(s.length);
  for (var i = 0; i < s.length; i++) {
    var v = s[i];
    v = ((v & 0xF0) >> 4) | ((v & 0x0F) << 4);
    v = ((v & 0xCC) >> 2) | ((v & 0x33) << 2);
    out[i] = ((v & 0xAA) >> 1) | ((v & 0x55) << 1);
  }
  return out;
}

Uint8List _packBits(Uint8List s, int expected) {
  final out = Uint8List(expected);
  var p = 0, o = 0;
  while (p < s.length && o < expected) {
    final n = s[p++];
    if (n < 128) {
      for (var i = 0; i <= n && o < expected && p < s.length; i++) {
        out[o++] = s[p++];
      }
    } else if (n > 128 && p < s.length) {
      final v = s[p++];
      for (var i = 0; i < 257 - n && o < expected; i++) {
        out[o++] = v;
      }
    }
  }
  return Uint8List.sublistView(out, 0, o);
}

/// TIFF flavour of LZW: most significant bit first, code width grows one code early.
Uint8List _lzw(Uint8List s, int expected) {
  // Files from before 1988 pack the bits the other way round; they start like this.
  if (s.length >= 2 && s[0] == 0 && s[1] & 1 == 1) throw TiffReadException('unsupported');
  final out = Uint8List(expected);
  final prefix = Int32List(4096), length = Int32List(4096);
  final suffix = Uint8List(4096), first = Uint8List(4096);
  for (var i = 0; i < 256; i++) {
    suffix[i] = first[i] = i;
    length[i] = 1;
    prefix[i] = -1;
  }
  var next = 258, width = 9, prev = -1, buffer = 0, bits = 0, p = 0, o = 0;

  while (o < expected) {
    while (bits < width) {
      if (p >= s.length) return Uint8List.sublistView(out, 0, o);
      buffer = (buffer << 8) | s[p++];
      bits += 8;
    }
    final code = buffer >> (bits - width);
    bits -= width;
    buffer &= (1 << bits) - 1;

    if (code == 256) {
      next = 258;
      width = 9;
      prev = -1;
      continue;
    }
    if (code == 257) break;
    if (prev < 0) {
      if (code > 255) break; // damaged
      out[o++] = code;
      prev = code;
      continue;
    }
    if (code > next || (code == next && next >= 4096)) break; // damaged
    final head = code < next ? first[code] : first[prev];
    if (next < 4096) {
      prefix[next] = prev;
      suffix[next] = head;
      first[next] = first[prev];
      length[next] = length[prev] + 1;
      next++;
    }
    final len = length[code];
    var at = o + len - 1;
    for (var c = code; c >= 0; c = prefix[c]) {
      if (at < expected) out[at] = suffix[c];
      at--;
    }
    o += len;
    if (o > expected) o = expected;
    prev = code;
    if (next >= (1 << width) - 1 && width < 12) width++;
  }
  return Uint8List.sublistView(out, 0, o);
}

/// Turns colours stored multiplied by their opacity into plain colours. Multiplying them
/// again gives back exactly the stored values, so nothing is lost.
void _unpremultiply(Raster r, bool strict) {
  final d = r.data;
  final nc = r.channels, bps = r.bytesPerSample, max = (1 << r.bits) - 1;
  int rd(int i) => bps == 1 ? d[i] : (d[i * 2] << 8) | d[i * 2 + 1];
  for (var px = 0; px < r.width * r.height; px++) {
    final o = px * nc;
    final a = rd(o + nc - 1);
    if (a == max) continue;
    for (var c = 0; c < nc - 1; c++) {
      final v = rd(o + c);
      if (strict && v > a) throw TiffReadException('unsupported'); // glow data other formats can't hold
      final n = a == 0 ? 0 : _min(max, (v * max + a ~/ 2) ~/ a);
      if (bps == 1) {
        d[o + c] = n;
      } else {
        d[(o + c) * 2] = n >> 8;
        d[(o + c) * 2 + 1] = n & 0xFF;
      }
    }
  }
}
