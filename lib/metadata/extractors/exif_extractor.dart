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

/// Reads EXIF/GPS from a JPEG, TIFF, HEIC file or a raw TIFF-structured EXIF block.
Future<void> extractExif(Uint8List bytes, Extraction out) async {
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
    cam.add('exposure', e >= 1 ? '${_trimNum(e)} s' : '1/${(1 / e).round()} s');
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

  final cs = s('EXIF ColorSpace');
  if (cs != null) out.group(GroupId.color).add('color_space', cs);

  final xr = _nums(tags['Image XResolution']);
  final yr = _nums(tags['Image YResolution']);
  final unit = s('Image ResolutionUnit') ?? '';
  double? conv(List<double> r) {
    if (r.isEmpty || r.first <= 0) return null;
    if (unit.contains('cm') || unit.contains('centi')) return r.first * 2.54;
    if (unit.contains('inch')) return r.first;
    return null;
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
    if (alt.isNotEmpty) loc.add('altitude', '${_trimNum(alt.first)} m');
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
