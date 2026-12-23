import 'dart:typed_data';

import '../../core/byte_reader.dart';
import '../model.dart';

/// Reads the ICC profile header and its description tag.
void extractIcc(Uint8List icc, Extraction out) {
  if (icc.length < 132) return;
  try {
    final r = ByteReader(icc);
    final g = out.group(GroupId.color);
    r.pos = 8;
    final major = r.u8();
    final minor = r.u8() >> 4;
    r.pos = 12;
    final cls = r.ascii(4);
    final space = r.ascii(4).trim();
    final pcs = r.ascii(4).trim();

    const classes = {
      'scnr': 'Input device',
      'mntr': 'Display device',
      'prtr': 'Output (printer)',
      'link': 'Device link',
      'spac': 'Color space conversion',
      'abst': 'Abstract',
      'nmcl': 'Named color',
    };

    String? name = _tagText(icc, 'desc');
    final copyright = _tagText(icc, 'cprt');
    g.add('icc_name', name);
    g.add('icc_version', '$major.$minor');
    g.add('icc_class', classes[cls] ?? cls);
    g.add('icc_space', space);
    g.add('icc_pcs', pcs);
    g.add('icc_copyright', copyright);
  } catch (_) {
    // Malformed profile: ignore, the rest of the report is still useful.
  }
}

String? _tagText(Uint8List icc, String sig) {
  final r = ByteReader(icc, offset: 128);
  final count = r.u32();
  for (var i = 0; i < count && r.remaining >= 12; i++) {
    final s = r.ascii(4);
    final off = r.u32();
    final size = r.u32();
    if (s != sig || off + size > icc.length) continue;
    final t = ByteReader(icc, offset: off);
    final type = t.ascii(4);
    t.skip(4);
    if (type == 'desc') {
      final n = t.u32();
      return t.ascii(n > 0 ? n - 1 : 0);
    } else if (type == 'text') {
      return t.ascii(size - 8).replaceAll('\u0000', '');
    } else if (type == 'mluc') {
      final recs = t.u32();
      t.skip(4);
      if (recs == 0) return null;
      var len = 0, at = 0;
      for (var k = 0; k < recs && k < 200; k++) {
        final lang = t.ascii(2);
        t.skip(2); // country
        final l = t.u32(), o = t.u32();
        if (k == 0 || lang == 'en') (len, at) = (l, o);
        if (lang == 'en') break;
      }
      return ByteReader(icc, offset: off + at).utf16be(len ~/ 2).replaceAll('\u0000', '');
    }
  }
  return null;
}
