import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../print/print_calculator.dart';

String formatBytes(num bytes, String locale) {
  if (bytes < 1024) return '${NumberFormat.decimalPattern(locale).format(bytes)} B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  final i = math.min((math.log(bytes) / math.log(1024)).floor(), units.length);
  final v = bytes / math.pow(1024, i);
  return '${NumberFormat('#,##0.##', locale).format(v)} ${units[i - 1]}'
      ' (${NumberFormat.decimalPattern(locale).format(bytes)} B)';
}

String formatBytesShort(num bytes, String locale) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  final i = math.min((math.log(bytes) / math.log(1024)).floor(), units.length);
  return '${NumberFormat('#,##0.#', locale).format(bytes / math.pow(1024, i))} ${units[i - 1]}';
}

String formatDate(String iso, String locale) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  return DateFormat.yMMMd(locale).add_Hm().format(d.toLocal());
}

/// "21 × 29.7 cm" or "8.3 × 11.7 in" for a size in millimetres.
String formatSize(AppLocalizations l, double wMm, double hMm, Units units) {
  final metric = units == Units.metric;
  final f = NumberFormat(metric ? '#,##0.#' : '#,##0.#', l.localeName);
  final div = metric ? 10.0 : 25.4;
  return l.sizeFmt(f.format(wMm / div), f.format(hMm / div), metric ? l.unitCm : l.unitIn);
}

/// "A4", or the size itself in the chosen unit for papers without a name.
String paperTitle(AppLocalizations l, PrintResult r, Units units) =>
    r.named ? r.name : formatSize(l, r.widthMm, r.heightMm, units);

/// "Fits exactly", "12% cropped" or "8% border".
String fitNote(AppLocalizations l, PrintResult r) {
  if (r.exactAspect) return l.printExact;
  return r.cropPercent > 0
      ? l.printCrop(r.cropPercent.toStringAsFixed(0))
      : l.printBorders(r.borderPercent.toStringAsFixed(0));
}

Color ratingColor(Rating r, Brightness b) {
  final dark = b == Brightness.dark;
  return switch (r) {
    Rating.excellent => dark ? const Color(0xFF7BD88F) : const Color(0xFF1B6B33),
    Rating.good => dark ? const Color(0xFFA5D86E) : const Color(0xFF42600D),
    Rating.fair => dark ? const Color(0xFFF2C14E) : const Color(0xFF7D5100),
    Rating.poor => dark ? const Color(0xFFFF8A80) : const Color(0xFFB3261E),
  };
}

IconData ratingIcon(Rating r) => switch (r) {
      Rating.excellent => Icons.verified,
      Rating.good => Icons.check_circle,
      Rating.fair => Icons.warning_amber_rounded,
      Rating.poor => Icons.cancel,
    };

String ratingLabel(AppLocalizations l, Rating r) => switch (r) {
      Rating.excellent => l.ratingExcellent,
      Rating.good => l.ratingGood,
      Rating.fair => l.ratingFair,
      Rating.poor => l.ratingPoor,
    };
