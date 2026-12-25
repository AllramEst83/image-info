import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../convert/psd_reader.dart' show removeWhiteMatte;
import '../../convert/raster.dart';
import '../../core/byte_reader.dart';
import '../../core/resample.dart';
import '../model.dart';
import 'exif_extractor.dart';
import 'icc_extractor.dart';
import 'psd_pixels.dart';
import 'xmp_extractor.dart';

class PsdResult {
  PsdResult(this.extraction, this.layers, this.preview, this.depth, this.mode);
  final Extraction extraction;
  final List<LayerNode> layers;
  final Uint8List? preview;
  final int depth, mode;
}

const _modes = {
  0: 'Bitmap',
  1: 'Grayscale',
  2: 'Indexed',
  3: 'RGB',
  4: 'CMYK',
  7: 'Multichannel',
  8: 'Duotone',
  9: 'Lab',
};

const _blend = {
  'norm': 'Normal',
  'diss': 'Dissolve',
  'dark': 'Darken',
  'mul ': 'Multiply',
  'idiv': 'Color Burn',
  'lbrn': 'Linear Burn',
  'dkCl': 'Darker Color',
  'lite': 'Lighten',
  'scrn': 'Screen',
  'div ': 'Color Dodge',
  'lddg': 'Linear Dodge (Add)',
  'lgCl': 'Lighter Color',
  'over': 'Overlay',
  'sLit': 'Soft Light',
  'hLit': 'Hard Light',
  'vLit': 'Vivid Light',
  'lLit': 'Linear Light',
  'pLit': 'Pin Light',
  'hMix': 'Hard Mix',
  'diff': 'Difference',
  'smud': 'Exclusion',
  'fsub': 'Subtract',
  'fdiv': 'Divide',
  'hue ': 'Hue',
  'sat ': 'Saturation',
  'colr': 'Color',
  'lum ': 'Luminosity',
  'pass': 'Pass Through',
};

const _adjustment = {
  'levl', 'curv', 'brit', 'blnc', 'blwh', 'hue ', 'hue2', 'selc', 'mixr', 'grdm', 'phfl', 'expA', 'thrs', 'nvrt', 'post', 'vibA', 'clrL'
};

class _Raw {
  int top = 0, left = 0, bottom = 0, right = 0;
  final channels = <ChannelRef>[];
  String blend = 'norm';
  String? dividerBlend;
  int opacity = 255, flags = 0;
  bool clipping = false, hasMask = false;
  String name = '';
  String? uniName;
  int divider = 0;
  int? fillOpacity;
  LayerMask? mask;
  final keys = <String>{};
}

Future<PsdResult> parsePsd(Uint8List b, [Extraction? into]) async {
  final out = into ?? Extraction();
  final r = ByteReader(b);
  r.skip(4);
  final version = r.u16();
  r.skip(6);
  final channels = r.u16();
  final height = r.u32();
  final width = r.u32();
  final depth = r.u16();
  final mode = r.u16();
  out.width = width;
  out.height = height;
  out.bitDepth = depth;
  out.colorModel = switch (mode) {
    1 => ColorModel.gray,
    3 => ColorModel.rgb,
    4 => ColorModel.cmyk,
    _ => ColorModel.other,
  };

  final image = out.group(GroupId.image);
  image.add('bit_depth', '$depth');
  image.add('channels', '$channels');
  image.add('color_mode', _modes[mode] ?? '$mode');
  image.add('compression', 'Per layer (RLE / ZIP / raw)');
  if (version == 2) {
    out.warnings.add('psb');
    return PsdResult(out, const [], null, depth, mode);
  }

  r.skip(r.u32()); // color mode data
  final resLen = r.u32();
  final resEnd = r.pos + resLen;
  Uint8List? thumbJpeg;
  PsdVersionInfo? info;
  try {
    while (r.pos + 12 <= resEnd) {
      final sig = r.ascii(4);
      if (sig != '8BIM' && sig != 'MeSa') break;
      final id = r.u16();
      final nameLen = r.u8();
      r.skip(nameLen + ((1 + nameLen) & 1));
      final len = r.u32();
      final start = r.pos;
      if (start + len > resEnd) break;
      final d = Uint8List.sublistView(b, start, start + len);
      try {
        switch (id) {
        case 0x03ED:
          final (x, y) = psdDpi(d);
          out.dpiX = x;
          out.dpiY = y;
        case 0x040F:
          extractIcc(d, out);
        case 0x0424:
          extractXmp(utf8.decode(d, allowMalformed: true), out);
        case 0x0422:
          await extractExif(d, out);
        case 0x040C:
          if (d.length > 28 && ByteData.sublistView(d).getUint32(0) == 1) {
            thumbJpeg = Uint8List.fromList(d.sublist(28));
          }
        case 0x0421:
          info = PsdVersionInfo.parse(d);
          out.group(GroupId.authoring)
            ..add('psd_writer', info?.writer)
            ..add('psd_reader', info?.reader);
        }
      } catch (_) {
        // One damaged resource must not hide the ones after it.
      }
      r.pos = start + len + (len & 1);
    }
  } catch (_) {}
  r.pos = resEnd;
  if (info != null && !info.hasMergedImage) {
    out.noComposite = true;
    out.warnings.add('no_composite');
  }

  final lmLen = r.u32();
  final lmStart = r.pos;
  final lmEnd = lmStart + lmLen;

  var layers = <LayerNode>[];
  var mergedAlpha = false;
  if (lmLen > 0) {
    try {
      final liLen = r.u32();
      List<_Raw> raws = const [];
      if (liLen > 0) {
        final res = _parseLayerInfo(r, r.pos + liLen);
        raws = res.$1;
        mergedAlpha = res.$2;
      } else {
        // 16/32-bit documents keep layers in a tagged block after the global mask.
        r.pos = lmStart + 4;
        final gm = r.u32();
        r.skip(gm);
        while (r.pos + 12 <= lmEnd) {
          r.skip(4);
          final key = r.ascii(4);
          final len = r.u32();
          if (key == 'Lr16' || key == 'Lr32' || key == 'Layr') {
            final res = _parseLayerInfo(r, r.pos + len);
            raws = res.$1;
            mergedAlpha = res.$2;
            break;
          }
          r.pos += (len + 3) & ~3;
        }
      }
      layers = _buildTree(raws);
      final real = raws.where((x) => x.divider == 0).length;
      final groups = raws.where((x) => x.divider == 1 || x.divider == 2).length;
      image.add('layers', '$real');
      image.add('groups', '$groups');
    } catch (e) {
      out.warnings.add('layers_failed');
    }
  }

  final colorChannels = mode == 1 ? 1 : mode == 4 ? 4 : 3;
  out.hasAlpha = mergedAlpha && channels > colorChannels;
  out.unusedChannels = channels > colorChannels + (out.hasAlpha ? 1 : 0);
  Uint8List? preview;
  try {
    if (!out.noComposite) {
      preview = _composite(b, lmEnd, width, height, channels, depth, mode, mergedAlpha, info?.isPhotoshop ?? false);
    }
  } catch (_) {}
  preview ??= thumbJpeg;
  return PsdResult(out, layers, preview, depth, mode);
}

bool _isSignature(Uint8List b, int p) =>
    p + 4 <= b.length &&
    b[p] == 0x38 && b[p + 1] == 0x42 &&
    ((b[p + 2] == 0x49 && b[p + 3] == 0x4D) || (b[p + 2] == 0x36 && b[p + 3] == 0x34)); // 8BIM or 8B64

(List<_Raw>, bool) _parseLayerInfo(ByteReader r, int end) {
  final b = r.bytes;
  var count = r.i16();
  final merged = count < 0;
  count = count.abs();
  final raws = <_Raw>[];
  for (var i = 0; i < count; i++) {
    final l = _Raw();
    l.top = r.i32();
    l.left = r.i32();
    l.bottom = r.i32();
    l.right = r.i32();
    final nch = r.u16();
    for (var c = 0; c < nch; c++) {
      final id = r.i16();
      final len = r.u32();
      l.channels.add(ChannelRef(id, 0, len));
    }
    r.skip(4); // '8BIM'
    l.blend = r.ascii(4);
    l.opacity = r.u8();
    l.clipping = r.u8() != 0;
    l.flags = r.u8();
    r.skip(1);
    final extraLen = r.u32();
    final extraEnd = r.pos + extraLen;
    final maskLen = r.u32();
    l.hasMask = maskLen > 0;
    final maskEnd = r.pos + maskLen;
    if (maskLen >= 18) {
      final t = r.i32(), lf = r.i32(), bt = r.i32(), rt = r.i32();
      final outside = r.u8();
      if (r.u8() & 2 == 0) l.mask = LayerMask(lf, t, rt, bt, outside); // bit 1: switched off
    }
    r.pos = maskEnd;
    r.skip(r.u32()); // blending ranges
    final nameLen = r.u8();
    l.name = r.latin1String(nameLen);
    r.pos += (4 - ((1 + nameLen) % 4)) % 4;
    while (r.pos + 12 <= extraEnd) {
      // Some apps pad odd-sized blocks without counting the extra byte.
      if (!_isSignature(b, r.pos) && _isSignature(b, r.pos + 1)) r.skip(1);
      if (!_isSignature(b, r.pos)) break;
      r.skip(4);
      final key = r.ascii(4);
      final len = r.u32();
      final next = r.pos + len;
      if (next > extraEnd) break;
      l.keys.add(key);
      switch (key) {
        case 'lsct' || 'lsdk':
          l.divider = r.u32();
          // A group's own blend mode is stored here; the record itself says 'norm'.
          if (len >= 12) {
            r.skip(4);
            l.dividerBlend = r.ascii(4);
          }
        case 'luni':
          l.uniName = r.utf16be(r.u32()).replaceAll('\u0000', '');
        case 'iOpa':
          l.fillOpacity = r.u8();
      }
      r.pos = next;
    }
    r.pos = extraEnd;
    raws.add(l);
  }
  // Channel image data follows all records, in layer/channel order.
  var off = r.pos;
  for (final l in raws) {
    for (var i = 0; i < l.channels.length; i++) {
      final c = l.channels[i];
      l.channels[i] = ChannelRef(c.id, off, c.length);
      off += c.length;
    }
  }
  r.pos = end;
  return (raws, merged);
}

LayerKind _kind(_Raw l) {
  if (l.keys.contains('TySh') || l.keys.contains('tySh')) return LayerKind.text;
  if (l.keys.contains('SoLd') || l.keys.contains('SoLE') || l.keys.contains('PlLd') || l.keys.contains('lnk2')) return LayerKind.smartObject;
  if (l.keys.any(_adjustment.contains)) return LayerKind.adjustment;
  final vector = l.keys.contains('vmsk') || l.keys.contains('vsms');
  // A shape is a fill cut out by a vector mask; a pixel layer can have a vector mask too.
  if (l.keys.contains('SoCo') || l.keys.contains('GdFl') || l.keys.contains('PtFl') || l.keys.contains('vscg')) {
    return vector ? LayerKind.shape : LayerKind.fill;
  }
  return LayerKind.pixel;
}

String _blendName(String key) => _blend[key] ?? key.trim();

LayerNode _node(_Raw l, int index, LayerKind kind, {List<LayerNode>? children}) => LayerNode(
      index: index,
      name: (l.uniName?.isNotEmpty ?? false) ? l.uniName! : l.name,
      kind: kind,
      visible: l.flags & 2 == 0,
      opacity: l.opacity,
      blendMode: _blendName(kind == LayerKind.group ? l.dividerBlend ?? l.blend : l.blend),
      left: l.left,
      top: l.top,
      right: l.right,
      bottom: l.bottom,
      clipping: l.clipping,
      fillOpacity: l.fillOpacity,
      hasMask: l.hasMask || l.keys.contains('vmsk') || l.keys.contains('vsms'),
      mask: l.mask,
      inexact: const ['vmsk', 'vsms', 'lfx2', 'lfxs', 'lmfx', 'lrFX'].any(l.keys.contains),
      transparencyLocked: l.flags & 1 != 0,
      open: l.divider != 2,
      channels: l.channels,
      children: children,
    );

List<LayerNode> _buildTree(List<_Raw> raws) {
  final stack = <List<LayerNode>>[[]];
  const maxDepth = 200; // far beyond what any app allows; keeps damaged files from overflowing the stack
  var tooDeep = 0;
  for (var i = 0; i < raws.length; i++) {
    final l = raws[i];
    if (l.divider == 3) {
      stack.length > maxDepth ? tooDeep++ : stack.add([]);
    } else if (tooDeep > 0 && (l.divider == 1 || l.divider == 2)) {
      tooDeep--;
    } else if (l.divider == 1 || l.divider == 2) {
      final kids = stack.length > 1 ? stack.removeLast() : <LayerNode>[];
      stack.last.add(_node(l, i, LayerKind.group, children: kids.reversed.toList()));
    } else {
      stack.last.add(_node(l, i, _kind(l)));
    }
  }
  while (stack.length > 1) {
    final kids = stack.removeLast();
    stack.last.addAll(kids);
  }
  return stack.first.reversed.toList();
}

Uint8List? _composite(Uint8List b, int pos, int w, int h, int channels, int depth, int mode, bool mergedAlpha,
    bool photoshop) {
  final bps = bytesPerSample(depth);
  if (bps == null || (mode != 1 && mode != 3 && mode != 4)) return null;
  final needed = mode == 1 ? 1 : mode;
  if (channels < needed || pos + 2 > b.length) return null;
  final comp = (b[pos] << 8) | b[pos + 1];
  final (tw, th) = fitSize(w, h, 1600);
  final wantAlpha = mergedAlpha && channels > needed;

  Uint8List Function(int) planeAt;
  if (comp == 0) {
    planeAt = (k) => _rawPlaneAt(b, pos + 2 + k * w * h * bps, w, h, bps);
  } else if (comp == 1) {
    var p = pos + 2;
    final lens = <List<int>>[];
    for (var k = 0; k < channels; k++) {
      final row = <int>[];
      for (var y = 0; y < h; y++) {
        row.add((b[p] << 8) | b[p + 1]);
        p += 2;
      }
      lens.add(row);
    }
    final starts = [p];
    for (final l in lens) {
      starts.add(starts.last + l.fold<int>(0, (a, c) => a + c));
    }
    planeAt = (k) => unpackRle(b, starts[k], lens[k], w, h, bps);
  } else {
    return null;
  }

  // Alpha first: colours are averaged by opacity. Not for Photoshop, whose colours are already
  // blended onto white and must be averaged as they are before that is undone.
  final alpha = wantAlpha ? planeAt(needed) : null;
  final weight = photoshop ? null : alpha;
  final color = [for (var k = 0; k < needed; k++) boxSample(planeAt(k), w, h, tw, th, alpha: weight)];
  final small = alpha == null ? null : boxSample(alpha, w, h, tw, th);
  if (photoshop && small != null && mode != 4) {
    final data = Uint8List(tw * th * (needed + 1));
    for (var i = 0; i < tw * th; i++) {
      for (var k = 0; k < needed; k++) {
        data[i * (needed + 1) + k] = color[k][i];
      }
      data[i * (needed + 1) + needed] = small[i];
    }
    final r = Raster(width: tw, height: th, bits: 8, channels: needed + 1, data: data);
    removeWhiteMatte(r);
    return r.previewPng(1600);
  }
  return encodePlanesPng(mode, color, small, tw, th);
}

Uint8List _rawPlaneAt(Uint8List b, int pos, int w, int h, int bps) {
  final out = Uint8List(w * h);
  for (var i = 0; i < w * h; i++) {
    final p = pos + i * bps;
    if (p >= b.length) break;
    out[i] = b[p];
  }
  return out;
}

/// Renders small PNG thumbnails for pixel layers by reading only their channel data.
/// Runs in a background isolate; returns layer index -> PNG bytes.
Future<Map<int, Uint8List>> renderLayerThumbnails(String path, List<LayerNode> flat, int depth, int mode) async {
  final result = <int, Uint8List>{};
  if (bytesPerSample(depth) == null || (mode != 1 && mode != 3 && mode != 4)) return result;
  final file = await File(path).open();
  try {
    final size = await file.length();
    for (final l in flat) {
      try {
        final png = _layerThumbnail(file, size, l, depth, mode);
        if (png != null) result[l.index] = png;
      } catch (_) {
        // A damaged layer only loses its own thumbnail.
      }
    }
  } finally {
    await file.close();
  }
  return result;
}

Uint8List? _layerThumbnail(RandomAccessFile file, int fileSize, LayerNode l, int depth, int mode) {
  final w = l.width, h = l.height;
  if (w <= 0 || h <= 0 || w * h > 60000000) return null;
  Uint8List? plane(int id) {
    final ch = l.channels.where((c) => c.id == id).firstOrNull;
    if (ch == null || ch.length < 2 || ch.offset + ch.length > fileSize) return null;
    file.setPositionSync(ch.offset);
    return decodeChannel(file.readSync(ch.length), 0, ch.length, w, h, depth);
  }

  final (tw, th) = fitSize(w, h, 256);
  final alpha = plane(-1);
  final color = <Uint8List>[];
  for (var id = 0; id < (mode == 1 ? 1 : mode); id++) {
    final p = plane(id);
    if (p == null) return null;
    color.add(boxSample(p, w, h, tw, th, alpha: alpha));
  }
  return encodePlanesPng(mode, color, alpha == null ? null : boxSample(alpha, w, h, tw, th), tw, th);
}
