import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Bytes per sample for supported depths (8 and 16). Null for unsupported ones.
int? bytesPerSample(int depth) => switch (depth) { 8 => 1, 16 => 2, _ => null };

/// Unpacks PackBits data for [rows] rows of [rowBytes] bytes each into a w*h plane,
/// keeping the most significant byte of each sample.
Uint8List unpackRle(Uint8List src, int pos, List<int> rowLens, int w, int h, int bps) {
  final out = Uint8List(w * h);
  final row = Uint8List(w * bps);
  for (var y = 0; y < h; y++) {
    final end = pos + rowLens[y];
    var o = 0;
    var p = pos;
    while (p < end && p < src.length && o < row.length) {
      final n = src[p++];
      if (n < 128) {
        final c = n + 1;
        for (var i = 0; i < c && o < row.length && p < src.length; i++) {
          row[o++] = src[p++];
        }
      } else if (n > 128) {
        final c = 257 - n;
        final v = p < src.length ? src[p++] : 0;
        for (var i = 0; i < c && o < row.length; i++) {
          row[o++] = v;
        }
      }
    }
    for (var x = 0; x < w; x++) {
      out[y * w + x] = row[x * bps];
    }
    pos = end;
  }
  return out;
}

Uint8List _rawPlane(Uint8List src, int pos, int w, int h, int bps) {
  final out = Uint8List(w * h);
  final n = w * h;
  if (pos + n * bps > src.length) {
    final avail = (src.length - pos) ~/ bps;
    for (var i = 0; i < avail && i < n; i++) {
      out[i] = src[pos + i * bps];
    }
    return out;
  }
  if (bps == 1) {
    out.setRange(0, n, src, pos);
  } else {
    for (var i = 0; i < n; i++) {
      out[i] = src[pos + i * bps];
    }
  }
  return out;
}

Uint8List? _zipPlane(Uint8List src, int pos, int end, int w, int h, int bps, bool predicted) {
  try {
    final d = Uint8List.fromList(ZLibDecoder().convert(Uint8List.sublistView(src, pos, end)));
    if (predicted) {
      final rowBytes = w * bps;
      for (var y = 0; y < h; y++) {
        final o = y * rowBytes;
        if (o + rowBytes > d.length) break;
        if (bps == 1) {
          for (var x = 1; x < w; x++) {
            d[o + x] = (d[o + x] + d[o + x - 1]) & 0xFF;
          }
        } else {
          for (var x = 1; x < w; x++) {
            final a = (d[o + (x - 1) * 2] << 8) | d[o + (x - 1) * 2 + 1];
            final b = (d[o + x * 2] << 8) | d[o + x * 2 + 1];
            final s = (a + b) & 0xFFFF;
            d[o + x * 2] = s >> 8;
            d[o + x * 2 + 1] = s & 0xFF;
          }
        }
      }
    }
    return _rawPlane(d, 0, w, h, bps);
  } catch (_) {
    return null;
  }
}

/// Decodes one channel stored as [compression field][data] at [offset] (length [len])
/// from a buffer. Returns a w*h plane of 8-bit values or null if unsupported.
Uint8List? decodeChannel(Uint8List src, int offset, int len, int w, int h, int depth) {
  final bps = bytesPerSample(depth);
  if (bps == null || w <= 0 || h <= 0 || len < 2) return null;
  final comp = (src[offset] << 8) | src[offset + 1];
  final pos = offset + 2;
  final end = offset + len;
  switch (comp) {
    case 0:
      return _rawPlane(src, pos, w, h, bps);
    case 1:
      final lens = <int>[];
      for (var i = 0; i < h; i++) {
        lens.add((src[pos + i * 2] << 8) | src[pos + i * 2 + 1]);
      }
      return unpackRle(src, pos + h * 2, lens, w, h, bps);
    case 2:
    case 3:
      return _zipPlane(src, pos, end, w, h, bps, comp == 3);
  }
  return null;
}

Uint8List samplePlane(Uint8List p, int w, int h, int tw, int th) {
  if (tw == w && th == h) return p;
  final out = Uint8List(tw * th);
  for (var y = 0; y < th; y++) {
    final sy = (y * h ~/ th) * w;
    for (var x = 0; x < tw; x++) {
      out[y * tw + x] = p[sy + x * w ~/ tw];
    }
  }
  return out;
}

/// Combines sampled planes into RGBA and PNG-encodes. [mode]: 1 gray, 3 RGB, 4 CMYK.
/// For CMYK, PSD stores inverted ink values (255 = no ink).
Uint8List encodePlanesPng(int mode, List<Uint8List> color, Uint8List? alpha, int tw, int th) {
  final px = Uint8List(tw * th * 4);
  for (var i = 0; i < tw * th; i++) {
    int r, g, b;
    if (mode == 3) {
      r = color[0][i];
      g = color[1][i];
      b = color[2][i];
    } else if (mode == 4) {
      final k = color[3][i];
      r = color[0][i] * k ~/ 255;
      g = color[1][i] * k ~/ 255;
      b = color[2][i] * k ~/ 255;
    } else {
      r = g = b = color[0][i];
    }
    px[i * 4] = r;
    px[i * 4 + 1] = g;
    px[i * 4 + 2] = b;
    px[i * 4 + 3] = alpha?[i] ?? 255;
  }
  final image = img.Image.fromBytes(width: tw, height: th, bytes: px.buffer, numChannels: 4);
  return Uint8List.fromList(img.encodePng(image, level: 3));
}

(int, int) fitSize(int w, int h, int maxEdge) {
  if (w <= maxEdge && h <= maxEdge) return (w, h);
  final s = maxEdge / (w > h ? w : h);
  return ((w * s).round().clamp(1, maxEdge), (h * s).round().clamp(1, maxEdge));
}
