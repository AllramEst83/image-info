import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:imageinfo/core/format_detector.dart';
import 'package:imageinfo/metadata/metadata_service.dart';
import 'package:imageinfo/metadata/model.dart';
import 'package:imageinfo/print/print_calculator.dart';

import 'helpers.dart';

late Directory tmp;

Future<File> write(String name, Uint8List bytes) async {
  final f = File('${tmp.path}/$name');
  await f.writeAsBytes(bytes);
  return f;
}

String? entry(ImageReport r, GroupId g, String id, {String? label}) => r.groups
    .where((x) => x.id == g)
    .expand((x) => x.entries)
    .where((e) => e.id == id && (label == null || e.label == label))
    .firstOrNull
    ?.value;

void main() {
  setUpAll(() => tmp = Directory.systemTemp.createTempSync('imageinfo_test'));
  tearDownAll(() => tmp.deleteSync(recursive: true));

  test('format detection uses magic bytes', () {
    expect(detectFormat(buildPng()), ImageFormat.png);
    expect(detectFormat(buildPsd(2, 2, [])), ImageFormat.psd);
    expect(detectFormat(Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12])), ImageFormat.unknown);
  });

  test('print math', () {
    const t = DpiThresholds(300, 200, 150);
    PrintResult a4(int w, int h, FitMode m) => evaluate(
        imgW: w, imgH: h, name: 'A4', paperWmm: 210, paperHmm: 297, mode: m, thresholds: t);
    expect(a4(2480, 3508, FitMode.fill).rating, Rating.excellent);
    expect(a4(2480, 3508, FitMode.fill).exactAspect, isTrue);
    expect(a4(1240, 1754, FitMode.fill).rating, Rating.fair); // ~150 dpi
    expect(a4(600, 800, FitMode.fill).rating, Rating.poor);
    // Landscape image gets the landscape paper orientation.
    final land = a4(3508, 2480, FitMode.fill);
    expect(land.widthMm, closeTo(297, 0.01));
    // Square image on A4: fill crops, fit leaves borders; fit DPI >= fill DPI.
    final fill = a4(3000, 3000, FitMode.fill), fit = a4(3000, 3000, FitMode.fit);
    expect(fill.cropPercent, greaterThan(20));
    expect(fit.borderPercent, greaterThan(20));
    expect(fit.dpi, greaterThanOrEqualTo(fill.dpi));
  });

  test('PNG: size, dpi, text chunks', () async {
    final f = await write('a.png', buildPng());
    final r = await analyzeImage(f.path, 'a.png');
    expect(r.format, ImageFormat.png);
    expect((r.width, r.height), (64, 32));
    expect(r.dpiX, closeTo(300, 0.1));
    expect(entry(r, GroupId.authoring, 'software'), 'Krita 5.2');
    expect(entry(r, GroupId.text, 'raw', label: 'Mood'), 'calm');
    expect(entry(r, GroupId.image, 'aspect'), startsWith('2:1'));
  });

  test('TIFF: dimensions and generated preview', () async {
    final src = img.Image(width: 10, height: 20, numChannels: 4);
    final f = await write('a.tif', Uint8List.fromList(img.encodeTiff(src)));
    final r = await analyzeImage(f.path, 'a.tif');
    expect(r.format, ImageFormat.tiff);
    expect((r.width, r.height), (10, 20));
    expect(entry(r, GroupId.image, 'channels'), '4');
    expect(r.previewPng, isNotNull);
  });

  test('JPEG: dimensions', () async {
    final src = img.Image(width: 33, height: 17);
    final f = await write('a.jpg', Uint8List.fromList(img.encodeJpg(src)));
    final r = await analyzeImage(f.path, 'a.jpg');
    expect(r.format, ImageFormat.jpeg);
    expect((r.width, r.height), (33, 17));
    expect(entry(r, GroupId.image, 'color_mode'), 'YCbCr');
  });

  test('unsupported file is rejected', () async {
    final f = await write('x.bin', Uint8List.fromList(List.filled(64, 7)));
    expect(analyzeImage(f.path, 'x.bin'), throwsA(isA<UnsupportedImageException>()));
  });

  test('PSD: header, dpi, layer tree, thumbnails, composite', () async {
    final bytes = buildPsd(4, 4, [
      TestLayer('Background', 0, 0, 4, 4, [255, 0, 0]),
      TestLayer('</Layer group>', 0, 0, 0, 0, [0, 0, 0], divider: 3),
      TestLayer('Inner', 1, 1, 3, 3, [0, 255, 0]),
      TestLayer('Group 1', 0, 0, 0, 0, [0, 0, 0], divider: 1, uni: 'Gruppé'),
    ]);
    final f = await write('a.psd', bytes);
    final r = await analyzeImage(f.path, 'a.psd');
    expect(r.format, ImageFormat.psd);
    expect((r.width, r.height), (4, 4));
    expect(r.dpiX, closeTo(300, 0.01));
    expect(entry(r, GroupId.image, 'color_mode'), 'RGB');
    expect(entry(r, GroupId.image, 'layers'), '2');
    expect(entry(r, GroupId.image, 'groups'), '1');

    expect(r.layers.map((l) => l.name), ['Gruppé', 'Background']);
    final group = r.layers.first;
    expect(group.kind, LayerKind.group);
    expect(group.children.map((l) => l.name), ['Inner']);
    expect(r.layerCount, 3);

    // Composite preview decoded from the merged image data.
    final prev = img.decodePng(r.previewPng!)!;
    final p = prev.getPixel(0, 0);
    expect((p.r, p.g, p.b), (10, 20, 30));

    final thumbs = await loadLayerThumbnails(r.path, r.layers, r.psdDepth!, r.psdMode!).result;
    final inner = group.children.first;
    final t = img.decodePng(thumbs[inner.index]!)!;
    expect((t.width, t.height), (2, 2));
    final c = t.getPixel(0, 0);
    expect((c.r, c.g, c.b, c.a), (0, 255, 0, 255));
    expect(thumbs.containsKey(group.index), isFalse); // groups have no pixels
  });
}
