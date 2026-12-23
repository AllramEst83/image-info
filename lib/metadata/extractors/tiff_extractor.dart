import 'dart:convert';
import 'dart:typed_data';

import '../../convert/tiff_reader.dart';
import '../../core/byte_reader.dart';
import '../model.dart';
import 'exif_extractor.dart';
import 'icc_extractor.dart';
import 'xmp_extractor.dart';

const _compression = {
  1: 'None',
  2: 'CCITT RLE',
  3: 'CCITT Group 3',
  4: 'CCITT Group 4',
  5: 'LZW',
  6: 'JPEG (old)',
  7: 'JPEG',
  8: 'Deflate',
  32773: 'PackBits',
  32946: 'Deflate',
  34712: 'JPEG 2000',
  50000: 'Zstandard',
  50001: 'WebP',
};

const _photometric = {
  0: 'Grayscale (white is zero)',
  1: 'Grayscale',
  2: 'RGB',
  3: 'Palette',
  4: 'Transparency mask',
  5: 'CMYK',
  6: 'YCbCr',
  8: 'CIE L*a*b*',
  9: 'ICC L*a*b*',
};

class _Entry {
  _Entry(this.tag, this.type, this.count, this.valueOffsetPos);
  final int tag, type, count, valueOffsetPos;
}

Future<Extraction> extractTiff(Uint8List b, [Extraction? into]) async {
  final out = into ?? Extraction();
  final image = out.group(GroupId.image);
  final r = ByteReader(b, endian: b[0] == 0x49 ? Endian.little : Endian.big);
  r.pos = 4;
  var ifd = r.u32();
  final pages = <String>[];
  var pageCount = 0, realPages = 0, orientation = 1;
  final seen = <int>{};

  const typeSize = {1: 1, 2: 1, 3: 2, 4: 4, 5: 8, 6: 1, 7: 1, 8: 2, 9: 4, 10: 8, 11: 4, 12: 8};

  List<num> numbers(_Entry e) {
    final size = (typeSize[e.type] ?? 1) * e.count;
    final at = size <= 4 ? e.valueOffsetPos : (r..pos = e.valueOffsetPos).u32();
    if (at + size > b.length || e.count > 100000) return const [];
    final c = ByteReader(b, endian: r.endian, offset: at);
    return [
      for (var i = 0; i < e.count; i++)
        switch (e.type) {
          1 || 7 => c.u8(),
          6 => c.i8(),
          3 => c.u16(),
          8 => c.i16(),
          4 => c.u32(),
          9 => c.i32(),
          5 => () {
              final n = c.u32();
              final d = c.u32();
              return d == 0 ? 0.0 : n / d;
            }(),
          10 => () {
              final n = c.i32();
              final d = c.i32();
              return d == 0 ? 0.0 : n / d;
            }(),
          11 => c.data.getFloat32((c..pos += 4).pos - 4, c.endian),
          12 => c.f64(),
          _ => 0,
        }
    ];
  }

  Uint8List? raw(_Entry e) {
    final size = (typeSize[e.type] ?? 1) * e.count;
    final at = size <= 4 ? e.valueOffsetPos : (r..pos = e.valueOffsetPos).u32();
    if (at + size > b.length) return null;
    return Uint8List.sublistView(b, at, at + size);
  }

  while (ifd != 0 && ifd + 2 <= b.length && seen.add(ifd) && pageCount < 1000) {
    r.pos = ifd;
    final n = r.u16();
    final entries = <int, _Entry>{};
    for (var i = 0; i < n && r.remaining >= 12; i++) {
      final tag = r.u16();
      final type = r.u16();
      final count = r.u32();
      entries[tag] = _Entry(tag, type, count, r.pos);
      r.skip(4);
    }
    final next = r.remaining >= 4 ? r.u32() : 0;

    num? one(int tag) {
      final e = entries[tag];
      if (e == null) return null;
      final v = numbers(e);
      return v.isEmpty ? null : v.first;
    }

    final w = one(256)?.toInt();
    final h = one(257)?.toInt();
    final comp = one(259)?.toInt();
    // Small copies and masks belong to a page; they are not pages of their own.
    final kind = one(254)?.toInt() ?? 0;
    final isThumbnailPage = kind & 1 == 1;
    if (pageCount == 0 || kind & 5 == 0) realPages++;
    if (pageCount < 40) {
      pages.add('${w ?? '?'} × ${h ?? '?'} px · ${_compression[comp] ?? comp ?? '?'}${isThumbnailPage ? ' · reduced-resolution' : ''}');
    }

    if (pageCount == 0) {
      out.width = w;
      out.height = h;
      final bits = entries[258] == null ? <num>[] : numbers(entries[258]!);
      final spp = one(277)?.toInt() ?? 1;
      final photo = one(262)?.toInt();
      final extra = entries[338] == null ? <num>[] : numbers(entries[338]!);
      orientation = one(274)?.toInt() ?? 1;
      final sf = one(339)?.toInt() ?? 1;
      out.bitDepth = bits.isEmpty ? 1 : bits.reduce((a, b) => a > b ? a : b).toInt();
      out.hasAlpha = extra.any((v) => v == 1 || v == 2);
      out.colorModel = switch (photo) {
        0 || 1 => ColorModel.gray,
        2 || 3 || 6 => ColorModel.rgb,
        5 => ColorModel.cmyk,
        _ => ColorModel.other,
      };
      if (sf == 3) out.bitDepth = 32; // floating point: not convertible
      try {
        final layout = TiffLayout.parse(b);
        out.unusedChannels = layout.hasUnusedSamples;
        out.hasAlpha = layout.alphaSample != null;
      } on TiffReadException {
        out.unsupportedVariant = true;
      }
      image.add('bit_depth', bits.isEmpty ? '1' : bits.toSet().length == 1 ? '${bits.first}' : bits.join('+'));
      image.add('channels', '$spp');
      image.add('color_mode', _photometric[photo] ?? photo);
      image.add('alpha', out.hasAlpha ? 'true' : 'false', kind: EntryKind.bool);
      image.add('compression', _compression[comp] ?? comp);
      image.add('sample_format', switch (sf) { 1 => 'Unsigned integer', 2 => 'Signed integer', 3 => 'Floating point', _ => null });
      image.add('planar', one(284) == 2 ? 'Separate planes' : 'Chunky');
      image.add('layout', entries.containsKey(322) ? 'Tiled' : 'Strips');
      final pred = one(317)?.toInt();
      if (pred != null && pred > 1) image.add('predictor', pred == 2 ? 'Horizontal differencing' : 'Floating point');

      final xr = one(282);
      final yr = one(283);
      final unit = one(296)?.toInt() ?? 2;
      double? conv(num? v) => v == null || v <= 0 ? null : (unit == 3 ? v * 2.54 : unit == 2 ? v.toDouble() : null);
      out.dpiX = conv(xr);
      out.dpiY = conv(yr);

      final au = out.group(GroupId.authoring);
      String? str(int tag) {
        final e = entries[tag];
        if (e == null) return null;
        final d = raw(e);
        return d == null ? null : latin1.decode(d, allowInvalid: true).replaceAll('\u0000', '').trim();
      }

      au.add('software', str(305));
      au.add('creator', str(315));
      au.add('copyright', str(33432));
      au.add('description', str(270));
      if (entries[700] != null) {
        final d = raw(entries[700]!);
        if (d != null) extractXmp(utf8.decode(d, allowMalformed: true), out);
      }
      if (entries[34675] != null) {
        final d = raw(entries[34675]!);
        if (d != null) extractIcc(d, out);
      }
    }
    pageCount++;
    ifd = next;
  }

  if (pageCount > 1) {
    out.frames = realPages;
    image.add('pages', '$pageCount');
    final a = out.group(GroupId.animation);
    for (var i = 0; i < pages.length; i++) {
      a.entries.add(MetadataEntry('page', pages[i], label: 'Page ${i + 1}'));
    }
  }
  await extractExif(b, out);
  out.orientation = orientation >= 1 && orientation <= 8 ? orientation : 1;
  return out;
}
