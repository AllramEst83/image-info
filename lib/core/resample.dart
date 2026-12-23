import 'dart:typed_data';

/// Largest size with the same aspect ratio whose edges are at most [maxEdge].
(int, int) fitSize(int w, int h, int maxEdge) {
  if (w <= maxEdge && h <= maxEdge) return (w, h);
  final s = maxEdge / (w > h ? w : h);
  return ((w * s).round().clamp(1, maxEdge), (h * s).round().clamp(1, maxEdge));
}

/// Shrinks one 8-bit channel by averaging, so thin lines don't disappear.
///
/// The channel starts at [offset] in [src] and repeats every [stride] bytes. With [alpha],
/// colours are weighted by opacity, so hidden pixels don't bleed into soft edges.
Uint8List boxSample(
  Uint8List src,
  int w,
  int h,
  int tw,
  int th, {
  int stride = 1,
  int offset = 0,
  Uint8List? alpha,
  int alphaStride = 1,
  int alphaOffset = 0,
}) {
  final out = Uint8List(tw * th);
  if (tw == w && th == h) {
    for (var i = 0, p = offset; i < out.length; i++, p += stride) {
      out[i] = src[p];
    }
    return out;
  }
  for (var y = 0; y < th; y++) {
    final y0 = y * h ~/ th;
    var y1 = (y + 1) * h ~/ th;
    if (y1 <= y0) y1 = y0 + 1;
    for (var x = 0; x < tw; x++) {
      final x0 = x * w ~/ tw;
      var x1 = (x + 1) * w ~/ tw;
      if (x1 <= x0) x1 = x0 + 1;
      var sum = 0, weight = 0;
      for (var sy = y0; sy < y1; sy++) {
        var i = sy * w + x0;
        for (var sx = x0; sx < x1; sx++, i++) {
          final a = alpha == null ? 1 : alpha[i * alphaStride + alphaOffset];
          sum += src[i * stride + offset] * a;
          weight += a;
        }
      }
      out[y * tw + x] = weight == 0 ? 0 : (sum + weight ~/ 2) ~/ weight;
    }
  }
  return out;
}
