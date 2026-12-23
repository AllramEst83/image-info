import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'raster.dart';

class ConvertException implements Exception {
  ConvertException(this.code);
  /// too_many_colors, semi_alpha, depth, damaged, unsupported, no_composite, write_failed,
  /// verify_failed or failed.
  final String code;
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
  final rgb = r.toRgb();
  final image = rgb.toImage();
  if (rgb.icc != null) image.iccProfile = _icc(rgb);
  return img.WebPEncoder(lossless: true, exact: true).encode(image);
}

Uint8List encodeBmpBytes(Raster r) {
  if (r.bits != 8) throw ConvertException('depth');
  // Gray goes out as RGB: the image package's 8-bit gray palette path is unreliable.
  final out = Uint8List.fromList(img.BmpEncoder().encode(r.toRgb().toImage()));
  // Resolution in pixels per metre. The package always writes 300 DPI, so replace it;
  // 0 means "not known".
  final dx = r.dpiX ?? r.dpiY ?? 0, dy = r.dpiY ?? r.dpiX ?? 0;
  ByteData.sublistView(out)
    ..setInt32(38, (dx / 0.0254).round(), Endian.little)
    ..setInt32(42, (dy / 0.0254).round(), Endian.little);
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
        if (colors.length >= 256) throw ConvertException('too_many_colors');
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

/// Collects PackBits rows in one buffer; separate objects per run would need many times
/// the memory of the picture itself.
class PackBitsWriter {
  PackBitsWriter(int expected) : _buf = Uint8List(expected < 1024 ? 1024 : expected);
  Uint8List _buf;
  int length = 0;

  Uint8List get bytes => Uint8List.sublistView(_buf, 0, length);

  /// Appends [row] and returns its packed size.
  int add(Uint8List row) {
    final n = row.length;
    final worst = length + n + n ~/ 128 + 2;
    if (worst > _buf.length) {
      _buf = Uint8List(worst + _buf.length ~/ 2)..setRange(0, length, _buf);
    }
    final out = _buf;
    final start = length;
    var o = length, i = 0;
    while (i < n) {
      var run = 1;
      while (i + run < n && run < 128 && row[i + run] == row[i]) {
        run++;
      }
      // A pair costs as much packed as plain, so only longer runs are worth packing. This
      // also keeps the output within the worst case above.
      if (run >= 3) {
        out[o++] = 257 - run;
        out[o++] = row[i];
        i += run;
      } else {
        var j = i + 1;
        while (j < n && j - i < 128 && !(j + 2 < n && row[j] == row[j + 1] && row[j] == row[j + 2])) {
          j++;
        }
        out[o++] = j - i - 1;
        out.setRange(o, o + j - i, row, i);
        o += j - i;
        i = j;
      }
    }
    length = o;
    return o - start;
  }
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

  if (body.length.isOdd) body.addByte(0); // offsets must be even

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
Uint8List encodePsdBytes(Raster r) {
  if (r.width > 30000 || r.height > 30000) throw ConvertException('unsupported');
  final bps = r.bytesPerSample;
  final nc = r.channels;
  final colors = r.isGray ? 1 : 3;
  final alpha = r.hasAlpha;
  final w = r.width, h = r.height;

  // Planar channel data, packed per row. The layer and the merged image share it.
  final count = colors + (alpha ? 1 : 0);
  final rowLens = <Uint8List>[]; // big-endian 16-bit sizes, as stored in the file
  final packed = <Uint8List>[];
  final row = Uint8List(w * bps);
  for (var c = 0; c < count; c++) {
    final writer = PackBitsWriter(w * h * bps ~/ 2);
    final lens = ByteData(h * 2);
    for (var y = 0; y < h; y++) {
      var s = (y * w * nc + c) * bps;
      for (var x = 0; x < w; x++, s += nc * bps) {
        row[x * bps] = r.data[s];
        if (bps == 2) row[x * bps + 1] = r.data[s + 1];
      }
      lens.setUint16(y * 2, writer.add(row));
    }
    rowLens.add(lens.buffer.asUint8List());
    packed.add(writer.bytes);
  }

  final head = _Be();
  head.str('8BPS');
  head.u16(1);
  head.raw(Uint8List(6));
  head.u16(count);
  head.u32(h);
  head.u32(w);
  head.u16(r.bits);
  head.u16(r.isGray ? 1 : 3);
  head.u32(0); // colour mode data

  // Image resources
  final res = _Be();
  void resource(int id, Uint8List data) {
    res.str('8BIM');
    res.u16(id);
    res.u16(0); // empty name
    res.u32(data.length);
    res.raw(data);
    if (data.length.isOdd) res.raw(const [0]);
  }

  final dx = r.dpiX ?? r.dpiY, dy = r.dpiY ?? r.dpiX;
  if (dx != null) {
    final d = _Be();
    for (final v in [dx, dy!]) {
      d.u32((v * 65536).round());
      d.u16(1); // shown as pixels per inch
      d.u16(2); // size shown in cm
    }
    resource(0x03ED, d.take());
  }
  if (r.icc != null) resource(0x040F, r.icc!);
  const app = 'Image Info';
  final version = _Be()
    ..u32(1)
    ..raw(const [1]); // has a real merged image
  for (var i = 0; i < 2; i++) {
    version.u32(app.length);
    app.codeUnits.forEach(version.u16);
  }
  version.u32(1);
  resource(0x0421, version.take());
  final resBytes = res.take();
  head.u32(resBytes.length);
  head.raw(resBytes);

  // Layer record
  final rec = _Be();
  rec.u16(alpha ? 0xFFFF : 1); // -1 = one layer, and the merged image has transparency
  rec.u32(0);
  rec.u32(0);
  rec.u32(h);
  rec.u32(w);
  rec.u16(count);
  var pixelBytes = 0;
  for (var i = 0; i < count; i++) {
    final len = 2 + h * 2 + packed[i].length;
    pixelBytes += len;
    rec.u16(i < colors ? i : 0xFFFF); // -1 = transparency
    rec.u32(len);
  }
  rec.str('8BIMnorm');
  rec.raw(const [255, 0, 0, 0]);
  const name = 'Layer 1'; // 1 length byte + 7 characters = already a multiple of 4
  rec.u32(4 + 4 + 1 + name.length);
  rec.u32(0); // no mask
  rec.u32(0); // no blending ranges
  rec.raw(const [name.length]);
  rec.str(name);
  final recBytes = rec.take();

  final infoLen = recBytes.length + pixelBytes;
  final wide = bps == 2;
  final pad = wide ? (4 - infoLen % 4) % 4 : infoLen % 2;
  if (wide) {
    // 16-bit layers live in a tagged block after an empty normal layer section.
    head.u32(4 + 4 + 12 + infoLen + pad);
    head.u32(0);
    head.u32(0); // global mask
    head.str('8BIMLr16');
    head.u32(infoLen + pad);
  } else {
    head.u32(4 + infoLen + pad + 4);
    head.u32(infoLen + pad);
  }
  head.raw(recBytes);
  final headBytes = head.take();

  final tail = pad + (wide ? 0 : 4);
  final total = headBytes.length + pixelBytes + tail + 2 + count * h * 2 + packed.fold<int>(0, (a, p) => a + p.length);
  final out = Uint8List(total);
  var o = 0;
  void put(List<int> v) {
    out.setRange(o, o + v.length, v);
    o += v.length;
  }

  put(headBytes);
  for (var i = 0; i < count; i++) {
    put(const [0, 1]); // RLE
    put(rowLens[i]);
    put(packed[i]);
  }
  o += tail; // padding, and for 8-bit files the empty global mask
  put(const [0, 1]);
  rowLens.forEach(put);
  packed.forEach(put);
  return out;
}

/// Small big-endian byte builder.
class _Be {
  final _b = BytesBuilder();
  void u16(int v) => _b.add([(v >> 8) & 0xFF, v & 0xFF]);
  void u32(int v) => _b.add([(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF]);
  void str(String s) => _b.add(s.codeUnits);
  void raw(List<int> v) => _b.add(v);
  Uint8List take() => _b.takeBytes();
}
