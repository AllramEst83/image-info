import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../core/format_detector.dart';
import 'extractors/jpeg_extractor.dart';
import 'extractors/png_extractor.dart';
import 'extractors/psd_extractor.dart';
import 'extractors/simple_extractors.dart';
import 'extractors/tiff_extractor.dart';
import 'model.dart';

class UnsupportedImageException implements Exception {
  UnsupportedImageException(this.reason);
  final String reason; // 'unknown' | 'empty'
}

/// Analyzes [path] in a background isolate.
Future<ImageReport> analyzeImage(String path, String name) {
  return Isolate.run(() => _analyze(path, name));
}

Future<ImageReport> _analyze(String path, String name) async {
  final file = File(path);
  final bytes = await file.readAsBytes();
  if (bytes.isEmpty) throw UnsupportedImageException('empty');
  final format = detectFormat(bytes);
  if (format == ImageFormat.unknown) throw UnsupportedImageException('unknown');
  final stat = await file.stat();

  var ex = Extraction();
  var layers = <LayerNode>[];
  Uint8List? preview;
  int? psdDepth, psdMode;

  switch (format) {
    case ImageFormat.png:
      ex = await extractPng(bytes);
    case ImageFormat.jpeg:
      ex = await extractJpeg(bytes);
    case ImageFormat.gif:
      ex = extractGif(bytes);
    case ImageFormat.bmp:
      ex = extractBmp(bytes);
    case ImageFormat.webp:
      ex = await extractWebp(bytes);
    case ImageFormat.heic:
      ex = await extractHeic(bytes);
    case ImageFormat.tiff:
      ex = await extractTiff(bytes);
      if (bytes.length > 200 * 1024 * 1024) {
        ex.warnings.add('preview_skipped');
      } else {
        try {
          final decoded = img.decodeTiff(bytes);
          if (decoded != null) {
            final big = decoded.width > decoded.height ? decoded.width : decoded.height;
            final small = big > 1600
                ? img.copyResize(decoded,
                    width: decoded.width >= decoded.height ? 1600 : null,
                    height: decoded.height > decoded.width ? 1600 : null,
                    interpolation: img.Interpolation.average)
                : decoded;
            preview = Uint8List.fromList(img.encodePng(small, level: 3));
          } else {
            ex.warnings.add('preview_failed');
          }
        } catch (_) {
          ex.warnings.add('preview_failed');
        }
      }
    case ImageFormat.psd:
      final r = await parsePsd(bytes);
      ex = r.extraction;
      layers = r.layers;
      preview = r.preview;
      psdDepth = r.depth;
      psdMode = r.mode;
      if (preview == null) ex.warnings.add('preview_failed');
    case ImageFormat.unknown:
      break;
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
  );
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
Future<Map<int, Uint8List>> loadLayerThumbnails(String path, List<LayerNode> layers, int depth, int mode) {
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
  return Isolate.run(() => renderLayerThumbnails(path, flat, depth, mode));
}
