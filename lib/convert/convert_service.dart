import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../core/format_detector.dart';
import 'decode.dart';
import 'raster.dart';
import 'writers.dart';

class ConvertRequest {
  ConvertRequest({
    required this.sourcePath,
    required this.sourceFormat,
    required this.target,
    required this.outDir,
    required this.baseName,
    this.dpiX,
    this.dpiY,
  });
  final String sourcePath;
  final ImageFormat sourceFormat;
  final ImageFormat target;
  final String outDir;
  final String baseName;
  final double? dpiX, dpiY;
}

class ConvertResult {
  ConvertResult(this.path, this.size, this.elapsed, this.width, this.height);
  final String path;
  final int size;
  final Duration elapsed;
  final int width, height;
}

String extensionFor(ImageFormat f) => switch (f) {
      ImageFormat.png => 'png',
      ImageFormat.tiff => 'tif',
      ImageFormat.psd => 'psd',
      ImageFormat.webp => 'webp',
      ImageFormat.bmp => 'bmp',
      ImageFormat.gif => 'gif',
      ImageFormat.jpeg => 'jpg',
      ImageFormat.heic => 'heic',
      ImageFormat.unknown => 'bin',
    };

/// Converts one file. Throws [ConvertException] ('verify_failed' if the written file
/// does not decode back to exactly the same pixels, in which case it is deleted).
Future<ConvertResult> convertImage(ConvertRequest req) async {
  final sw = Stopwatch()..start();
  Raster? pre;
  if (req.sourceFormat == ImageFormat.heic) {
    pre = await _decodeWithPlatform(req);
  }
  final r = await Isolate.run(() => _work(req, pre));
  sw.stop();
  return ConvertResult(r.$1, r.$2, sw.elapsed, r.$3, r.$4);
}

/// HEIC has no pure-Dart decoder; Android's own codec (via dart:ui) can read it.
Future<Raster> _decodeWithPlatform(ConvertRequest req) async {
  final bytes = await File(req.sourcePath).readAsBytes();
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  final image = frame.image;
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final rgba = data.buffer.asUint8List();
  final w = image.width, h = image.height;
  image.dispose();
  codec.dispose();
  var opaque = true;
  for (var i = 3; i < rgba.length; i += 4) {
    if (rgba[i] != 255) {
      opaque = false;
      break;
    }
  }
  if (opaque) {
    final rgb = Uint8List(w * h * 3);
    for (var i = 0, o = 0; i < rgba.length; i += 4) {
      rgb[o++] = rgba[i];
      rgb[o++] = rgba[i + 1];
      rgb[o++] = rgba[i + 2];
    }
    return Raster(width: w, height: h, bits: 8, channels: 3, data: rgb, dpiX: req.dpiX, dpiY: req.dpiY);
  }
  return Raster(
      width: w, height: h, bits: 8, channels: 4, data: Uint8List.fromList(rgba), dpiX: req.dpiX, dpiY: req.dpiY);
}

Future<(String, int, int, int)> _work(ConvertRequest req, Raster? pre) async {
  final src = pre ?? decodeRaster(await File(req.sourcePath).readAsBytes(), req.sourceFormat, dpiX: req.dpiX, dpiY: req.dpiY);

  final Uint8List out = switch (req.target) {
    ImageFormat.png => encodePngBytes(src),
    ImageFormat.tiff => encodeTiffBytes(src),
    ImageFormat.psd => encodePsdBytes(src),
    ImageFormat.webp => encodeWebpBytes(src),
    ImageFormat.bmp => encodeBmpBytes(src),
    ImageFormat.gif => encodeGifBytes(src),
    _ => throw ConvertException('failed'),
  };

  // Decode what we wrote and compare with the source: lossless means identical pixels.
  final back = decodeRaster(out, req.target);
  if (!pixelsEqual(src, back)) throw ConvertException('verify_failed');

  await Directory(req.outDir).create(recursive: true);
  final ext = extensionFor(req.target);
  var path = '${req.outDir}${Platform.pathSeparator}${req.baseName}.$ext';
  for (var i = 1; await File(path).exists(); i++) {
    path = '${req.outDir}${Platform.pathSeparator}${req.baseName} ($i).$ext';
  }
  await File(path).writeAsBytes(out, flush: true);
  return (path, out.length, src.width, src.height);
}
