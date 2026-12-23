import 'dart:convert';
import 'dart:typed_data';

import '../../core/byte_reader.dart';
import '../../core/inflate.dart';
import '../model.dart';
import 'exif_extractor.dart';
import 'icc_extractor.dart';
import 'xmp_extractor.dart';

Future<Extraction> extractPng(Uint8List b, [Extraction? into]) async {
  final out = into ?? Extraction();
  final r = ByteReader(b, offset: 8);
  final image = out.group(GroupId.image);
  final color = out.group(GroupId.color);
  final text = out.group(GroupId.text);
  final anim = out.group(GroupId.animation);
  final adv = out.group(GroupId.advanced);
  final chunks = <String>[];
  var colorType = 0;
  var depth = 0;

  const types = {
    0: 'Grayscale',
    2: 'RGB (truecolor)',
    3: 'Indexed (palette)',
    4: 'Grayscale + alpha',
    6: 'RGBA (truecolor + alpha)',
  };
  const channelsFor = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4};

  Uint8List? inflate(Uint8List d) {
    // Real text and profiles are far smaller than this.
    final r = inflateLimited(d, 16 * 1024 * 1024);
    return r.bytes.isEmpty ? null : r.bytes;
  }

  final rawExif = <Uint8List>[];
  double? gamma;
  String? primaries;
  var hasSrgb = false, hasIcc = false, hasCicp = false;

  void addText(String key, String value) {
    // ImageMagick's way of storing EXIF and XMP in PNG text, also used by drawing apps.
    if (key.startsWith('Raw profile type ')) {
      final data = _rawProfile(value);
      final kind = key.substring(17).trim().toLowerCase();
      if (data != null && (kind == 'exif' || kind == 'app1' || kind == 'xmp')) {
        final block = kind == 'xmp' ? null : stripExifHeader(data) ?? data;
        if (block != null && block.length > 4 && (block[0] == 0x49 || block[0] == 0x4D) && block[1] == block[0]) {
          rawExif.add(block);
        } else {
          extractXmp(utf8.decode(data, allowMalformed: true), out);
        }
        return;
      }
    }
    const mapped = {
      'Software': 'software',
      'Author': 'creator',
      'Title': 'title',
      'Description': 'description',
      'Copyright': 'copyright',
      'Creation Time': 'created',
    };
    if (key == 'XML:com.adobe.xmp') {
      extractXmp(value, out);
    } else if (mapped.containsKey(key)) {
      out.group(GroupId.authoring).add(mapped[key]!, value);
    } else {
      text.entries.add(MetadataEntry('raw', value.length > 2000 ? '${value.substring(0, 2000)}…' : value, label: key));
    }
  }

  while (r.remaining >= 12) {
    final len = r.u32();
    final type = r.ascii(4);
    final start = r.pos;
    if (len > r.remaining) break;
    chunks.add(type);
    final body = Uint8List.sublistView(b, start, start + len);
    final c = ByteReader(body);
    try {
      switch (type) {
        case 'IHDR':
          out.width = c.u32();
          out.height = c.u32();
          depth = c.u8();
          colorType = c.u8();
          c.skip(2);
          final interlace = c.u8();
          out.bitDepth = depth;
          out.hasAlpha = colorType == 4 || colorType == 6;
          out.colorModel = (colorType == 0 || colorType == 4) ? ColorModel.gray : ColorModel.rgb;
          image.add('bit_depth', '$depth');
          image.add('color_mode', types[colorType] ?? '$colorType');
          image.add('channels', '${channelsFor[colorType] ?? '?'}');
          image.add('alpha', (colorType == 4 || colorType == 6) ? 'true' : 'false', kind: EntryKind.bool);
          image.add('compression', 'Deflate');
          image.add('interlace', interlace == 1 ? 'Adam7' : 'None');
        case 'pHYs':
          final x = c.u32();
          final y = c.u32();
          if (c.u8() == 1 && x > 0 && y > 0) {
            out.dpiX = x * 0.0254;
            out.dpiY = y * 0.0254;
          }
        case 'gAMA':
          gamma = c.u32() / 100000;
          color.add('gamma', gamma.toStringAsFixed(5));
        case 'sRGB':
          const intents = ['Perceptual', 'Relative colorimetric', 'Saturation', 'Absolute colorimetric'];
          hasSrgb = true;
          final i = c.u8();
          color.add('srgb', i < 4 ? intents[i] : '$i');
        case 'cHRM':
          final v = List.generate(8, (_) => c.u32() / 100000);
          color.add('white_point', '${v[0].toStringAsFixed(4)}, ${v[1].toStringAsFixed(4)}');
          primaries =
              'R ${v[2].toStringAsFixed(3)},${v[3].toStringAsFixed(3)}  G ${v[4].toStringAsFixed(3)},${v[5].toStringAsFixed(3)}  B ${v[6].toStringAsFixed(3)},${v[7].toStringAsFixed(3)}';
          color.add('primaries', primaries);
        case 'cICP':
          hasCicp = true;
        case 'iCCP':
          hasIcc = true;
          final (name, next) = readCString(body, 0);
          final prof = inflate(Uint8List.sublistView(body, next + 1));
          if (prof != null) {
            extractIcc(prof, out);
            if (out.group(GroupId.color).entries.every((e) => e.id != 'icc_name')) {
              color.add('icc_name', name);
            }
          } else {
            color.add('icc_name', name);
          }
        case 'tEXt':
          final (key, next) = readCString(body, 0);
          addText(key, latin1.decode(body.sublist(next), allowInvalid: true));
        case 'zTXt':
          final (key, next) = readCString(body, 0);
          final d = inflate(Uint8List.sublistView(body, next + 1));
          if (d != null) addText(key, latin1.decode(d, allowInvalid: true));
        case 'iTXt':
          final (key, n1) = readCString(body, 0);
          final compressed = body[n1] == 1;
          final (_, n2) = readCString(body, n1 + 2); // language tag
          final (_, n3) = readCString(body, n2); // translated keyword
          var d = Uint8List.sublistView(body, n3);
          if (compressed) d = inflate(d) ?? Uint8List(0);
          addText(key, utf8.decode(d, allowMalformed: true));
        case 'tIME':
          final y = c.u16();
          final dt = DateTime.utc(y, c.u8(), c.u8(), c.u8(), c.u8(), c.u8());
          out.group(GroupId.authoring).add('modified', dt.toIso8601String(), kind: EntryKind.dateTime);
        case 'eXIf':
          await extractExif(body, out);
        case 'tRNS':
          out.hasAlpha = true;
          out.replace(GroupId.image, 'alpha', 'true', kind: EntryKind.bool);
        case 'acTL':
          out.frames = c.u32();
          c.pos = 0;
          anim.add('frames', '${c.u32()}');
          final plays = c.u32();
          anim.add('loops', plays == 0 ? 'infinite' : '$plays');
        case 'PLTE':
          image.add('palette', '${len ~/ 3}');
      }
    } catch (_) {
      // Skip a malformed chunk, keep going.
    }
    r.pos = start + len + 4; // data + CRC
    if (type == 'IEND') break;
  }
  for (final e in rawExif) {
    final turned = out.orientation;
    await extractExif(e, out);
    out.orientation = turned; // viewers ignore a rotation stored this way
  }
  final plain = (gamma == null || (gamma - 0.45455).abs() < 0.001) &&
      (primaries == null || primaries == 'R 0.640,0.330  G 0.300,0.600  B 0.150,0.060');
  out.specialColor = hasCicp || (!hasSrgb && !hasIcc && !plain);
  adv.add('chunks', _summarize(chunks));
  return out;
}

/// Decodes "\nname\nlength\nhex digits" as written by ImageMagick.
Uint8List? _rawProfile(String s) {
  final m = RegExp(r'^\s*\S+\s+(\d+)\s+').firstMatch(s);
  if (m == null) return null;
  final hex = s.substring(m.end).replaceAll(RegExp(r'\s'), '');
  if (hex.length.isOdd || !RegExp(r'^[0-9a-fA-F]*$').hasMatch(hex)) return null;
  return Uint8List.fromList([
    for (var i = 0; i < hex.length; i += 2) int.parse(hex.substring(i, i + 2), radix: 16),
  ]);
}

String _summarize(List<String> chunks) {
  final counts = <String, int>{};
  for (final c in chunks) {
    counts[c] = (counts[c] ?? 0) + 1;
  }
  return counts.entries.map((e) => e.value > 1 ? '${e.key}×${e.value}' : e.key).join(' ');
}
