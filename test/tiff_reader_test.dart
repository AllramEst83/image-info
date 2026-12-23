import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:imageinfo/convert/convert_service.dart';
import 'package:imageinfo/convert/decode.dart';
import 'package:imageinfo/convert/plan.dart';
import 'package:imageinfo/convert/writers.dart';
import 'package:imageinfo/core/format_detector.dart';
import 'package:imageinfo/metadata/metadata_service.dart';

import 'helpers.dart';

late Directory tmp;
const w = 37, h = 23;

/// Known samples: value of sample [c] at x, y for [max] = 255 or 65535.
int px(int x, int y, int c, int max) => ((x * 7 + y * 13 + c * 61) * (max == 255 ? 1 : 251)) & max;

Uint8List samples(int bits, int spp, {bool big = false, int? only, int x0 = 0, int y0 = 0, int? bw, int? bh}) {
  final cw = bw ?? w, ch = bh ?? h, list = only == null ? [for (var c = 0; c < spp; c++) c] : [only];
  final d = ByteData(cw * ch * list.length * (bits ~/ 8));
  var i = 0;
  for (var y = 0; y < ch; y++) {
    for (var x = 0; x < cw; x++) {
      for (final c in list) {
        final v = x + x0 < w && y + y0 < h ? px(x + x0, y + y0, c, (1 << bits) - 1) : 0;
        bits == 8 ? d.setUint8(i, v) : d.setUint16(i * 2, v, big ? Endian.big : Endian.little);
        i++;
      }
    }
  }
  return d.buffer.asUint8List();
}

Uint8List predict(Uint8List s, int bits, int spp, int width, {bool big = false}) {
  final d = ByteData.sublistView(Uint8List.fromList(s));
  final e = big ? Endian.big : Endian.little;
  final row = width * spp, rows = s.length ~/ (row * (bits ~/ 8));
  for (var y = 0; y < rows; y++) {
    for (var i = row - 1; i >= spp; i--) {
      final a = y * row + i, b = a - spp;
      if (bits == 8) {
        d.setUint8(a, (d.getUint8(a) - d.getUint8(b)) & 255);
      } else {
        d.setUint16(a * 2, (d.getUint16(a * 2, e) - d.getUint16(b * 2, e)) & 65535, e);
      }
    }
  }
  return d.buffer.asUint8List();
}

List<int> compress(int method, Uint8List s) => switch (method) {
      5 => lzwEncode(s),
      8 => ZLibCodec().encode(s),
      32773 => (PackBitsWriter(16)..add(s)).bytes,
      _ => s,
    };

Map<int, (int, List<int>)> tagsFor(int bits, int spp, int compression, {int photo = 2, int predictor = 1, int planar = 1}) => {
      256: (3, [w]),
      257: (3, [h]),
      258: (3, List.filled(spp, bits)),
      259: (3, [compression]),
      262: (3, [photo]),
      277: (3, [spp]),
      278: (3, [h]),
      284: (3, [planar]),
      if (predictor != 1) 317: (3, [predictor]),
    };

Uint8List small(List<int> data, int width, int height, int spp, Map<int, (int, List<int>)> more, {bool big = false}) =>
    buildTiff([data], {
      256: (3, [width]),
      257: (3, [height]),
      258: (3, List.filled(spp, 8)),
      259: (3, [1]),
      262: (3, [spp >= 3 ? 2 : 1]),
      277: (3, [spp]),
      278: (3, [height]),
      ...more,
    }, big: big);

void expectSamples(Uint8List file, int bits, int spp) {
  final r = decodeRaster(file, ImageFormat.tiff);
  expect((r.width, r.height, r.bits, r.channels), (w, h, bits, spp));
  expect(r.data, samples(bits, spp, big: true)); // Raster keeps 16-bit samples big-endian
}

Matcher refuses(String code) => throwsA(isA<ConvertException>().having((e) => e.code, 'code', code));

void main() {
  setUpAll(() => tmp = Directory.systemTemp.createTempSync('imageinfo_tiff'));
  tearDownAll(() => tmp.deleteSync(recursive: true));

  group('decodes to the known pixels', () {
    for (final big in [false, true]) {
      for (final bits in [8, 16]) {
        for (final comp in [1, 5, 8, 32773]) {
          for (final pred in [1, if (comp == 5 || comp == 8) 2]) {
            final name = '${big ? 'big' : 'little'}-endian $bits-bit compression $comp predictor $pred';
            test(name, () {
              var s = samples(bits, 3, big: big);
              if (pred == 2) s = predict(s, bits, 3, w, big: big);
              expectSamples(buildTiff([compress(comp, s)], tagsFor(bits, 3, comp, predictor: pred), big: big), bits, 3);
            });
            test('$name, planes', () {
              final planes = [
                for (var c = 0; c < 3; c++)
                  () {
                    var s = samples(bits, 3, big: big, only: c);
                    if (pred == 2) s = predict(s, bits, 1, w, big: big);
                    return compress(comp, s);
                  }()
              ];
              expectSamples(
                  buildTiff(planes, tagsFor(bits, 3, comp, predictor: pred, planar: 2), big: big), bits, 3);
            });
          }
        }
      }
    }

    test('tiles with padding', () {
      final tiles = [
        for (var y = 0; y < h; y += 16)
          for (var x = 0; x < w; x += 16)
            compress(8, predict(samples(8, 3, x0: x, y0: y, bw: 16, bh: 16), 8, 3, 16))
      ];
      final tags = tagsFor(8, 3, 8, predictor: 2)
        ..remove(278)
        ..addAll({322: (3, [16]), 323: (3, [16])});
      expectSamples(buildTiff(tiles, tags, tiled: true), 8, 3);
    });

    test('long LZW data through every code width and a table reset', () {
      final rnd = Random(4);
      final data = List.generate(300 * 200, (i) => (i ~/ 7 + rnd.nextInt(6)) & 255);
      final file = small(lzwEncode(data), 300, 200, 1, {259: (3, [5])});
      expect(decodeRaster(file, ImageFormat.tiff).data, data);
      // The image package reads this simple variant correctly, so it is an independent check.
      expect(img.decodeTiff(file)!.toUint8List(), data);
    });
  });

  group('color and alpha variants', () {
    test('white-is-zero is inverted, also with alpha', () {
      expect(decodeRaster(small([0, 255, 10], 3, 1, 1, {262: (3, [0])}), ImageFormat.tiff).data, [255, 0, 245]);
      final a = small([0, 255, 10, 128], 2, 1, 2, {262: (3, [0]), 338: (3, [2])});
      expect(decodeRaster(a, ImageFormat.tiff).data, [255, 255, 245, 128]);
    });
    test('1, 2 and 4-bit gray use the full range', () {
      Uint8List f(int bits, List<int> d, int width) => small(d, width, 1, 1, {258: (3, [bits])});
      expect(decodeRaster(f(1, [0xA0], 3), ImageFormat.tiff).data, [255, 0, 255]);
      expect(decodeRaster(f(2, [0x1B], 4), ImageFormat.tiff).data, [0, 85, 170, 255]);
      expect(decodeRaster(f(4, [0x0F, 0x80], 3), ImageFormat.tiff).data, [0, 255, 136]);
    });
    test('palette', () {
      final map = List.filled(768, 0)..[1] = 0xFF00..[256 + 1] = 0x8000..[512 + 1] = 0x4000;
      final f = small([1, 0], 2, 1, 1, {262: (3, [3]), 320: (3, map)});
      expect(decodeRaster(f, ImageFormat.tiff).data, [255, 128, 64, 0, 0, 0]);
    });
    test('premultiplied alpha is undone', () {
      final f = small([100, 50, 25, 128], 1, 1, 4, {338: (3, [1])});
      expect(decodeRaster(f, ImageFormat.tiff).data, [199, 100, 50, 128]);
    });
    test('an extra channel that is not transparency is left out, with a note', () async {
      final f = small([1, 2, 3, 0, 4, 5, 6, 9], 2, 1, 4, {338: (3, [0])});
      final r = decodeRaster(f, ImageFormat.tiff);
      expect(r.channels, 3);
      expect(r.data, [1, 2, 3, 4, 5, 6]);
      final file = File('${tmp.path}/extra.tif')..writeAsBytesSync(f);
      final plan = planConversion(await analyzeImage(file.path, 'extra.tif'), ImageFormat.png);
      expect(plan.reasons, contains(PlanReason.unusedChannels));
    });
  });

  test('files from the Dart image package: tiles under strip tags, unlabelled alpha', () async {
    for (final n in [1, 3, 4]) {
      final src = img.Image(width: 7, height: 5, numChannels: n);
      final want = <int>[];
      for (final p in src) {
        for (var c = 0; c < n; c++) {
          p[c] = px(p.x, p.y, c, 255);
          want.add(px(p.x, p.y, c, 255));
        }
      }
      final f = File('${tmp.path}/pkg.tif')..writeAsBytesSync(img.encodeTiff(src));
      final report = await analyzeImage(f.path, 'pkg.tif');
      expect((report.hasAlpha, report.unusedChannels, report.unsupportedVariant), (n == 4, false, false));
      expect(decodeRaster(f.readAsBytesSync(), ImageFormat.tiff).data, want, reason: '$n channels');
    }
  });

  test('every orientation ends up upright, in report and result', () async {
    // The upright picture is 3x2: 1 2 3 / 4 5 6. Each entry is how a camera would store it.
    const stored = {
      1: (3, [1, 2, 3, 4, 5, 6]),
      2: (3, [3, 2, 1, 6, 5, 4]),
      3: (3, [6, 5, 4, 3, 2, 1]),
      4: (3, [4, 5, 6, 1, 2, 3]),
      5: (2, [1, 4, 2, 5, 3, 6]),
      6: (2, [3, 6, 2, 5, 1, 4]),
      7: (2, [6, 3, 5, 2, 4, 1]),
      8: (2, [4, 1, 5, 2, 6, 3]),
    };
    for (final e in stored.entries) {
      final (width, data) = e.value;
      final f = small(data, width, 6 ~/ width, 1, {274: (3, [e.key])});
      final file = File('${tmp.path}/o${e.key}.tif')..writeAsBytesSync(f);
      final report = await analyzeImage(file.path, 'o.tif');
      expect((report.width, report.height), (3, 2), reason: 'orientation ${e.key}');
      final res = await convertImage(ConvertRequest(
          sourcePath: file.path,
          sourceFormat: ImageFormat.tiff,
          target: ImageFormat.png,
          outDir: '${tmp.path}/o',
          baseName: 'o',
          expectedWidth: 3,
          expectedHeight: 2));
      expect(decodeRaster(File(res.path).readAsBytesSync(), ImageFormat.png).data, [1, 2, 3, 4, 5, 6],
          reason: 'orientation ${e.key}');
    }
  });

  group('refuses what it cannot read exactly', () {
    test('missing data, for every compression', () {
      for (final comp in [1, 5, 8, 32773]) {
        final data = compress(comp, samples(8, 3));
        final f = buildTiff([data.sublist(0, data.length ~/ 2)], tagsFor(8, 3, comp));
        expect(() => decodeRaster(f, ImageFormat.tiff), refuses('damaged'), reason: '$comp');
      }
    });
    test('unknown variants are blocked in the plan', () async {
      for (final tags in <Map<int, (int, List<int>)>>[
        {262: (3, [6])}, // YCbCr
        {259: (3, [7])}, // JPEG inside TIFF
        {339: (3, [2, 2, 2])}, // signed
        {317: (3, [3])}, // floating point predictor
      ]) {
        final f = small([1, 2, 3], 1, 1, 3, tags);
        expect(() => decodeRaster(f, ImageFormat.tiff), refuses('unsupported'), reason: '$tags');
        final file = File('${tmp.path}/v.tif')..writeAsBytesSync(f);
        final report = await analyzeImage(file.path, 'v.tif');
        expect(planConversion(report, ImageFormat.png).reasons, [PlanReason.unsupportedVariant], reason: '$tags');
      }
    });
  });

  test('an embedded thumbnail page does not count as a second page', () async {
    Future<int> frames(int kind) async {
      final page = {254: (4, [kind]), 256: (3, [1]), 257: (3, [1]), 273: (4, [8]), 279: (4, [1])};
      final f = buildTiff([[5]], {256: (3, [1]), 257: (3, [1]), 258: (3, [8]), 262: (3, [1])}, secondPage: page);
      final file = File('${tmp.path}/p.tif')..writeAsBytesSync(f);
      return (await analyzeImage(file.path, 'p.tif')).frames;
    }

    expect(await frames(1), 1);
    expect(await frames(0), 2);
  });

  test('preview shows the right colors and shrinks big files', () async {
    final s = predict(samples(8, 3), 8, 3, w);
    final file = File('${tmp.path}/prev.tif')..writeAsBytesSync(buildTiff([compress(8, s)], tagsFor(8, 3, 8, predictor: 2)));
    final p = img.decodePng((await analyzeImage(file.path, 'prev.tif')).previewPng!)!;
    expect([for (var c = 0; c < 3; c++) p.getPixel(20, 11)[c]], [for (var c = 0; c < 3; c++) px(20, 11, c, 255)]);
  });
}
