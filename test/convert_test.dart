import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:imageinfo/convert/convert_service.dart';
import 'package:imageinfo/convert/decode.dart';
import 'package:imageinfo/convert/plan.dart';
import 'package:imageinfo/convert/raster.dart';
import 'package:imageinfo/convert/writers.dart';
import 'package:imageinfo/core/format_detector.dart';
import 'package:imageinfo/metadata/metadata_service.dart';

late Directory tmp;

/// Deterministic test picture. [alpha]: 0 none, 1 binary, 2 smooth (semi-transparent).
Raster make({int w = 67, int h = 41, int bits = 8, int channels = 4, int alpha = 2, int colors = 0}) {
  final bps = bits ~/ 8;
  final d = Uint8List(w * h * channels * bps);
  int put(int i, int v) {
    // v in 0..255 -> sample
    if (bps == 1) {
      d[i] = v;
    } else {
      final s = v * 257 + (v & 7);
      d[i * 2] = s >> 8;
      d[i * 2 + 1] = s & 0xFF;
    }
    return 0;
  }

  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final o = (y * w + x) * channels;
      var r = (x * 7 + y * 3) & 255, g = (x * 2 + y * 5) & 255, b = (x * y) & 255;
      if (colors > 0) {
        r = ((x + y) % colors) * 3 & 255;
        g = ((x + y) % colors) * 5 & 255;
        b = ((x + y) % colors) * 11 & 255;
      }
      final a = switch (alpha) { 0 => 255, 1 => (x < 10 ? 0 : 255), _ => (x * 255 ~/ (w - 1)) };
      if (channels <= 2) {
        put(o, r);
        if (channels == 2) put(o + 1, a);
      } else {
        put(o, r);
        put(o + 1, g);
        put(o + 2, b);
        if (channels == 4) put(o + 3, a);
      }
    }
  }
  return Raster(width: w, height: h, bits: bits, channels: channels, data: d, dpiX: 300, dpiY: 300);
}

Uint8List encode(ImageFormat f, Raster r) => switch (f) {
      ImageFormat.png => encodePngBytes(r),
      ImageFormat.tiff => encodeTiffBytes(r),
      ImageFormat.psd => encodePsdBytes(r),
      ImageFormat.webp => encodeWebpBytes(r),
      ImageFormat.bmp => encodeBmpBytes(r),
      ImageFormat.gif => encodeGifBytes(r),
      _ => throw ArgumentError(f),
    };

const writable = [ImageFormat.png, ImageFormat.tiff, ImageFormat.psd, ImageFormat.webp, ImageFormat.bmp, ImageFormat.gif];

void main() {
  setUpAll(() => tmp = Directory.systemTemp.createTempSync('imageinfo_conv'));
  tearDownAll(() => tmp.deleteSync(recursive: true));

  group('each writer round-trips exactly', () {
    final cases = <String, Raster>{
      'rgba8': make(),
      'rgb8': make(channels: 3, alpha: 0),
      'gray8': make(channels: 1, alpha: 0),
      'graya8': make(channels: 2),
    };
    for (final f in [ImageFormat.png, ImageFormat.tiff, ImageFormat.psd, ImageFormat.webp, ImageFormat.bmp]) {
      for (final e in cases.entries) {
        test('${f.label} ${e.key}', () {
          final bytes = encode(f, e.value);
          expect(detectFormat(bytes), f);
          final back = decodeRaster(bytes, f);
          expect(pixelsEqual(e.value, back), isTrue);
        });
      }
    }
    for (final f in [ImageFormat.png, ImageFormat.tiff, ImageFormat.psd]) {
      for (final ch in [1, 2, 3, 4]) {
        test('${f.label} 16-bit $ch channels', () {
          final r = make(bits: 16, channels: ch);
          final back = decodeRaster(encode(f, r), f);
          expect(back.bits, 16);
          expect(pixelsEqual(r, back), isTrue);
        });
      }
    }
    test('GIF with <=256 colours and binary alpha', () {
      final r = make(channels: 4, alpha: 1, colors: 100);
      expect(pixelsEqual(r, decodeRaster(encodeGifBytes(r), ImageFormat.gif)), isTrue);
    });
    test('GIF refuses photos and soft alpha', () {
      expect(() => encodeGifBytes(make(alpha: 0)), throwsA(isA<ConvertException>()));
      expect(() => encodeGifBytes(make(colors: 50)), throwsA(isA<ConvertException>()));
    });
  });

  test('resolution and ICC survive PNG, TIFF and PSD', () async {
    final fakeIcc = Uint8List.fromList(List.generate(300, (i) => i & 255));
    for (final f in [ImageFormat.png, ImageFormat.tiff, ImageFormat.psd]) {
      final r = make(channels: 3, alpha: 0)..icc = fakeIcc;
      final bytes = encode(f, r);
      final back = decodeRaster(bytes, f);
      expect(back.icc, fakeIcc, reason: f.label);
      final file = File('${tmp.path}/meta.${extensionFor(f)}')..writeAsBytesSync(bytes);
      final report = await analyzeImage(file.path, 'meta');
      expect(report.dpiX, closeTo(300, 0.5), reason: f.label);
    }
  });

  group('file to file conversion with verification', () {
    // Every writable source against every other writable target.
    for (final from in [ImageFormat.png, ImageFormat.tiff, ImageFormat.psd, ImageFormat.webp, ImageFormat.bmp]) {
      for (final to in writable) {
        if (from == to) continue;
        test('${from.label} -> ${to.label}', () async {
          final soft = to == ImageFormat.gif ? make(alpha: 1, colors: 60) : make();
          final src = File('${tmp.path}/in_${from.name}_${to.name}.${extensionFor(from)}')
            ..writeAsBytesSync(encode(from, soft));
          final res = await convertImage(ConvertRequest(
            sourcePath: src.path,
            sourceFormat: from,
            target: to,
            outDir: '${tmp.path}/out',
            baseName: 'x_${from.name}',
            dpiX: 300,
            dpiY: 300,
          ));
          expect(File(res.path).existsSync(), isTrue);
          expect((res.width, res.height), (67, 41));
          // The produced file is a valid image of the target type.
          final report = await analyzeImage(res.path, 'out');
          expect(report.format, to);
          expect((report.width, report.height), (67, 41));
        });
      }
    }
    test('16-bit PSD -> 16-bit PNG and TIFF', () async {
      final r = make(bits: 16, channels: 4);
      final src = File('${tmp.path}/d16.psd')..writeAsBytesSync(encodePsdBytes(r));
      for (final to in [ImageFormat.png, ImageFormat.tiff]) {
        final res = await convertImage(ConvertRequest(
            sourcePath: src.path, sourceFormat: ImageFormat.psd, target: to, outDir: '${tmp.path}/out16', baseName: 'd'));
        final back = decodeRaster(File(res.path).readAsBytesSync(), to);
        expect(back.bits, 16);
        expect(pixelsEqual(r, back), isTrue);
      }
    });
    test('existing output name is not overwritten', () async {
      final src = File('${tmp.path}/dup.png')..writeAsBytesSync(encodePngBytes(make()));
      ConvertRequest rq() => ConvertRequest(
          sourcePath: src.path, sourceFormat: ImageFormat.png, target: ImageFormat.tiff, outDir: '${tmp.path}/dup', baseName: 'a');
      final a = await convertImage(rq());
      final b = await convertImage(rq());
      expect(a.path, isNot(b.path));
    });
  });

  group('planning', () {
    test('rules', () async {
      Future<TargetPlan> plan(Raster r, ImageFormat from, ImageFormat to) async {
        final f = File('${tmp.path}/plan_${from.name}.${extensionFor(from)}')..writeAsBytesSync(encode(from, r));
        return planConversion(await analyzeImage(f.path, 'p'), to);
      }

      final rgba16 = make(bits: 16);
      expect((await plan(rgba16, ImageFormat.png, ImageFormat.png)).status, PlanStatus.blocked); // same
      expect((await plan(rgba16, ImageFormat.png, ImageFormat.bmp)).status, PlanStatus.blocked); // 16-bit
      expect((await plan(rgba16, ImageFormat.png, ImageFormat.tiff)).canConvert, isTrue);
      expect((await plan(make(), ImageFormat.png, ImageFormat.jpeg)).status, PlanStatus.blocked); // lossy
      expect((await plan(make(), ImageFormat.png, ImageFormat.webp)).canConvert, isTrue);
    });
  });
}
