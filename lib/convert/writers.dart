import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'raster.dart';

class ConvertException implements Exception {
  ConvertException(this.code);
  final String code; // 'too_many_colors' | 'semi_alpha' | 'depth' | 'failed'
  @override
  String toString() => 'ConvertException($code)';
}

img.IccProfile? _icc(Raster r) => r.icc == null ? null : img.IccProfile('icc', img.IccProfileCompression.none, r.icc!);

Uint8List encodePngBytes(Raster r) {
  final image = r.toImage();
  if (r.icc != null) image.iccProfile = _icc(r);
  final dx = r.dpiX ?? r.dpiY, dy = r.dpiY ?? r.dpiX;
  final enc = img.PngEncoder(
    level: 6,
    pixelDimensions: dx == null ? null : img.PngPhysicalPixelDimensions.dpi(dx.round(), dy!.round()),
  );
  return enc.encode(image);
}

Uint8List encodeWebpBytes(Raster r) {
  if (r.bits != 8) throw ConvertException('depth');
  final image = r.toRgb().toImage();
  if (r.icc != null) image.iccProfile = _icc(r);
  return img.WebPEncoder(lossless: true, exact: true).encode(image);
}

Uint8List encodeBmpBytes(Raster r) {
  if (r.bits != 8) throw ConvertException('depth');
  // Gray goes out as RGB: the image package's 8-bit gray palette path is unreliable.
  final out = Uint8List.fromList(img.BmpEncoder().encode(r.toRgb().toImage()));
  // Resolution: pixels per metre at offsets 38 / 42 of a BITMAPINFOHEADER.
  if (out.length > 46 && out[14] == 40 && (r.dpiX != null || r.dpiY != null)) {
    final d = ByteData.sublistView(out);
    d.setInt32(38, ((r.dpiX ?? r.dpiY!) / 0.0254).round(), Endian.little);
    d.setInt32(42, ((r.dpiY ?? r.dpiX!) / 0.0254).round(), Endian.little);
  }
  return out;
}

/// GIF is only lossless for images that already fit in a 256-colour palette.
Uint8List encodeGifBytes(Raster r) {
  if (r.bits != 8) throw ConvertException('depth');
  final n = r.width * r.height;
  final nc = r.channels;
  final index = <int, int>{}; // packed rgb -> palette slot
  final colors = <int>[];
  var transparentSlot = -1;
  final pixels = Uint8List(n);
  for (var i = 0; i < n; i++) {
    final o = i * nc;
    final a = nc == 2 ? r.data[o + 1] : (nc == 4 ? r.data[o + 3] : 255);
    if (a != 255 && a != 0) throw ConvertException('semi_alpha');
    if (a == 0) {
      if (transparentSlot < 0) {
        transparentSlot = colors.length;
        colors.add(0);
      }
      pixels[i] = transparentSlot;
      continue;
    }
    final rr = r.data[o];
    final gg = nc >= 3 ? r.data[o + 1] : rr;
    final bb = nc >= 3 ? r.data[o + 2] : rr;
    final key = (rr << 16) | (gg << 8) | bb;
    var slot = index[key];
    if (slot == null) {
      slot = colors.length;
      if (slot >= 256) throw ConvertException('too_many_colors');
      index[key] = slot;
      colors.add(key);
    }
    pixels[i] = slot;
  }
  final palette = img.PaletteUint8(colors.length, 4);
  for (var i = 0; i < colors.length; i++) {
    final c = colors[i];
    final isT = i == transparentSlot;
    palette.setRgba(i, isT ? 0 : (c >> 16) & 0xFF, isT ? 0 : (c >> 8) & 0xFF, isT ? 0 : c & 0xFF, isT ? 0 : 255);
  }
  final image = img.Image.fromBytes(
    width: r.width,
    height: r.height,
    bytes: pixels.buffer,
    numChannels: 1,
    format: img.Format.uint8,
    palette: palette,
  );
  return img.GifEncoder().encode(image);
}

// ---------------------------------------------------------------- PackBits

Uint8List packBits(Uint8List row) {
  final out = BytesBuilder(copy: false);
  var i = 0;
  final n = row.length;
  while (i < n) {
    var run = 1;
    while (i + run < n && run < 128 && row[i + run] == row[i]) {
      run++;
    }
    if (run >= 2) {
      out.addByte(257 - run);
      out.addByte(row[i]);
      i += run;
    } else {
      var j = i;
      while (j < n && j - i < 128 && !(j + 1 < n && row[j] == row[j + 1])) {
        j++;
      }
      if (j == i) j = i + 1;
      out.addByte(j - i - 1);
      out.add(Uint8List.sublistView(row, i, j));
      i = j;
    }
  }
  return out.takeBytes();
}

// -------------------------------------------------------------------- TIFF

/// Little-endian baseline TIFF with Adobe Deflate strips, 8/16-bit gray/RGB(+alpha).
/// Keeps resolution and the ICC profile.
Uint8List encodeTiffBytes(Raster r) {
  const e = Endian.little;
  final nc = r.channels;
  final bps = r.bytesPerSample;
  final rowBytes = r.rowBytes;
  final rowsPerStrip = ((1 << 20) ~/ rowBytes).clamp(1, r.height);
  final stripCount = (r.height + rowsPerStrip - 1) ~/ rowsPerStrip;

  final body = BytesBuilder(copy: false);
  final stripOffsets = <int>[];
  final stripSizes = <int>[];
  body.add(Uint8List(8)); // header placeholder
  final codec = ZLibCodec(level: 6);
  for (var s = 0; s < stripCount; s++) {
    final y0 = s * rowsPerStrip;
    final y1 = (y0 + rowsPerStrip > r.height) ? r.height : y0 + rowsPerStrip;
    var strip = Uint8List.sublistView(r.data, y0 * rowBytes, y1 * rowBytes);
    if (bps == 2) {
      // Raster samples are big-endian; this file is little-endian.
      final sw = Uint8List(strip.length);
      for (var i = 0; i < strip.length; i += 2) {
        sw[i] = strip[i + 1];
        sw[i + 1] = strip[i];
      }
      strip = sw;
    }
    final comp = Uint8List.fromList(codec.encode(strip));
    stripOffsets.add(body.length);
    stripSizes.add(comp.length);
    body.add(comp);
  }

  // Values that don't fit the 4-byte slot go after the image data.
  final extra = BytesBuilder(copy: false);
  int extraPos() => body.length + extra.length;
  Uint8List slot(Uint8List raw) => Uint8List(4)..setRange(0, raw.length, raw);
  Uint8List offsetSlot(Uint8List data) {
    if (extra.length.isOdd) extra.addByte(0);
    final off = extraPos();
    extra.add(data);
    return slot((ByteData(4)..setUint32(0, off, e)).buffer.asUint8List());
  }

  Uint8List shorts(List<int> v) {
    final b = ByteData(v.length * 2);
    for (var i = 0; i < v.length; i++) {
      b.setUint16(i * 2, v[i], e);
    }
    final raw = b.buffer.asUint8List();
    return raw.length <= 4 ? slot(raw) : offsetSlot(raw);
  }

  Uint8List longs(List<int> v) {
    final b = ByteData(v.length * 4);
    for (var i = 0; i < v.length; i++) {
      b.setUint32(i * 4, v[i], e);
    }
    final raw = b.buffer.asUint8List();
    return raw.length <= 4 ? slot(raw) : offsetSlot(raw);
  }

  Uint8List rational(double v) => offsetSlot((ByteData(8)
        ..setUint32(0, (v * 100).round(), e)
        ..setUint32(4, 100, e))
      .buffer
      .asUint8List());

  // tag, type, count, 4-byte value slot
  final entries = <(int, int, int, Uint8List)>[
    (256, 4, 1, longs([r.width])),
    (257, 4, 1, longs([r.height])),
    (258, 3, nc, shorts(List.filled(nc, r.bits))),
    (259, 3, 1, shorts([8])), // Adobe Deflate
    (262, 3, 1, shorts([r.isGray ? 1 : 2])),
    (273, 4, stripCount, longs(stripOffsets)),
    (277, 3, 1, shorts([nc])),
    (278, 4, 1, longs([rowsPerStrip])),
    (279, 4, stripCount, longs(stripSizes)),
    (284, 3, 1, shorts([1])),
  ];
  final dx = r.dpiX ?? r.dpiY, dy = r.dpiY ?? r.dpiX;
  if (dx != null) {
    entries.add((282, 5, 1, rational(dx)));
    entries.add((283, 5, 1, rational(dy!)));
    entries.add((296, 3, 1, shorts([2])));
  }
  if (r.hasAlpha) entries.add((338, 3, 1, shorts([2]))); // unassociated alpha
  if (r.icc != null) {
    entries.add((34675, 7, r.icc!.length, r.icc!.length <= 4 ? slot(r.icc!) : offsetSlot(r.icc!)));
  }
  entries.sort((a, b) => a.$1.compareTo(b.$1));

  if (extra.length.isOdd) extra.addByte(0);
  final ifdOffset = body.length + extra.length;
  final ifd = ByteData(2 + entries.length * 12 + 4);
  ifd.setUint16(0, entries.length, e);
  for (var i = 0; i < entries.length; i++) {
    final t = entries[i];
    final o = 2 + i * 12;
    ifd.setUint16(o, t.$1, e);
    ifd.setUint16(o + 2, t.$2, e);
    ifd.setUint32(o + 4, t.$3, e);
    for (var k = 0; k < 4; k++) {
      ifd.setUint8(o + 8 + k, t.$4[k]);
    }
  }
  final out = BytesBuilder(copy: false)
    ..add(body.takeBytes())
    ..add(extra.takeBytes())
    ..add(ifd.buffer.asUint8List());
  final bytes = out.takeBytes();
  bytes[0] = 0x49;
  bytes[1] = 0x49;
  ByteData.sublistView(bytes)
    ..setUint16(2, 42, e)
    ..setUint32(4, ifdOffset, e);
  return bytes;
}

// --------------------------------------------------------------------- PSD

/// Flat PSD with one pixel layer ("Layer 1") plus the merged image, RLE compressed.
/// Opens in Photoshop, Krita and Infinite Painter as a one-layer document.
Uint8List encodePsdBytes(Raster r) {
  if (r.width > 30000 || r.height > 30000) throw ConvertException('failed');
  final bps = r.bytesPerSample;
  final nc = r.channels;
  final gray = r.isGray;
  final colors = gray ? 1 : 3;
  final alpha = r.hasAlpha;
  final w = r.width, h = r.height;

  // Planar channel data, RLE-encoded per row.
  final planes = <int>[for (var c = 0; c < colors; c++) c, if (alpha) colors];
  final rowLens = <List<int>>[];
  final rowData = <List<Uint8List>>[];
  for (final c in planes) {
    final lens = <int>[];
    final rows = <Uint8List>[];
    final row = Uint8List(w * bps);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final s = ((y * w + x) * nc + c) * bps;
        row[x * bps] = r.data[s];
        if (bps == 2) row[x * bps + 1] = r.data[s + 1];
      }
      final p = packBits(row);
      lens.add(p.length);
      rows.add(p);
    }
    rowLens.add(lens);
    rowData.add(rows);
  }

  final out = BytesBuilder(copy: false);
  void u16(int v) => out.add([(v >> 8) & 0xFF, v & 0xFF]);
  void u32(int v) => out.add([(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF]);
  void str(String s) => out.add(s.codeUnits);

  // Header
  str('8BPS');
  u16(1);
  out.add(Uint8List(6));
  u16(planes.length);
  u32(h);
  u32(w);
  u16(r.bits);
  u16(gray ? 1 : 3);
  u32(0); // colour mode data

  // Image resources: resolution + ICC
  final res = BytesBuilder(copy: false);
  void resBlock(int id, Uint8List data) {
    res.add('8BIM'.codeUnits);
    res.add([(id >> 8) & 0xFF, id & 0xFF, 0, 0]);
    final l = data.length;
    res.add([(l >> 24) & 0xFF, (l >> 16) & 0xFF, (l >> 8) & 0xFF, l & 0xFF]);
    res.add(data);
    if (l.isOdd) res.addByte(0);
  }

  final dx = r.dpiX ?? r.dpiY, dy = r.dpiY ?? r.dpiX;
  if (dx != null) {
    final d = ByteData(16)
      ..setUint32(0, (dx * 65536).round())
      ..setUint16(4, 1)
      ..setUint16(6, 2)
      ..setUint32(8, (dy! * 65536).round())
      ..setUint16(12, 1)
      ..setUint16(14, 2);
    resBlock(0x03ED, d.buffer.asUint8List());
  }
  if (r.icc != null) resBlock(0x040F, r.icc!);
  final resBytes = res.takeBytes();
  u32(resBytes.length);
  out.add(resBytes);

  // Layer & mask info
  final rec = BytesBuilder(copy: false);
  void r16(int v) => rec.add([(v >> 8) & 0xFF, v & 0xFF]);
  void r32(int v) => rec.add([(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF]);
  r32(0);
  r32(0);
  r32(h);
  r32(w);
  r16(planes.length);
  final chanIds = [for (var c = 0; c < colors; c++) c, if (alpha) -1];
  for (var i = 0; i < planes.length; i++) {
    r16(chanIds[i] & 0xFFFF);
    r32(2 + h * 2 + rowLens[i].fold<int>(0, (a, b) => a + b));
  }
  rec.add('8BIM'.codeUnits);
  rec.add('norm'.codeUnits);
  rec.add([255, 0, 0, 0]);
  const name = 'Layer 1';
  final nameBytes = [name.length, ...name.codeUnits];
  while (nameBytes.length % 4 != 0) {
    nameBytes.add(0);
  }
  r32(4 + 4 + nameBytes.length); // extra data length: mask len + blend ranges len + name
  r32(0);
  r32(0);
  rec.add(nameBytes);
  for (var i = 0; i < planes.length; i++) {
    r16(1);
    for (final l in rowLens[i]) {
      r16(l);
    }
    for (final row in rowData[i]) {
      rec.add(row);
    }
  }
  var recBytes = rec.takeBytes();
  final layerCount = alpha ? -1 : 1;
  final liBody = BytesBuilder(copy: false)
    ..add([(layerCount >> 8) & 0xFF, layerCount & 0xFF])
    ..add(recBytes);
  var li = liBody.takeBytes();
  if (li.length.isOdd) li = Uint8List.fromList([...li, 0]);
  u32(4 + li.length + 4); // layer & mask section
  u32(li.length);
  out.add(li);
  u32(0); // global layer mask info

  // Merged image data (RLE): all row counts first, then data.
  u16(1);
  for (final lens in rowLens) {
    for (final l in lens) {
      u16(l);
    }
  }
  for (final rows in rowData) {
    for (final row in rows) {
      out.add(row);
    }
  }
  return out.takeBytes();
}
