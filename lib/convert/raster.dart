import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../core/resample.dart';

/// Interleaved pixels in a canonical layout shared by all readers and writers.
/// 16-bit samples are stored big-endian, so they can be written straight into
/// PNG, TIFF (big-endian) and PSD data.
class Raster {
  Raster({
    required this.width,
    required this.height,
    required this.bits,
    required this.channels,
    required this.data,
    this.icc,
    this.dpiX,
    this.dpiY,
  });

  final int width, height;
  final int bits; // 8 or 16
  final int channels; // 1 gray, 2 gray+alpha, 3 RGB, 4 RGBA
  final Uint8List data;
  Uint8List? icc;
  double? dpiX, dpiY;

  int get bytesPerSample => bits ~/ 8;
  bool get hasAlpha => channels == 2 || channels == 4;
  bool get isGray => channels <= 2;
  int get rowBytes => width * channels * bytesPerSample;

  /// Same pixels as RGB(A) (gray expanded), used by formats without a gray mode.
  Raster toRgb() {
    if (channels >= 3) return this;
    final nc = channels == 1 ? 3 : 4;
    final bps = bytesPerSample;
    final out = Uint8List(width * height * nc * bps);
    var o = 0;
    for (var i = 0; i < width * height; i++) {
      final s = i * channels * bps;
      for (var k = 0; k < 3; k++) {
        for (var b = 0; b < bps; b++) {
          out[o++] = data[s + b];
        }
      }
      if (channels == 2) {
        for (var b = 0; b < bps; b++) {
          out[o++] = data[s + bps + b];
        }
      }
    }
    return Raster(
        width: width,
        height: height,
        bits: bits,
        channels: nc,
        data: out,
        icc: iccSpace == 'GRAY' ? null : icc, // a gray profile is not valid for RGB pixels
        dpiX: dpiX,
        dpiY: dpiY);
  }

  /// Colour space the embedded profile is made for, such as 'RGB' or 'GRAY'.
  String? get iccSpace {
    final p = icc;
    return p == null || p.length < 20 ? null : String.fromCharCodes(p, 16, 20).trim();
  }

  /// Gray pixels stored as RGB back to real gray. Returns this if any pixel has colour.
  Raster toGrayIfPossible() {
    if (channels < 3) return this;
    final bps = bytesPerSample, nc = channels == 3 ? 1 : 2;
    final out = Uint8List(width * height * nc * bps);
    for (var i = 0; i < width * height; i++) {
      final s = i * channels * bps, o = i * nc * bps;
      for (var b = 0; b < bps; b++) {
        final v = data[s + b];
        if (data[s + bps + b] != v || data[s + 2 * bps + b] != v) return this;
        out[o + b] = v;
        if (nc == 2) out[o + bps + b] = data[s + 3 * bps + b];
      }
    }
    return Raster(
        width: width, height: height, bits: bits, channels: nc, data: out, icc: icc, dpiX: dpiX, dpiY: dpiY);
  }

  /// Drops the alpha channel.
  Raster withoutAlpha() {
    if (!hasAlpha) return this;
    final bps = bytesPerSample, nc = channels - 1;
    final out = Uint8List(width * height * nc * bps);
    for (var i = 0; i < width * height; i++) {
      out.setRange(i * nc * bps, (i + 1) * nc * bps, data, i * channels * bps);
    }
    return Raster(
        width: width, height: height, bits: bits, channels: nc, data: out, icc: icc, dpiX: dpiX, dpiY: dpiY);
  }

  /// Small 8-bit PNG for showing on screen.
  Uint8List previewPng(int maxEdge) {
    final (tw, th) = fitSize(width, height, maxEdge);
    final bps = bytesPerSample, stride = channels * bps;
    final aOff = (channels - 1) * bps;
    Uint8List plane(int c, {bool weighted = true}) => boxSample(data, width, height, tw, th,
        stride: stride,
        offset: c * bps,
        alpha: weighted && hasAlpha ? data : null,
        alphaStride: stride,
        alphaOffset: aOff);
    final color = [for (var c = 0; c < (isGray ? 1 : 3); c++) plane(c)];
    final alpha = hasAlpha ? plane(channels - 1, weighted: false) : null;
    final px = Uint8List(tw * th * 4);
    for (var i = 0; i < tw * th; i++) {
      px[i * 4] = color[0][i];
      px[i * 4 + 1] = color[isGray ? 0 : 1][i];
      px[i * 4 + 2] = color[isGray ? 0 : 2][i];
      px[i * 4 + 3] = alpha?[i] ?? 255;
    }
    return img.encodePng(img.Image.fromBytes(width: tw, height: th, bytes: px.buffer, numChannels: 4), level: 3);
  }

  img.Image toImage() {
    if (bits == 8) {
      return img.Image.fromBytes(
        width: width,
        height: height,
        bytes: Uint8List.fromList(data).buffer,
        numChannels: channels,
        format: img.Format.uint8,
      );
    }
    final u16 = Uint16List(width * height * channels);
    for (var i = 0; i < u16.length; i++) {
      u16[i] = (data[i * 2] << 8) | data[i * 2 + 1];
    }
    return img.Image.fromBytes(
      width: width,
      height: height,
      bytes: u16.buffer,
      numChannels: channels,
      format: img.Format.uint16,
    );
  }

  /// Converts anything the `image` package can decode to a [Raster].
  static Raster fromImage(img.Image src) {
    var image = src;
    final profile = src.iccProfile?.decompressed();
    if (image.hasPalette) {
      // Expand the palette to real colours.
      final alpha = image.palette!.numChannels == 4 || image.hasAlpha;
      final out = img.Image(width: image.width, height: image.height, numChannels: alpha ? 4 : 3);
      for (final p in image) {
        if (alpha) {
          out.setPixelRgba(p.x, p.y, p.r.toInt(), p.g.toInt(), p.b.toInt(), p.a.toInt());
        } else {
          out.setPixelRgb(p.x, p.y, p.r.toInt(), p.g.toInt(), p.b.toInt());
        }
      }
      image = out;
    }
    if (image.format != img.Format.uint8 && image.format != img.Format.uint16) {
      if (image.bitsPerChannel < 8) {
        // Scale exactly (white must stay 255); the package's own conversion is off for 2 bits.
        final max = (1 << image.bitsPerChannel) - 1;
        final nc = image.numChannels;
        final wide = Uint8List(image.width * image.height * nc);
        var o = 0;
        for (final p in image) {
          for (var c = 0; c < nc; c++) {
            wide[o++] = p[c].toInt() * 255 ~/ max;
          }
        }
        return Raster(
          width: image.width,
          height: image.height,
          bits: 8,
          channels: nc,
          data: wide,
          icc: profile,
        );
      } else {
        throw UnsupportedError('pixel format ${image.format}');
      }
    }
    final nc = image.numChannels;
    if (nc < 1 || nc > 4) throw UnsupportedError('channels $nc');
    Uint8List bytes;
    var bits = 8;
    if (image.format == img.Format.uint16) {
      bits = 16;
      final u16 = Uint16List.view(image.toUint8List().buffer, image.toUint8List().offsetInBytes,
          image.width * image.height * nc);
      bytes = Uint8List(u16.length * 2);
      for (var i = 0; i < u16.length; i++) {
        bytes[i * 2] = u16[i] >> 8;
        bytes[i * 2 + 1] = u16[i] & 0xFF;
      }
    } else {
      bytes = Uint8List.fromList(image.toUint8List());
    }
    return Raster(
      width: image.width,
      height: image.height,
      bits: bits,
      channels: nc,
      data: bytes,
      icc: profile,
    );
  }
}

/// Turns the picture upright according to an EXIF/TIFF orientation value (1-8). Lossless.
Raster applyOrientation(Raster r, int orientation) {
  if (orientation < 2 || orientation > 8) return r;
  final w = r.width, h = r.height;
  final swap = orientation >= 5;
  final nw = swap ? h : w, nh = swap ? w : h;
  final px = r.channels * r.bytesPerSample;
  final src = r.data, out = Uint8List(src.length);
  var o = 0;
  for (var y = 0; y < nh; y++) {
    for (var x = 0; x < nw; x++) {
      final (sx, sy) = switch (orientation) {
        2 => (w - 1 - x, y),
        3 => (w - 1 - x, h - 1 - y),
        4 => (x, h - 1 - y),
        5 => (y, x),
        6 => (y, h - 1 - x),
        7 => (w - 1 - y, h - 1 - x),
        _ => (w - 1 - y, x),
      };
      final s = (sy * w + sx) * px;
      for (var k = 0; k < px; k++) {
        out[o++] = src[s + k];
      }
    }
  }
  return Raster(
    width: nw,
    height: nh,
    bits: r.bits,
    channels: r.channels,
    data: out,
    icc: r.icc,
    dpiX: swap ? r.dpiY : r.dpiX,
    dpiY: swap ? r.dpiX : r.dpiY,
  );
}

/// True if both rasters show exactly the same picture. RGB under fully
/// transparent pixels is ignored because it is invisible.
bool pixelsEqual(Raster a, Raster b) {
  if (a.width != b.width || a.height != b.height || a.bits != b.bits) return false;
  final bps = a.bytesPerSample;
  final n = a.width * a.height;
  final maxV = (1 << a.bits) - 1;

  int rd(Uint8List d, int idx) => bps == 1 ? d[idx] : (d[idx * 2] << 8) | d[idx * 2 + 1];

  for (var i = 0; i < n; i++) {
    final ao = i * a.channels, bo = i * b.channels;
    final aa = a.channels == 2 ? rd(a.data, ao + 1) : (a.channels == 4 ? rd(a.data, ao + 3) : maxV);
    final ba = b.channels == 2 ? rd(b.data, bo + 1) : (b.channels == 4 ? rd(b.data, bo + 3) : maxV);
    if (aa != ba) return false;
    if (aa == 0) continue;
    final ar = rd(a.data, ao);
    final br = rd(b.data, bo);
    final ag = a.channels >= 3 ? rd(a.data, ao + 1) : ar;
    final ab = a.channels >= 3 ? rd(a.data, ao + 2) : ar;
    final bg = b.channels >= 3 ? rd(b.data, bo + 1) : br;
    final bb = b.channels >= 3 ? rd(b.data, bo + 2) : br;
    if (ar != br || ag != bg || ab != bb) return false;
  }
  return true;
}
