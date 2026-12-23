// Files built byte by byte the way other apps write them, with known correct results.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:imageinfo/convert/convert_service.dart';
import 'package:imageinfo/convert/decode.dart';
import 'package:imageinfo/convert/plan.dart';
import 'package:imageinfo/convert/raster.dart';
import 'package:imageinfo/convert/writers.dart';
import 'package:imageinfo/core/format_detector.dart';
import 'package:imageinfo/metadata/metadata_service.dart';
import 'package:imageinfo/metadata/model.dart';

import 'helpers.dart';

late Directory tmp;
var _n = 0;

Future<ImageReport> report(Uint8List b, [String name = 'x']) {
  final f = File('${tmp.path}/${_n++}_$name')..writeAsBytesSync(b);
  return analyzeImage(f.path, name);
}

String? value(ImageReport r, GroupId g, String id) =>
    r.groups.where((x) => x.id == g).expand((x) => x.entries).where((e) => e.id == id).firstOrNull?.value;

Matcher refuses(String code) => throwsA(isA<ConvertException>().having((e) => e.code, 'code', code));

W resource(int id, List<int> d) {
  final w = W()..str('8BIM')..u16(id)..u16(0)..u32(d.length)..raw(d);
  if (d.length.isOdd) w.u8(0);
  return w;
}

List<int> version({bool merged = true, String writer = 'Adobe Photoshop'}) {
  final w = W()..u32(1)..u8(merged ? 1 : 0);
  for (final s in [writer, writer]) {
    w.u32(s.length);
    s.codeUnits.forEach(w.u16);
  }
  return (w..u32(1)).bytes();
}

/// PSD with raw [planes] as merged image and optional layer section and resources.
Uint8List psd(int w, int h, List<List<int>> planes, {List<W> res = const [], List<int> layers = const []}) {
  final r = W();
  for (final x in res) {
    r.raw(x.bytes());
  }
  final o = W()..str('8BPS')..u16(1)..zeros(6)..u16(planes.length)..u32(h)..u32(w)..u16(8)..u16(3)..u32(0);
  o..u32(r.length)..raw(r.bytes())..u32(layers.length)..raw(layers)..u16(0);
  planes.forEach(o.raw);
  return o.bytes();
}

/// Layer section without layers that only says "the merged image has transparency".
final alphaSection = (W()..u32(2)..u16(0xFFFF)).bytes();

/// Layer section with one empty transparent layer per entry of [extras].
List<int> emptyLayers(List<List<int>> extras) {
  final recs = W()..u16(extras.length);
  for (final x in extras) {
    recs..zeros(16)..u16(0)..str('8BIMnorm')..u8(255)..zeros(3);
    final e = W()..u32(0)..u32(0)..u8(1)..str('a')..zeros(2)..raw(x);
    recs..u32(e.length)..raw(e.bytes());
  }
  return (W()..u32(recs.length)..raw(recs.bytes())..u32(0)).bytes();
}

List<int> block(String key, List<int> d) => (W()..str('8BIM')..str(key)..u32(d.length)..raw(d)).bytes();

/// EXIF block with one directory. [e] maps tag -> (type, values), as in [buildTiff].
Uint8List exif(Map<int, (int, List<int>)> e) => buildTiff([], e)..setAll(0, [0x49, 0x49, 42, 0]);

Uint8List jpegWith(List<List<int>> segments) {
  final j = img.encodeJpg(img.Image(width: 80, height: 40));
  return Uint8List.fromList([0xFF, 0xD8, for (final s in segments) ...s, ...j.sublist(2)]);
}

List<int> app1(List<int> d) => [0xFF, 0xE1, (d.length + 2) >> 8, (d.length + 2) & 255, ...d];
List<int> exifApp1(Uint8List e) => app1([...'Exif'.codeUnits, 0, 0, ...e]);

void main() {
  setUpAll(() => tmp = Directory.systemTemp.createTempSync('imageinfo_foreign'));
  tearDownAll(() => tmp.deleteSync(recursive: true));

  group('PSD', () {
    test('without a merged image is refused and explained', () async {
      final b = psd(2, 1, [[255, 255], [255, 255], [255, 255]], res: [resource(0x0421, version(merged: false))]);
      final r = await report(b);
      expect(r.warnings, ['no_composite']);
      expect(r.previewPng, isNull);
      expect(planConversion(r, ImageFormat.png).reasons, [PlanReason.noComposite]);
      expect(() => decodeRaster(b, ImageFormat.psd), refuses('no_composite'));
    });
    test('resolution is always per inch, whatever the display unit', () async {
      for (final unit in [1, 2]) {
        final d = (W()..u32(300 << 16)..u16(unit)..u16(1)..u32(300 << 16)..u16(unit)..u16(1)).bytes();
        final b = psd(1, 1, [[1], [2], [3]], res: [resource(0x03ED, d)]);
        expect((await report(b)).dpiX, 300);
        expect(decodeRaster(b, ImageFormat.psd).dpiX, 300);
      }
    });
    test('a damaged resource does not hide the next one', () async {
      final dpi = (W()..u32(150 << 16)..u32(0)..u32(150 << 16)..u32(0)).bytes();
      final r = await report(psd(1, 1, [[1], [2], [3]], res: [resource(0x0421, [0, 0, 0, 1, 1]), resource(0x03ED, dpi)]));
      expect(r.dpiX, 150);
    });
    test('Photoshop soft edges lose their white fringe, other apps are untouched', () {
      // Red (200) at 50% on white is stored as 200*128/255 + 127 = 227.
      final planes = [[227, 255], [127, 255], [127, 255], [128, 0]];
      Uint8List f(String app) =>
          psd(2, 1, planes, res: [resource(0x0421, version(writer: app))], layers: alphaSection);
      expect(decodeRaster(f('Adobe Photoshop'), ImageFormat.psd).data.sublist(0, 4), [199, 0, 0, 128]);
      expect(decodeRaster(f('Krita'), ImageFormat.psd).data.sublist(0, 4), [227, 127, 127, 128]);
    });
    test('Photoshop file that is not blended onto white is untouched', () {
      final b = psd(2, 1, [[10, 0], [20, 0], [30, 0], [128, 0]],
          res: [resource(0x0421, version())], layers: alphaSection);
      expect(decodeRaster(b, ImageFormat.psd).data.sublist(0, 4), [10, 20, 30, 128]);
    });
    test('every cut-off point is refused', () {
      final whole = encodePsdBytes(Raster(
          width: 9, height: 7, bits: 8, channels: 4, data: Uint8List.fromList(List.generate(252, (i) => i * 37 & 255))));
      for (var n = 26; n < whole.length; n++) {
        expect(() => decodeRaster(Uint8List.sublistView(whole, 0, n), ImageFormat.psd), throwsA(isA<ConvertException>()),
            reason: 'cut at $n of ${whole.length}');
      }
    });
    test('group blend mode, uncounted padding and names with a trailing NUL', () async {
      final name = (W()..u32(3)..u16(0x41)..u16(0x42)..u16(0)).bytes();
      final group = block('lsct', (W()..u32(1)..str('8BIM')..str('pass')).bytes());
      final odd = [...block('xxxx', [1, 2, 3]), 0]; // 3 bytes plus a byte that isn't counted
      final r = await report(psd(1, 1, [[1], [2], [3]],
          layers: emptyLayers([block('lsct', (W()..u32(3)).bytes()), [...odd, ...group, ...block('luni', name)]])));
      final g = r.layers.single;
      expect((g.kind, g.blendMode, g.name), (LayerKind.group, 'Pass Through', 'AB'));
    });
    test('a vector mask alone does not make a shape', () async {
      final mask = block('vmsk', List.filled(8, 0));
      final r = await report(psd(1, 1, [[1], [2], [3]],
          layers: emptyLayers([mask, [...mask, ...block('SoCo', List.filled(4, 0))], block('SoLE', List.filled(4, 0))])));
      expect(r.layers.map((l) => l.kind), [LayerKind.smartObject, LayerKind.shape, LayerKind.pixel]);
      expect(r.layers.last.hasMask, isTrue);
    });
    test('10,000 nested groups do not overflow', () async {
      final close = block('lsct', (W()..u32(3)).bytes()), open = block('lsct', (W()..u32(1)).bytes());
      final r = await report(psd(1, 1, [[1], [2], [3]],
          layers: emptyLayers([for (var i = 0; i < 10000; i++) close, for (var i = 0; i < 10000; i++) open])));
      expect(r.layers, isNotEmpty);
    });
    test('one damaged layer keeps the other thumbnails', () async {
      final b = buildPsd(8, 8, [
        TestLayer('a', 0, 0, 4, 4, [1, 2, 3]),
        TestLayer('b', 0, 0, 5, 5, [1, 2, 3]),
        TestLayer('c', 0, 0, 6, 6, [1, 2, 3]),
      ]);
      final r = await report(b);
      final at = r.layers[1].channels.first.offset;
      b[at + 1] = 1; // claims RLE, but the row table is nonsense
      b.fillRange(at + 2, at + 12, 255);
      File(r.path).writeAsBytesSync(b);
      final t = await loadLayerThumbnails(r.path, r.layers, 8, 3).result;
      expect(t.keys, containsAll([0, 2]));
    });
    test('our 16-bit files keep their layer where Photoshop puts it', () async {
      final r = await report(encodePsdBytes(
          Raster(width: 3, height: 3, bits: 16, channels: 4, data: Uint8List.fromList(List.generate(72, (i) => i)))));
      expect((r.layers.single.name, r.layers.single.width, r.hasAlpha), ('Layer 1', 3, true));
      expect(latin1.decode(File(r.path).readAsBytesSync(), allowInvalid: true), contains('8BIMLr16'));
      expect(await loadLayerThumbnails(r.path, r.layers, 16, 3).result, hasLength(1));
    });
  });

  group('BMP', () {
    Uint8List bmp32(int header, {int mask = 0}) {
      final d = ByteData(14 + header + 4);
      const e = Endian.little;
      d
        ..setUint16(0, 0x4D42, e)..setUint32(2, d.lengthInBytes, e)..setUint32(10, 14 + header, e)
        ..setUint32(14, header, e)..setInt32(18, 1, e)..setInt32(22, 1, e)..setUint16(26, 1, e)..setUint16(28, 32, e)
        ..setUint32(30, 3, e)..setUint32(54, 0xFF0000, e)..setUint32(58, 0xFF00, e)..setUint32(62, 0xFF, e)
        ..setUint32(66, mask, e)..setUint32(14 + header, 0x000A141E, e); // unused byte 0, colour 10,20,30
      return d.buffer.asUint8List();
    }

    test('unused fourth byte is not transparency', () async {
      final b = bmp32(108);
      final r = decodeRaster(b, ImageFormat.bmp);
      expect(r.channels, 3);
      expect(r.data, [10, 20, 30]);
      expect((await report(b)).hasAlpha, isFalse);
      expect((await report(bmp32(108, mask: 0xFF000000))).hasAlpha, isTrue);
    });
    test('resolution is the source resolution, or unknown', () async {
      for (final dpi in [72.0, 300.0, null]) {
        final b = encodeBmpBytes(Raster(width: 2, height: 2, bits: 8, channels: 3, data: Uint8List(12), dpiX: dpi, dpiY: dpi));
        expect((await report(b)).dpiX, dpi == null ? isNull : closeTo(dpi, 0.1));
      }
    });
  });

  group('GIF', () {
    test('a frame smaller than the picture stays in its place', () async {
      final red = Uint8List.fromList([for (var i = 0; i < 4; i++) ...[255, 0, 0]]);
      final g = encodeGifBytes(Raster(width: 2, height: 2, bits: 8, channels: 3, data: red));
      final b = Uint8List.fromList(g);
      ByteData.sublistView(b)..setUint16(6, 4, Endian.little)..setUint16(8, 4, Endian.little);
      final p = 13 + (b[10] & 0x80 == 0 ? 0 : 3 << ((b[10] & 7) + 1));
      final at = b.indexOf(0x2C, p);
      b[at + 1] = 1;
      b[at + 3] = 1;
      final r = decodeRaster(b, ImageFormat.gif);
      expect((r.width, r.height, r.channels), (4, 4, 4));
      expect(r.data[3], 0); // corner is transparent
      expect(r.data.sublist((4 + 1) * 4, (4 + 1) * 4 + 4), [255, 0, 0, 255]);
      expect((await report(b)).hasAlpha, isTrue);
    });
    test('256 colors plus transparency is refused cleanly', () {
      final d = Uint8List(257 * 4);
      for (var i = 0; i < 256; i++) {
        d.setAll(i * 4, [i, 0, 0, 255]);
      }
      expect(() => encodeGifBytes(Raster(width: 257, height: 1, bits: 8, channels: 4, data: d)), refuses('too_many_colors'));
    });
  });

  group('PNG', () {
    test('2-bit gray keeps white white', () {
      final i = img.Image(width: 4, height: 1, numChannels: 1, format: img.Format.uint2);
      for (var x = 0; x < 4; x++) {
        i.setPixelR(x, 0, x);
      }
      expect(decodeRaster(img.encodePng(i), ImageFormat.png).data, [0, 85, 170, 255]);
    });
    List<int> chunk(String t, List<int> d) => (W()..u32(d.length)..str(t)..raw(d)..u32(0)).bytes();
    Uint8List withChunks(List<List<int>> c) {
      final p = buildPng();
      return Uint8List.fromList([...p.sublist(0, 33), for (final x in c) ...x, ...p.sublist(33)]);
    }

    test('EXIF stored as a text profile, as drawing apps do', () async {
      final e = [...'Exif'.codeUnits, 0, 0, ...exif({0x010F: (2, 'Acme\u0000'.codeUnits)})];
      final hex = e.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
      final r = await report(withChunks([chunk('tEXt', [...'Raw profile type exif'.codeUnits, 0, ...'\nexif\n    ${e.length}\n$hex\n'.codeUnits])]));
      expect(value(r, GroupId.camera, 'make'), 'Acme');
    });
    test('a tiny chunk that unpacks to 200 MB does not', () async {
      final bomb = ZLibCodec().encode(Uint8List(200 * 1024 * 1024));
      final before = ProcessInfo.currentRss;
      final r = await report(withChunks([chunk('zTXt', [...'a'.codeUnits, 0, 0, ...bomb])]));
      expect(r.width, 64);
      expect(ProcessInfo.currentRss - before, lessThan(150 * 1024 * 1024));
    });
    test('unusual gamma gives a note, the standard one does not', () async {
      Future<bool> special(int g) async => (await report(withChunks([chunk('gAMA', (W()..u32(g)).bytes())]))).specialColor;
      expect(await special(45455), isFalse);
      expect(await special(100000), isTrue);
    });
  });

  group('EXIF', () {
    final base = {0x0110: (2, 'X100\u0000'.codeUnits)};
    test('resolution, in inches and centimetres', () async {
      for (final (unit, dpi) in [(2, 300.0), (3, 762.0)]) {
        final e = exif({0x011A: (5, [300, 1]), 0x011B: (5, [300, 1]), 0x0128: (3, [unit])});
        final j = jpegWith([exifApp1(e)]);
        // Drop the JFIF segment, whose own resolution would win.
        final at = 2 + exifApp1(e).length;
        expect(j[at + 1], 0xE0);
        final cut = Uint8List.fromList([...j.sublist(0, at), ...j.sublist(at + 2 + (j[at + 2] << 8 | j[at + 3]))]);
        expect((await report(cut)).dpiX, closeTo(dpi, 0.1));
      }
    });
    test('is found behind other large segments', () async {
      final r = await report(jpegWith([app1(List.filled(30000, 32)), exifApp1(exif(base))]));
      expect(value(r, GroupId.camera, 'model'), 'X100');
    });
    test('rotation swaps the reported size and conversion agrees', () async {
      final r = await report(jpegWith([exifApp1(exif({0x0112: (3, [6])}))]));
      expect((r.width, r.height), (40, 80));
      final res = await convertImage(ConvertRequest(
          sourcePath: r.path, sourceFormat: ImageFormat.jpeg, target: ImageFormat.png, outDir: tmp.path, baseName: 'rot',
          expectedWidth: 40, expectedHeight: 80));
      expect((res.width, res.height), (40, 80));
    });
    test('directories that point at each other do not hang the app', () async {
      final b = W()..raw([0x4D, 0x4D, 0, 42])..u32(8)..u16(0)..u32(14)..u16(0)..u32(8);
      final r = await report(jpegWith([exifApp1(b.bytes())]));
      expect(r.width, 80);
    }, timeout: const Timeout(Duration(seconds: 20)));
    test('exposure and altitude', () async {
      Future<String?> exposure(int n, int d) async {
        // EXIF directory directly after the main one.
        final sub = W()..raw([0x4D, 0x4D, 0, 42])..u32(8)..u16(1)..u16(0x8769)..u16(4)..u32(1)..u32(26)..u32(0)
          ..u16(1)..u16(0x829A)..u16(5)..u32(1)..u32(44)..u32(0)..u32(n)..u32(d);
        return value(await report(jpegWith([exifApp1(sub.bytes())])), GroupId.camera, 'exposure');
      }

      expect(await exposure(8, 10), '0.8 s');
      expect(await exposure(1, 250), '1/250 s');
      expect(await exposure(25, 10), '2.5 s');
      final gps = W()..raw([0x4D, 0x4D, 0, 42])..u32(8)..u16(1)..u16(0x8825)..u16(4)..u32(1)..u32(26)..u32(0)
        ..u16(6)
        ..u16(1)..u16(2)..u32(2)..str('N')..zeros(3)
        ..u16(2)..u16(5)..u32(3)..u32(104)
        ..u16(3)..u16(2)..u32(2)..str('E')..zeros(3)
        ..u16(4)..u16(5)..u32(3)..u32(104)
        ..u16(5)..u16(1)..u32(1)..u8(1)..zeros(3)
        ..u16(6)..u16(5)..u32(1)..u32(128)
        ..u32(0)
        ..u32(10)..u32(1)..u32(30)..u32(1)..u32(0)..u32(1)
        ..u32(400)..u32(1);
      expect(value(await report(jpegWith([exifApp1(gps.bytes())])), GroupId.location, 'altitude'), '-400 m');
    });
  });

  test('XMP keeps the written time and picks one language', () async {
    const x = '<x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">'
        '<rdf:Description xmlns:xmp="http://ns.adobe.com/xap/1.0/" xmlns:dc="http://purl.org/dc/elements/1.1/" '
        'xmp:CreateDate="2024-05-01T23:30:00+02:00"><dc:title><rdf:Alt><rdf:li xml:lang="sv">Katt</rdf:li>'
        '<rdf:li xml:lang="x-default">Cat</rdf:li></rdf:Alt></dc:title></rdf:Description></rdf:RDF></x:xmpmeta>';
    final r = await report(jpegWith([app1([...'http://ns.adobe.com/xap/1.0/'.codeUnits, 0, ...x.codeUnits])]));
    expect(value(r, GroupId.authoring, 'created'), startsWith('2024-05-01T23:30:00'));
    expect(value(r, GroupId.authoring, 'title'), 'Cat');
  });

  test('a box with a broken size in a HEIC file does not hang the app', () async {
    final b = W()..u32(16)..str('ftypheic')..u32(0)..u32(0xFFFFFFF0)..str('meta')..zeros(64)
      ..u32(20)..str('ispe')..u32(0)..u32(400)..u32(300)..u32(9)..str('irot')..u8(1)..zeros(40);
    final r = await report(b.bytes());
    expect((r.width, r.height), (300, 400));
  }, timeout: const Timeout(Duration(seconds: 20)));

  group('damaged files', () {
    Raster picture() => Raster(
        width: 31, height: 17, bits: 8, channels: 3, data: Uint8List.fromList(List.generate(31 * 17 * 3, (i) => i * i & 255)));
    final files = <ImageFormat, Uint8List>{
      ImageFormat.png: encodePngBytes(picture()),
      ImageFormat.jpeg: img.encodeJpg(picture().toImage()),
      ImageFormat.webp: encodeWebpBytes(picture()),
      ImageFormat.bmp: encodeBmpBytes(picture()),
      ImageFormat.tiff: encodeTiffBytes(picture()),
      ImageFormat.gif: img.encodeGif(picture().toImage()),
    };
    test('a cut-off file is never converted', () {
      for (final f in files.entries) {
        expect(decodeRaster(f.value, f.key).width, 31, reason: f.key.label);
        // GIF and WebP end with a few bytes that carry no picture data.
        for (final part in [0.3, 0.6, 0.9]) {
          final cut = Uint8List.sublistView(f.value, 0, (f.value.length * part).round());
          expect(() => decodeRaster(cut, f.key), throwsA(isA<ConvertException>()), reason: '${f.key.label} at $part');
        }
      }
    });
    test('a report still shows what was readable', () async {
      final b = buildPsd(16, 16, [TestLayer('a', 0, 0, 4, 4, [1, 2, 3])]);
      final r = await report(Uint8List.sublistView(b, 0, 40));
      expect((r.width, r.warnings.contains('damaged')), (16, true));
    });
    test('random damage never hangs or crashes', () async {
      final rnd = Random(7);
      final seeds = [...files.values, buildPsd(12, 12, [TestLayer('a', 0, 0, 4, 4, [1, 2, 3])]),
        jpegWith([exifApp1(exif({0x0110: (2, 'X100\u0000'.codeUnits), 0x011A: (5, [300, 1])}))])];
      Future<void> one(Uint8List seed) async {
        final b = Uint8List.fromList(seed);
        for (var k = 0; k < 1 + rnd.nextInt(6); k++) {
          b[4 + rnd.nextInt(b.length - 4)] = rnd.nextBool() ? 255 : rnd.nextInt(256);
        }
        try {
          await report(b);
        } on UnsupportedImageException {
          // A clear refusal is fine.
        }
      }

      for (var round = 0; round < 40; round++) {
        await Future.wait([for (final s in seeds) one(s)]).timeout(const Duration(seconds: 20));
      }
    }, timeout: const Timeout(Duration(seconds: 90)));
  });

  test('file names from other apps are made safe', () async {
    expect(safeBaseName('../../evil'), isNot(contains('/')));
    expect(safeBaseName('Flyer 12/22'), 'Flyer 12_22');
    expect(safeBaseName('..'), 'image');
    expect(safeBaseName('målning 猫'), 'målning 猫');
    final f = File('${tmp.path}/n.png')..writeAsBytesSync(img.encodePng(img.Image(width: 2, height: 2)));
    final out = '${tmp.path}/deep/er';
    final r = await convertImage(ConvertRequest(
        sourcePath: f.path, sourceFormat: ImageFormat.png, target: ImageFormat.tiff, outDir: out, baseName: '../../evil'));
    expect(File(r.path).parent.path.replaceAll('\\', '/'), out.replaceAll('\\', '/'));
    expect(Directory(out).listSync(), hasLength(1)); // no .part file left
  });

  test('TIFF offsets are even', () {
    final rnd = Random(1);
    for (var i = 0; i < 60; i++) {
      final w = 1 + rnd.nextInt(40), h = 1 + rnd.nextInt(40);
      final b = encodeTiffBytes(Raster(
          width: w, height: h, bits: 8, channels: 3, data: Uint8List.fromList(List.generate(w * h * 3, (_) => rnd.nextInt(256))),
          dpiX: 300, dpiY: 300));
      expect(ByteData.sublistView(b).getUint32(4, Endian.little).isEven, isTrue);
    }
  });
}
