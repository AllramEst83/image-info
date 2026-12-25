import 'dart:math' as math;

enum PaperSet { iso, us, photo }

enum Rating { excellent, good, fair, poor }

enum FitMode { fill, fit }

enum Units { metric, imperial }

class PaperSize {
  const PaperSize(this.name, this.widthMm, this.heightMm, this.set, {this.named = true});

  /// A size without a name of its own. [name] only identifies it: it is shown as a size
  /// in the unit from Settings (see `paperTitle`).
  const PaperSize.bySize(String name, double widthMm, double heightMm, PaperSet set)
      : this(name, widthMm, heightMm, set, named: false);

  final String name;
  final bool named;
  final double widthMm, heightMm; // portrait
  final PaperSet set;
  String get id => '${set.name}:$name';
}

const _in = 25.4;

const List<PaperSize> allPapers = [
  PaperSize('A6', 105, 148, PaperSet.iso),
  PaperSize('A5', 148, 210, PaperSet.iso),
  PaperSize('A4', 210, 297, PaperSet.iso),
  PaperSize('A3', 297, 420, PaperSet.iso),
  PaperSize('A2', 420, 594, PaperSet.iso),
  PaperSize('A1', 594, 841, PaperSet.iso),
  PaperSize('A0', 841, 1189, PaperSet.iso),
  PaperSize.bySize('4×6 in', 4 * _in, 6 * _in, PaperSet.us),
  PaperSize.bySize('5×7 in', 5 * _in, 7 * _in, PaperSet.us),
  PaperSize.bySize('8×10 in', 8 * _in, 10 * _in, PaperSet.us),
  PaperSize('Letter', 8.5 * _in, 11 * _in, PaperSet.us),
  PaperSize.bySize('11×14 in', 11 * _in, 14 * _in, PaperSet.us),
  PaperSize('Tabloid', 11 * _in, 17 * _in, PaperSet.us),
  PaperSize.bySize('12×18 in', 12 * _in, 18 * _in, PaperSet.us),
  PaperSize.bySize('16×20 in', 16 * _in, 20 * _in, PaperSet.us),
  PaperSize.bySize('18×24 in', 18 * _in, 24 * _in, PaperSet.us),
  PaperSize.bySize('24×36 in', 24 * _in, 36 * _in, PaperSet.us),
  PaperSize.bySize('10×15 cm', 100, 150, PaperSet.photo),
  PaperSize.bySize('13×18 cm', 130, 180, PaperSet.photo),
  PaperSize.bySize('20×20 cm', 200, 200, PaperSet.photo),
  PaperSize.bySize('20×30 cm', 200, 300, PaperSet.photo),
  PaperSize.bySize('30×30 cm', 300, 300, PaperSet.photo),
  PaperSize.bySize('30×40 cm', 300, 400, PaperSet.photo),
  PaperSize.bySize('40×50 cm', 400, 500, PaperSet.photo),
  PaperSize.bySize('50×70 cm', 500, 700, PaperSet.photo),
  PaperSize.bySize('70×100 cm', 700, 1000, PaperSet.photo),
];

class DpiThresholds {
  const DpiThresholds(this.excellent, this.good, this.fair);
  final int excellent, good, fair;

  /// Rounds first so e.g. A4 at 2480 px (299.96 DPI) counts as 300.
  Rating rate(double dpi) {
    dpi = dpi.roundToDouble();
    if (dpi >= excellent) return Rating.excellent;
    if (dpi >= good) return Rating.good;
    if (dpi >= fair) return Rating.fair;
    return Rating.poor;
  }
}

class PrintResult {
  const PrintResult({
    required this.name,
    required this.widthMm,
    required this.heightMm,
    required this.dpi,
    required this.rating,
    required this.cropPercent,
    required this.borderPercent,
    this.named = true,
  });

  /// Identifies the size. Show it through `paperTitle`: it may contain a unit.
  final String name;

  /// False when the paper has no name of its own, only a size.
  final bool named;
  final double widthMm, heightMm; // oriented to match the image
  final double dpi;
  final Rating rating;

  /// Share of the image that gets cut off (fill mode).
  final double cropPercent;

  /// Share of the paper left blank (fit mode).
  final double borderPercent;

  bool get exactAspect => cropPercent < 0.5 && borderPercent < 0.5;
}

/// Effective resolution when printing [imgW]x[imgH] px on a [paperW]x[paperH] mm sheet.
PrintResult evaluate({
  required int imgW,
  required int imgH,
  required String name,
  required double paperWmm,
  required double paperHmm,
  required FitMode mode,
  required DpiThresholds thresholds,
  bool named = true,
}) {
  final landscape = imgW >= imgH;
  final pw = (landscape ? math.max(paperWmm, paperHmm) : math.min(paperWmm, paperHmm)) / _in;
  final ph = (landscape ? math.min(paperWmm, paperHmm) : math.max(paperWmm, paperHmm)) / _in;
  final dpiW = imgW / pw;
  final dpiH = imgH / ph;
  // Fill: image must cover the paper (limited by the smaller ratio, edges cropped).
  // Fit: whole image inside the paper (limited by the larger ratio, borders appear).
  final dpi = mode == FitMode.fill ? math.min(dpiW, dpiH) : math.max(dpiW, dpiH);
  final imgArea = (imgW / dpi) * (imgH / dpi);
  final paperArea = pw * ph;
  final crop = mode == FitMode.fill ? (1 - paperArea / imgArea) * 100 : 0.0;
  final border = mode == FitMode.fit ? (1 - imgArea / paperArea) * 100 : 0.0;
  return PrintResult(
    name: name,
    named: named,
    widthMm: pw * _in,
    heightMm: ph * _in,
    dpi: dpi,
    rating: thresholds.rate(dpi),
    cropPercent: crop.clamp(0, 100),
    borderPercent: border.clamp(0, 100),
  );
}

/// Largest print size in mm at [dpi].
(double, double) maxSizeMm(int imgW, int imgH, int dpi) => (imgW / dpi * _in, imgH / dpi * _in);
