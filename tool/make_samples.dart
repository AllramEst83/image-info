// Generates sample images for manual testing: dart run tool/make_samples.dart <outDir>
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../test/helpers.dart';

void main(List<String> args) {
  final out = args.first;
  Directory(out).createSync(recursive: true);
  File('$out/sample.png').writeAsBytesSync(buildPng(w: 3508, h: 4961));
  final tif = img.Image(width: 1800, height: 1200, numChannels: 4);
  for (final p in tif) {
    p.setRgba((p.x * 255) ~/ 1800, (p.y * 255) ~/ 1200, 128, 255);
  }
  File('$out/sample.tif').writeAsBytesSync(Uint8List.fromList(img.encodeTiff(tif)));
  File('$out/sample.psd').writeAsBytesSync(buildPsd(1200, 1600, [
    TestLayer('Paper', 0, 0, 1200, 1600, [240, 230, 200]),
    TestLayer('</Layer group>', 0, 0, 0, 0, [0, 0, 0], divider: 3),
    TestLayer('Sketch', 100, 200, 700, 900, [40, 40, 60]),
    TestLayer('Colour', 300, 400, 1000, 1400, [200, 60, 60]),
    TestLayer('Characters', 0, 0, 0, 0, [0, 0, 0], divider: 1, uni: 'Characters ✎'),
    TestLayer('Highlights', 500, 500, 900, 900, [255, 255, 255]),
  ], bg: [200, 120, 80]));
}
