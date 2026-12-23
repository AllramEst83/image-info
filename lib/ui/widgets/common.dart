import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/format_detector.dart';
import '../../l10n/app_localizations.dart';
import '../../metadata/model.dart';
import '../../print/print_calculator.dart';
import '../format.dart';

/// Padding for a scrolling page that keeps its last item clear of the navigation bar.
EdgeInsets listPadding(BuildContext context, [EdgeInsets base = const EdgeInsets.all(12)]) =>
    base + EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom);

class RatingChip extends StatelessWidget {
  const RatingChip(this.rating, {super.key});
  final Rating rating;

  @override
  Widget build(BuildContext context) {
    final c = ratingColor(rating, Theme.of(context).brightness);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.withValues(alpha: 0.5)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(ratingIcon(rating), size: 16, color: c),
        const SizedBox(width: 4),
        Text(ratingLabel(AppLocalizations.of(context), rating),
            style: TextStyle(color: c, fontWeight: FontWeight.w600, fontSize: 13)),
      ]),
    );
  }
}

/// Light/dark squares to make transparency visible.
class Checkerboard extends StatelessWidget {
  const Checkerboard({super.key, required this.child, this.size = 10});
  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return CustomPaint(
      painter: _CheckerPainter(
        dark ? const Color(0xFF3A3A3A) : const Color(0xFFE6E6E6),
        dark ? const Color(0xFF2A2A2A) : const Color(0xFFFFFFFF),
        size,
      ),
      child: child,
    );
  }
}

class _CheckerPainter extends CustomPainter {
  _CheckerPainter(this.a, this.b, this.s);
  final Color a, b;
  final double s;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size); // the last squares rarely fit exactly
    final p = Paint();
    for (var y = 0; y * s < size.height; y++) {
      for (var x = 0; x * s < size.width; x++) {
        p.color = (x + y).isEven ? a : b;
        canvas.drawRect(Rect.fromLTWH(x * s, y * s, s, s), p);
      }
    }
  }

  @override
  bool shouldRepaint(_CheckerPainter o) => o.a != a || o.b != b || o.s != s;
}

/// The picture of a report, decoded at a bounded size so huge photos don't blow up memory.
Widget reportImage(BuildContext context, ImageReport report, {int maxEdge = 1600}) {
  Widget fallback() => Center(
      child: Icon(Icons.image_not_supported_outlined, size: 48, color: Theme.of(context).colorScheme.outline));
  if (report.previewPng != null) {
    return Image.memory(report.previewPng!,
        fit: BoxFit.contain, gaplessPlayback: true, errorBuilder: (_, _, _) => fallback());
  }
  if (!report.format.flutterDecodable) return fallback();
  return Image(
    image: ResizeImage(FileImage(File(report.path)), width: maxEdge, height: maxEdge, policy: ResizeImagePolicy.fit),
    fit: BoxFit.contain,
    gaplessPlayback: true,
    errorBuilder: (_, _, _) => fallback(),
  );
}

class ReportPreview extends StatelessWidget {
  const ReportPreview(this.report, {super.key, this.height = 260});
  final ImageReport report;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
            height: height, width: double.infinity, child: Checkerboard(child: reportImage(context, report))),
      );
}

class LayerThumb extends StatelessWidget {
  const LayerThumb({super.key, this.png, required this.icon, this.size = 48});
  final Uint8List? png;
  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: size,
        height: size,
        child: png != null
            ? Checkerboard(size: 6, child: Image.memory(png!, fit: BoxFit.contain, gaplessPlayback: true))
            : ColoredBox(color: cs.surfaceContainerHighest, child: Icon(icon, color: cs.onSurfaceVariant)),
      ),
    );
  }
}
