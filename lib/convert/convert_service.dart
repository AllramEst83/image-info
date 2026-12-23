import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../core/format_detector.dart';
import '../core/worker.dart';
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
    this.orientation = 1,
    this.expectedWidth,
    this.expectedHeight,
  });
  final String sourcePath;
  final ImageFormat sourceFormat;
  final ImageFormat target;
  final String outDir;
  final String baseName;
  final double? dpiX, dpiY;

  /// EXIF orientation, applied to PNG and WebP. The JPEG and TIFF readers apply it themselves.
  final int orientation;

  /// Size shown to the user; a decode that disagrees is refused.
  final int? expectedWidth, expectedHeight;
}

class ConvertResult {
  ConvertResult(this.path, this.target, this.size, this.elapsed, this.width, this.height);
  final String path;
  final ImageFormat target;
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

/// Makes a name from another app or file system safe to use as a file name here.
String safeBaseName(String name) {
  var s = name.replaceAll(RegExp(r'[\x00-\x1F\x7F/\\:*?"<>|]'), '_').trim();
  s = s.replaceAll(RegExp(r'^\.+|[. ]+$'), '');
  if (s.length > 100) s = String.fromCharCodes(s.runes.take(80));
  return s.isEmpty ? 'image' : s;
}

/// A running conversion that can be cancelled.
class Conversion {
  Conversion(this._req) {
    result = _run();
  }
  final ConvertRequest _req;
  late final Future<ConvertResult> result;
  Worker<(String, int, int, int)>? _worker;
  bool _cancelled = false;

  void cancel() {
    _cancelled = true;
    _worker?.cancel();
  }

  Future<ConvertResult> _run() async {
    final sw = Stopwatch()..start();
    final pre = _req.sourceFormat == ImageFormat.heic ? await _decodeWithPlatform(_req) : null;
    if (_cancelled) throw WorkerException('cancelled');
    _worker = _start(_req, pre);
    final r = await _worker!.result;
    return ConvertResult(r.$1, _req.target, r.$2, sw.elapsed, r.$3, r.$4);
  }

  // Static, so the isolate gets only the request and not this object.
  static Worker<(String, int, int, int)> _start(ConvertRequest req, Raster? pre) => Worker(() => _work(req, pre));
}

/// Converts one file. Throws [ConvertException]; 'verify_failed' means the result did not
/// decode back to exactly the same pixels, in which case nothing is kept.
Future<ConvertResult> convertImage(ConvertRequest req) => Conversion(req).result;

/// HEIC has no pure-Dart decoder; Android's own codec (via dart:ui) can read it.
Future<Raster> _decodeWithPlatform(ConvertRequest req) async {
  final bytes = await File(req.sourcePath).readAsBytes();
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  final image = frame.image;
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!;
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
  var src = pre ??
      decodeRaster(await File(req.sourcePath).readAsBytes(), req.sourceFormat, dpiX: req.dpiX, dpiY: req.dpiY);
  if (req.sourceFormat == ImageFormat.png || req.sourceFormat == ImageFormat.webp) {
    src = applyOrientation(src, req.orientation)
      ..dpiX = req.dpiX
      ..dpiY = req.dpiY;
  }
  if ((req.expectedWidth ?? src.width) != src.width || (req.expectedHeight ?? src.height) != src.height) {
    throw ConvertException('unsupported');
  }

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
  if (!pixelsEqual(src, decodeRaster(out, req.target))) throw ConvertException('verify_failed');

  final base = '${req.outDir}${Platform.pathSeparator}${safeBaseName(req.baseName)}';
  final ext = extensionFor(req.target);
  final part = File('$base.$ext.part');
  try {
    await Directory(req.outDir).create(recursive: true);
    await part.writeAsBytes(out, flush: true);
    // A full disk can cut a file short without an error, so check what really got stored.
    if (!_same(await part.readAsBytes(), out)) throw ConvertException('write_failed');
    var path = '$base.$ext';
    for (var i = 1; await File(path).exists(); i++) {
      path = '$base ($i).$ext';
    }
    await part.rename(path);
    return (path, out.length, src.width, src.height);
  } on FileSystemException {
    throw ConvertException('write_failed');
  } finally {
    if (await part.exists()) await part.delete();
  }
}

bool _same(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
