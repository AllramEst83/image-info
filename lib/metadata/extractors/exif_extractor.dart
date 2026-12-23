import 'dart:typed_data';

import 'package:exif/exif.dart';

import '../model.dart';

double? _num(dynamic v) {
  if (v is num) return v.toDouble();
  try {
    final n = (v as dynamic).numerator as int;
    final d = (v as dynamic).denominator as int;
    return d == 0 ? null : n / d;
  } catch (_) {
    return null;
  }
}

List<double> _nums(IfdTag? t) {
  if (t == null) return const [];
  return t.values.toList().map(_num).whereType<double>().toList();
}

String? _iso(String? exifDate) {
  if (exifDate == null) return null;
  final m = RegExp(r'^(\d{4}):(\d{2}):(\d{2})[ T](\d{2}):(\d{2}):(\d{2})').firstMatch(exifDate);
  if (m == null) return null;
  return '${m[1]}-${m[2]}-${m[3]}T${m[4]}:${m[5]}:${m[6]}';
}

String _trimNum(double v, [int digits = 1]) {
  final s = v.toStringAsFixed(digits);
  return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
}

/// Finds the TIFF-structured block after an "Exif\0\0" marker, or null.
Uint8List? stripExifHeader(Uint8List b) {
  if (b.length < 14 || b[0] != 0x45 || b[1] != 0x78 || b[2] != 0x69 || b[3] != 0x66) return null;
  return Uint8List.sublistView(b, 6);
}

/// The exif package follows the chain of directories without checking for loops, which would
/// hang the app. Returns the bytes, with the link that closes a loop removed.
Uint8List? _withoutLoops(Uint8List b) {
  if (b.length < 8) return null;
  final le = b[0] == 0x49 && b[1] == 0x49 && b[2] == 0x2A && b[3] == 0;
  final be = b[0] == 0x4D && b[1] == 0x4D && b[2] == 0 && b[3] == 0x2A;
  if (!le && !be) return null;
  final e = le ? Endian.little : Endian.big;
  final d = ByteData.sublistView(b);
  final seen = <int>{};
  var ifd = d.getUint32(4, e);
  while (ifd != 0 && ifd + 2 <= b.length) {
    seen.add(ifd);
    final link = ifd + 2 + d.getUint16(ifd, e) * 12;
    if (link + 4 > b.length) break;
    ifd = d.getUint32(link, e);
    if (seen.contains(ifd) || seen.length > 1000) {
      final copy = Uint8List.fromList(b);
      ByteData.sublistView(copy).setUint32(link, 0);
      return copy;
    }
  }
  return b;
}

/// Reads EXIF/GPS from a TIFF file or a TIFF-structured EXIF block. Other containers must
/// locate that block themselves.
Future<void> extractExif(Uint8List block, Extraction out) async {
  final bytes = _withoutLoops(block);
  if (bytes == null) return;
  Map<String, IfdTag> tags;
  try {
    tags = await readExifFromBytes(bytes, truncateTags: false);
  } catch (_) {
    return;
  }
  if (tags.isEmpty) return;

  String? s(String k) {
    final v = tags[k]?.printable.trim();
    return (v == null || v.isEmpty) ? null : v;
  }

  final cam = out.group(GroupId.camera);
  cam.add('make', s('Image Make'));
  cam.add('model', s('Image Model'));
  cam.add('lens', s('EXIF LensModel'));
  cam.add('lens_make', s('EXIF LensMake'));

  final exp = _nums(tags['EXIF ExposureTime']);
  if (exp.isNotEmpty && exp.first > 0) {
    final e = exp.first;
    final n = (1 / e).round();
    // 0.8 s is not "1/1 s": use a fraction only when it is close to the real value.
    final fraction = e < 1 && n > 1 && (1 / n - e).abs() / e < 0.04;
    cam.add('exposure', fraction ? '1/$n s' : '${_trimNum(e, 2)} s');
  }
  final f = _nums(tags['EXIF FNumber']);
  if (f.isNotEmpty) cam.add('aperture', 'f/${_trimNum(f.first)}');
  cam.add('iso', s('EXIF ISOSpeedRatings'));
  final fl = _nums(tags['EXIF FocalLength']);
  if (fl.isNotEmpty) cam.add('focal_length', '${_trimNum(fl.first)} mm');
  final fl35 = s('EXIF FocalLengthIn35mmFilm');
  if (fl35 != null) cam.add('focal_length_35', '$fl35 mm');
  final bias = _nums(tags['EXIF ExposureBiasValue']);
  if (bias.isNotEmpty) cam.add('exposure_bias', '${bias.first >= 0 ? '+' : ''}${_trimNum(bias.first, 2)} EV');
  cam.add('flash', s('EXIF Flash'));
  cam.add('metering', s('EXIF MeteringMode'));
  cam.add('exposure_program', s('EXIF ExposureProgram'));
  cam.add('white_balance', s('EXIF WhiteBalance'));
  cam.add('date_taken', _iso(s('EXIF DateTimeOriginal')), kind: EntryKind.dateTime);

  final au = out.group(GroupId.authoring);
  au.add('software', s('Image Software'));
  au.add('creator', s('Image Artist'));
  au.add('copyright', s('Image Copyright'));
  au.add('description', s('Image ImageDescription'));
  au.add('modified', _iso(s('Image DateTime')), kind: EntryKind.dateTime);

  out.group(GroupId.image).add('orientation', s('Image Orientation'));
  final turned = _nums(tags['Image Orientation']);
  if (turned.isNotEmpty && turned.first >= 1 && turned.first <= 8) out.orientation = turned.first.toInt();

  final cs = s('EXIF ColorSpace');
  if (cs != null) out.group(GroupId.color).add('color_space', cs);

  final xr = _nums(tags['Image XResolution']);
  final yr = _nums(tags['Image YResolution']);
  final units = _nums(tags['Image ResolutionUnit']);
  final unit = units.isEmpty ? 2 : units.first; // inches unless stated otherwise
  double? conv(List<double> r) {
    if (r.isEmpty || r.first <= 0) return null;
    return unit == 3 ? r.first * 2.54 : (unit == 2 ? r.first : null);
  }

  out.dpiX ??= conv(xr);
  out.dpiY ??= conv(yr);

  // GPS
  double? coord(String key, String refKey) {
    final v = _nums(tags[key]);
    if (v.length < 3) return null;
    var d = v[0] + v[1] / 60 + v[2] / 3600;
    final ref = s(refKey);
    if (ref == 'S' || ref == 'W') d = -d;
    return d;
  }

  final lat = coord('GPS GPSLatitude', 'GPS GPSLatitudeRef');
  final lon = coord('GPS GPSLongitude', 'GPS GPSLongitudeRef');
  if (lat != null && lon != null) {
    final loc = out.group(GroupId.location);
    loc.add('coordinates', '${lat.toStringAsFixed(6)}, ${lon.toStringAsFixed(6)}');
    final alt = _nums(tags['GPS GPSAltitude']);
    final below = _nums(tags['GPS GPSAltitudeRef']);
    if (alt.isNotEmpty) {
      loc.add('altitude', '${below.isNotEmpty && below.first == 1 ? '-' : ''}${_trimNum(alt.first)} m');
    }
  }

  final adv = out.group(GroupId.advanced);
  for (final e in tags.entries) {
    if (e.key.startsWith('Thumbnail') || e.key.contains('Thumbnail') || e.key.contains('MakerNote')) continue;
    var v = e.value.printable;
    if (v.length > 300) v = '${v.substring(0, 300)}…';
    if (v.isEmpty) continue;
    adv.entries.add(MetadataEntry('raw', v, label: e.key, kind: EntryKind.mono));
  }
}
