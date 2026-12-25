import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../convert/tiff_reader.dart';
import '../core/format_detector.dart';
import '../core/resample.dart';
import '../core/worker.dart';
import 'extractors/jpeg_extractor.dart';
import 'extractors/png_extractor.dart';
import 'extractors/psd_extractor.dart';
import 'extractors/psd_layers.dart';
import 'extractors/simple_extractors.dart';
import 'extractors/tiff_extractor.dart';
import 'model.dart';

class UnsupportedImageException implements Exception {
  UnsupportedImageException(this.reason);
  final String reason; // 'unknown' | 'empty' | 'damaged'
}

/// Analyzes [path] in a background isolate.
Future<ImageReport> analyzeImage(String path, String name) => startAnalysis(path, name).result;

/// Like [analyzeImage], but can be cancelled. The time limit is a last resort against files
/// that send a parser into an endless loop.
Worker<ImageReport> startAnalysis(String path, String name) =>
    Worker(() => _analyze(path, name), timeout: const Duration(seconds: 90));

Future<ImageReport> _analyze(String path, String name) async {
  final file = File(path);
  final bytes = await file.readAsBytes();
  if (bytes.isEmpty) throw UnsupportedImageException('empty');
  final format = detectFormat(bytes);
  if (format == ImageFormat.unknown) throw UnsupportedImageException('unknown');
  final stat = await file.stat();

  final ex = Extraction();
  var layers = <LayerNode>[];
  Uint8List? preview;
  int? psdDepth, psdMode;

  // Each extractor fills [ex] as it goes, so a damaged file still shows what was readable.
  try {
    switch (format) {
      case ImageFormat.png:
        await extractPng(bytes, ex);
      case ImageFormat.jpeg:
        await extractJpeg(bytes, ex);
      case ImageFormat.gif:
        extractGif(bytes, ex);
      case ImageFormat.bmp:
        extractBmp(bytes, ex);
      case ImageFormat.webp:
        await extractWebp(bytes, ex);
      case ImageFormat.heic:
        await extractHeic(bytes, ex);
      case ImageFormat.tiff:
        await extractTiff(bytes, ex);
      case ImageFormat.psd:
        final r = await parsePsd(bytes, ex);
        layers = r.layers;
        preview = r.preview;
        psdDepth = r.depth;
        psdMode = r.mode;
        if (preview == null && !ex.noComposite && !ex.warnings.contains('psb')) ex.warnings.add('preview_failed');
      case ImageFormat.unknown:
        break;
    }
  } catch (_) {
    if (ex.width == null || ex.height == null) throw UnsupportedImageException('damaged');
    ex.warnings.add('damaged');
  }
  if (format == ImageFormat.tiff) {
    preview = _tiffPreview(bytes, ex);
    if (preview == null) ex.warnings.add('preview_failed');
  }

  // Report the size as people see the picture. HEIC keeps its rotation elsewhere.
  if (ex.orientation >= 5 && format != ImageFormat.heic && format != ImageFormat.psd) {
    final w = ex.width, dx = ex.dpiX;
    ex.width = ex.height;
    ex.height = w;
    ex.dpiX = ex.dpiY;
    ex.dpiY = dx;
  }

  // File + derived groups.
  final fileGroup = MetadataGroup(GroupId.file)
    ..add('file_name', name)
    ..add('format', format.label)
    ..add('mime', format.mime)
    ..add('file_size', bytes.length, kind: EntryKind.bytes)
    ..add('file_modified', stat.modified.toIso8601String(), kind: EntryKind.dateTime);

  final imageGroup = ex.group(GroupId.image);
  final w = ex.width, h = ex.height;
  if (w != null && h != null && w > 0 && h > 0) {
    imageGroup.entries.insertAll(0, [
      MetadataEntry('dimensions', '$w × $h px'),
      MetadataEntry('megapixels', (w * h / 1e6).toStringAsFixed(w * h < 1e6 ? 2 : 1)),
      MetadataEntry('aspect', _aspect(w, h)),
    ]);
  }

  final res = ex.group(GroupId.resolution);
  final dx = ex.dpiX, dy = ex.dpiY;
  if (dx != null || dy != null) {
    final x = dx ?? dy!, y = dy ?? dx!;
    res.add('dpi', '${_fmtDpi(x)} × ${_fmtDpi(y)}');
  }

  final order = GroupId.values;
  final groups = <MetadataGroup>[
    fileGroup,
    for (final id in order.skip(1))
      if (ex.groups[id] != null && ex.groups[id]!.entries.isNotEmpty) ex.groups[id]!,
  ];

  return ImageReport(
    path: path,
    name: name,
    size: bytes.length,
    format: format,
    modified: stat.modified,
    width: w,
    height: h,
    dpiX: ex.dpiX,
    dpiY: ex.dpiY,
    groups: groups,
    layers: layers,
    previewPng: preview,
    warnings: ex.warnings,
    psdDepth: psdDepth,
    psdMode: psdMode,
    bitDepth: ex.bitDepth,
    hasAlpha: ex.hasAlpha,
    colorModel: ex.colorModel,
    frames: ex.frames,
    orientation: ex.orientation,
    noComposite: ex.noComposite,
    unsupportedVariant: ex.unsupportedVariant,
    unusedChannels: ex.unusedChannels,
    specialColor: ex.specialColor,
  );
}

/// Preview of the first TIFF page, or null if it can't be shown correctly.
Uint8List? _tiffPreview(Uint8List b, Extraction ex) {
  try {
    final t = TiffLayout.parse(b);
    final full = t.width * t.height * (t.colorSamples + 1) * (t.bits == 16 ? 2 : 1);
    var step = 1;
    while (full ~/ (step * step) > 120 * 1024 * 1024) {
      step++; // skip pixels instead of holding a huge picture in memory
    }
    return decodeTiff(b, strict: false, step: step).previewPng(1600);
  } catch (_) {
    // Fall through: JPEG-compressed, CMYK and other variants only the package can read.
  }
  try {
    final v = ex.group(GroupId.image).entries;
    String? entry(String id) => v.where((e) => e.id == id).firstOrNull?.value;
    final pixels = (ex.width ?? 0) * (ex.height ?? 0);
    // The package gets these wrong without an error; no preview is better than a wrong one.
    final unreliable = entry('predictor') != null ||
        entry('planar') == 'Separate planes' ||
        ((ex.bitDepth ?? 8) == 16 && b[0] == 0x4D);
    if (unreliable || pixels > 50000000) return null;
    final decoded = img.decodeTiff(b);
    if (decoded == null) return null;
    final (w, h) = fitSize(decoded.width, decoded.height, 1600);
    final small = w == decoded.width
        ? decoded
        : img.copyResize(decoded, width: w, height: h, interpolation: img.Interpolation.average);
    return img.encodePng(small, level: 3);
  } catch (_) {
    return null;
  }
}

String _fmtDpi(double v) => (v - v.roundToDouble()).abs() < 0.05 ? '${v.round()}' : v.toStringAsFixed(1);

String _aspect(int w, int h) {
  int gcd(int a, int b) => b == 0 ? a : gcd(b, a % b);
  final g = gcd(w, h);
  final rw = w ~/ g, rh = h ~/ g;
  final ratio = (w / h).toStringAsFixed(3);
  return (rw > 50 || rh > 50) ? ratio : '$rw:$rh ($ratio)';
}

/// Renders layer thumbnails in a background isolate.
Worker<Map<int, Uint8List>> loadLayerThumbnails(String path, List<LayerNode> layers, int depth, int mode) {
  final flat = <LayerNode>[];
  void walk(List<LayerNode> ls) {
    for (final l in ls) {
      if (l.kind == LayerKind.group) {
        walk(l.children);
      } else {
        flat.add(l);
      }
    }
  }

  walk(layers);
  return _thumbnailWorker(path, flat, depth, mode);
}

/// Reads the pixels of all layers for the preview, in a background isolate.
Worker<LayerPixelSet> loadLayerPixels(ImageReport r) =>
    _pixelWorker(r.path, r.layers, r.width!, r.height!, r.psdDepth!, r.psdMode!);

Worker<LayerPixelSet> _pixelWorker(String path, List<LayerNode> layers, int w, int h, int depth, int mode) =>
    Worker(() => renderLayerPixels(path, layers, w, h, depth, mode));

// Separate function: the isolate should only receive these four values.
Worker<Map<int, Uint8List>> _thumbnailWorker(String path, List<LayerNode> flat, int depth, int mode) =>
    Worker(() => renderLayerThumbnails(path, flat, depth, mode));
