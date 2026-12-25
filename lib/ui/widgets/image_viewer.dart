import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../metadata/model.dart';
import '../../print/print_calculator.dart';
import '../format.dart';
import 'common.dart';

/// What the user picked in the details and wants to see on the image. Null in the
/// single-pane layout, where the image is not on screen next to the details.
class ViewerSelection extends ChangeNotifier {
  LayerNode? _layer;
  PrintResult? _print;

  LayerNode? get layer => _layer;
  set layer(LayerNode? v) {
    if (v == _layer) return;
    _layer = v;
    notifyListeners();
  }

  PrintResult? get print => _print;
  set print(PrintResult? v) {
    if (v == _print) return;
    _print = v;
    notifyListeners();
  }
}

/// Area covered by a layer, or by everything inside a group. Null when it is empty.
Rect? layerBounds(LayerNode n) {
  Rect? r = n.width > 0 && n.height > 0
      ? Rect.fromLTRB(n.left.toDouble(), n.top.toDouble(), n.right.toDouble(), n.bottom.toDouble())
      : null;
  for (final c in n.children) {
    final b = layerBounds(c);
    if (b != null) r = r?.expandToInclude(b) ?? b;
  }
  return r;
}

/// The part of a [w] x [h] image that ends up on the paper when it fills the page.
Rect cropRect(double w, double h, PrintResult p) {
  final paper = p.widthMm / p.heightMm;
  final cw = min(w, h * paper), ch = min(h, w / paper);
  return Rect.fromLTWH((w - cw) / 2, (h - ch) / 2, cw, ch);
}

/// Lets the app bar and keyboard shortcuts zoom the image.
class ViewerController {
  _ImageViewerState? _state;
  void zoomIn() => _state?._zoomBy(1.6);
  void zoomOut() => _state?._zoomBy(1 / 1.6);
  void fit() => _state?._animateTo(Matrix4.identity());
  double get scale => _state?._scale ?? 1;
}

/// The image with pinch, double-tap, wheel and button zoom.
class ImageViewer extends StatefulWidget {
  const ImageViewer({
    super.key,
    required this.report,
    required this.controller,
    this.layer,
    this.print,
    required this.units,
    this.composed,
    this.busy = false,
    this.onClear,
    required this.expanded,
    required this.onToggleExpanded,
  });

  final ImageReport report;
  final ViewerController controller;
  final LayerNode? layer;
  final PrintResult? print;
  final Units units;

  /// Shown instead of the file's own picture while some layers are switched on or off.
  final ui.Image? composed;

  /// That picture is being prepared.
  final bool busy;
  final VoidCallback? onClear;
  final bool expanded;
  final VoidCallback onToggleExpanded;

  @override
  State<ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends State<ImageViewer> with SingleTickerProviderStateMixin {
  static const _maxScale = 16.0;
  final _transform = TransformationController();
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 200))
    ..addListener(() => _transform.value = _tween!.evaluate(CurvedAnimation(parent: _anim, curve: Curves.easeOut)));
  Matrix4Tween? _tween;
  Offset _tapAt = Offset.zero;
  Size _size = Size.zero;

  double get _scale => _transform.value.getMaxScaleOnAxis();

  @override
  void initState() {
    super.initState();
    widget.controller._state = this;
  }

  @override
  void dispose() {
    if (widget.controller._state == this) widget.controller._state = null;
    _anim.dispose();
    _transform.dispose();
    super.dispose();
  }

  void _animateTo(Matrix4 m) {
    _tween = Matrix4Tween(begin: _transform.value.clone(), end: m);
    _anim.forward(from: 0);
  }

  /// Zooms so that the point under [focus] stays where it is.
  void _zoomTo(double scale, Offset focus) {
    final s = scale.clamp(1.0, _maxScale);
    final scene = _transform.toScene(focus);
    final x = (focus.dx - scene.dx * s).clamp(_size.width * (1 - s), 0.0);
    final y = (focus.dy - scene.dy * s).clamp(_size.height * (1 - s), 0.0);
    _animateTo(Matrix4.identity()
      ..translateByDouble(x, y, 0, 1)
      ..scaleByDouble(s, s, 1, 1));
  }

  void _zoomBy(double f) => _zoomTo(_scale * f, _size.center(Offset.zero));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final r = widget.report;
    final w = (r.width ?? 1).toDouble(), h = (r.height ?? 1).toDouble();
    final p = widget.print, layer = widget.layer;

    // "Fit inside" shows the whole sheet with the image on it; everything else shows the image.
    final sheet = p != null && p.borderPercent > 0;
    final area = layer != null ? layerBounds(layer) : (p != null && p.cropPercent > 0 ? cropRect(w, h, p) : null);
    Widget image = AspectRatio(
      aspectRatio: w / h,
      child: Stack(fit: StackFit.expand, children: [
        Checkerboard(
          child: widget.composed != null
              ? RawImage(
                  key: const Key('viewer-composed'),
                  image: widget.composed,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.medium)
              : reportImage(context, r, maxEdge: 2560),
        ),
        if (area != null)
          CustomPaint(
            key: const Key('viewer-highlight'),
            painter: _AreaPainter(area, Size(w, h), cs.primary, _transform,
                // With layers hidden, the rest of the picture matters too: frame only.
                dim: widget.composed == null),
          ),
      ]),
    );
    if (sheet) {
      image = AspectRatio(
        key: const Key('viewer-sheet'),
        aspectRatio: p.widthMm / p.heightMm,
        child: DecoratedBox(
          decoration: BoxDecoration(color: Colors.white, border: Border.all(color: cs.outline)),
          child: Center(child: image),
        ),
      );
    }

    final caption = layer != null
        ? [layer.name, if (area != null) '${area.width.round()} × ${area.height.round()} px' else l.layerEmpty].join(' · ')
        : (p != null ? '${paperTitle(l, p, widget.units)} · ${fitNote(l, p)}' : null);

    Widget button(IconData icon, String tip, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: IconButton.filledTonal(tooltip: tip, icon: Icon(icon), onPressed: onTap),
        );

    return ColoredBox(
      color: cs.surfaceContainerLow,
      child: Stack(children: [
        Positioned.fill(
          child: LayoutBuilder(builder: (context, box) {
            if (_size != box.biggest) {
              final hadSize = _size != Size.zero;
              _size = box.biggest;
              // The old position means nothing in a pane of another size.
              if (hadSize && _scale > 1) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  _anim.stop();
                  _transform.value = Matrix4.identity();
                });
              }
            }
            return GestureDetector(
              onDoubleTapDown: (d) => _tapAt = d.localPosition,
              onDoubleTap: () => _scale > 1.05 ? _animateTo(Matrix4.identity()) : _zoomTo(3, _tapAt),
              child: InteractiveViewer(
                transformationController: _transform,
                minScale: 1,
                maxScale: _maxScale,
                onInteractionStart: (_) => _anim.stop(),
                child: Padding(padding: listPadding(context, const EdgeInsets.all(16)), child: Center(child: image)),
              ),
            );
          }),
        ),
        PositionedDirectional(
          end: 12,
          bottom: 12 + MediaQuery.paddingOf(context).bottom,
          child: Column(children: [
            button(Icons.zoom_in, l.zoomIn, widget.controller.zoomIn),
            button(Icons.zoom_out, l.zoomOut, widget.controller.zoomOut),
            button(Icons.fit_screen_outlined, l.zoomFit, widget.controller.fit),
            button(widget.expanded ? Icons.fullscreen_exit : Icons.fullscreen,
                widget.expanded ? l.viewerShowDetails : l.viewerImageOnly, widget.onToggleExpanded),
          ]),
        ),
        if (widget.busy) const Positioned(left: 0, right: 0, top: 0, child: LinearProgressIndicator()),
        if (caption != null)
          PositionedDirectional(
            start: 12,
            end: 72,
            top: 12,
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: InputChip(
                label: Text(caption, overflow: TextOverflow.ellipsis),
                onDeleted: widget.onClear,
                deleteButtonTooltipMessage: l.viewerClear,
              ),
            ),
          ),
      ]),
    );
  }
}

/// Draws a line around [area] and, with [dim], darkens everything outside it.
class _AreaPainter extends CustomPainter {
  _AreaPainter(this.area, this.image, this.color, this.transform, {required this.dim}) : super(repaint: transform);
  final Rect area;
  final Size image;
  final Color color;
  final TransformationController transform;
  final bool dim;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / image.width;
    final all = Offset.zero & size;
    // Layers can reach outside the canvas; only the visible part is marked.
    final r = Rect.fromLTRB(area.left * s, area.top * s, area.right * s, area.bottom * s).intersect(all);
    final shade = Paint()..color = const Color(0x99000000);
    if (r.width <= 0 || r.height <= 0) {
      if (dim) canvas.drawRect(all, shade);
      return;
    }
    if (dim) {
      canvas.drawPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(all)
            ..addRect(r),
          shade);
    }
    // White under the color keeps the line visible on any image, equally thin at every zoom.
    final px = 1 / transform.value.getMaxScaleOnAxis();
    for (final (width, c) in [(4.0, Colors.white), (2.0, color)]) {
      canvas.drawRect(
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width * px
            ..color = c);
    }
  }

  @override
  bool shouldRepaint(_AreaPainter o) => o.area != area || o.image != image || o.color != color || o.dim != dim;
}
