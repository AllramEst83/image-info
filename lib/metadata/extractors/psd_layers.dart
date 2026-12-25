import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../../core/resample.dart';
import '../model.dart';
import 'psd_pixels.dart';

/// Pixels of one layer, shrunk to the preview's grid. RGBA with colours already multiplied
/// by alpha, as `dart:ui` expects.
class LayerPixels {
  LayerPixels(this.left, this.top, this.width, this.height, this.rgba);
  final int left, top, width, height;
  final Uint8List rgba;
}

class LayerPixelSet {
  LayerPixelSet(this.width, this.height, this.layers, this.missing);

  /// Size of the whole picture at preview scale.
  final int width, height;

  /// By [LayerNode.index]. For a group this is its mask, stored in the alpha channel.
  final Map<int, LayerPixels> layers;

  /// Layers whose pixels could not be read.
  final Set<int> missing;
}

/// Whether [renderLayerPixels] can read this kind of PSD.
bool canRenderLayers(ImageReport r) =>
    r.hasLayers &&
    r.psdDepth != null &&
    bytesPerSample(r.psdDepth!) != null &&
    const [1, 3, 4].contains(r.psdMode) &&
    r.size <= 400 * 1024 * 1024;

/// Reads every layer at preview size. [budget] limits the memory of all layers together, so a
/// painting with a hundred layers gets a somewhat smaller preview instead of a crash.
/// Runs in a background isolate.
LayerPixelSet renderLayerPixels(String path, List<LayerNode> layers, int docW, int docH, int depth, int mode,
    {int maxEdge = 1600, int budget = 192 * 1024 * 1024}) {
  final all = <LayerNode>[];
  void walk(List<LayerNode> ls) {
    for (final l in ls) {
      all.add(l);
      walk(l.children);
    }
  }

  walk(layers);

  var (tw, th) = fitSize(docW, docH, maxEdge);
  final scale = tw / docW;
  var bytes = 0.0;
  for (final l in all) {
    final group = l.kind == LayerKind.group;
    if (group && l.mask == null) continue;
    final w = group ? docW : max(0, min(l.right, docW) - max(l.left, 0));
    final h = group ? docH : max(0, min(l.bottom, docH) - max(l.top, 0));
    bytes += w * scale * h * scale * 4;
  }
  if (bytes > budget) (tw, th) = fitSize(docW, docH, max(64, (max(tw, th) * sqrt(budget / bytes)).floor()));

  final out = <int, LayerPixels>{};
  final missing = <int>{};
  final file = File(path).openSync();
  try {
    final size = file.lengthSync();
    for (final l in all) {
      try {
        final px = _render(file, size, l, docW, docH, tw, th, depth, mode);
        if (px != null) out[l.index] = px;
      } catch (_) {
        missing.add(l.index); // a damaged layer only loses itself
      }
    }
  } finally {
    file.closeSync();
  }
  return LayerPixelSet(tw, th, out, missing);
}

LayerPixels? _render(
    RandomAccessFile file, int fileSize, LayerNode l, int docW, int docH, int tw, int th, int depth, int mode) {
  Uint8List? plane(int id, int w, int h) {
    final ch = l.channels.where((c) => c.id == id).firstOrNull;
    if (ch == null) return null;
    if (ch.offset + ch.length > fileSize) throw const FormatException('channel outside file');
    file.setPositionSync(ch.offset);
    final p = decodeChannel(file.readSync(ch.length), 0, ch.length, w, h, depth);
    if (p == null) throw const FormatException('unreadable channel');
    return p;
  }

  final m = l.mask;
  final mw = m == null ? 0 : m.right - m.left, mh = m == null ? 0 : m.bottom - m.top;
  final maskPlane = m != null && mw > 0 && mh > 0 ? plane(-2, mw, mh) : null;

  /// Multiplies [a], which covers the given area of the document, by the layer's mask.
  void applyMask(Uint8List a, int left, int top, int w, int h) {
    if (m == null) return;
    for (var y = 0, i = 0; y < h; y++) {
      final my = y + top - m.top;
      final inside = maskPlane != null && my >= 0 && my < mh;
      for (var x = 0; x < w; x++, i++) {
        final mx = x + left - m.left;
        final v = inside && mx >= 0 && mx < mw ? maskPlane[my * mw + mx] : m.outside;
        if (v != 255) a[i] = (a[i] * v + 127) ~/ 255;
      }
    }
  }

  if (l.kind == LayerKind.group) {
    if (m == null) return null;
    final a = Uint8List(docW * docH)..fillRange(0, docW * docH, 255);
    applyMask(a, 0, 0, docW, docH);
    return _shrink(const [], a, 0, 0, docW, docH, docW, docH, tw, th);
  }

  final w = l.width, h = l.height;
  if (w <= 0 || h <= 0) return null;
  if (w * h > 100000000) throw const FormatException('layer too large');
  final color = [for (var id = 0; id < (mode == 1 ? 1 : mode); id++) plane(id, w, h)];
  if (color.any((p) => p == null)) throw const FormatException('missing channel');
  final alpha = plane(-1, w, h) ?? (Uint8List(w * h)..fillRange(0, w * h, 255));
  applyMask(alpha, l.left, l.top, w, h);
  if (mode == 4) {
    // Inverted ink values: 255 is no ink.
    final k = color[3]!;
    for (final p in color.take(3)) {
      for (var i = 0; i < k.length; i++) {
        p![i] = p[i] * k[i] ~/ 255;
      }
    }
  }
  final rgb = mode == 1 ? [color[0]!, color[0]!, color[0]!] : [color[0]!, color[1]!, color[2]!];
  return _shrink(rgb, alpha, l.left, l.top, w, h, docW, docH, tw, th);
}

/// Averages onto the same pixel grid as the merged preview, so layers line up with it and with
/// each other. An empty [rgb] gives black, for masks.
LayerPixels? _shrink(List<Uint8List> rgb, Uint8List alpha, int left, int top, int w, int h, int docW, int docH,
    int tw, int th) {
  final right = left + w, bottom = top + h;
  if (right <= 0 || bottom <= 0 || left >= docW || top >= docH) return null;
  final tx0 = max(0, max(left, 0) * tw ~/ docW - 1), tx1 = min(tw, right * tw ~/ docW + 2);
  final ty0 = max(0, max(top, 0) * th ~/ docH - 1), ty1 = min(th, bottom * th ~/ docH + 2);
  final ow = tx1 - tx0, oh = ty1 - ty0;
  final out = Uint8List(ow * oh * 4);
  final hasColor = rgb.isNotEmpty;
  final r = hasColor ? rgb[0] : alpha, g = hasColor ? rgb[1] : alpha, b = hasColor ? rgb[2] : alpha;
  for (var ty = ty0, o = 0; ty < ty1; ty++) {
    final y0 = ty * docH ~/ th, y1 = max(y0 + 1, (ty + 1) * docH ~/ th);
    final sy0 = max(y0, top), sy1 = min(y1, bottom);
    for (var tx = tx0; tx < tx1; tx++, o += 4) {
      final x0 = tx * docW ~/ tw, x1 = max(x0 + 1, (tx + 1) * docW ~/ tw);
      final sx0 = max(x0, left), sx1 = min(x1, right);
      var sr = 0, sg = 0, sb = 0, sa = 0;
      for (var y = sy0; y < sy1; y++) {
        var i = (y - top) * w + sx0 - left;
        for (var x = sx0; x < sx1; x++, i++) {
          final a = alpha[i];
          if (a == 0) continue;
          sa += a;
          if (hasColor) {
            sr += r[i] * a;
            sg += g[i] * a;
            sb += b[i] * a;
          }
        }
      }
      if (sa == 0) continue;
      final area = (x1 - x0) * (y1 - y0);
      final full = area * 255;
      out[o] = (sr + full ~/ 2) ~/ full;
      out[o + 1] = (sg + full ~/ 2) ~/ full;
      out[o + 2] = (sb + full ~/ 2) ~/ full;
      out[o + 3] = (sa + area ~/ 2) ~/ area;
    }
  }
  return LayerPixels(tx0, ty0, ow, oh, out);
}
