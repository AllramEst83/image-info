import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../core/worker.dart';
import '../metadata/extractors/psd_layers.dart';
import '../metadata/metadata_service.dart';
import '../metadata/model.dart';

const _blend = {
  'Normal': ui.BlendMode.srcOver,
  'Pass Through': ui.BlendMode.srcOver,
  'Darken': ui.BlendMode.darken,
  'Multiply': ui.BlendMode.multiply,
  'Color Burn': ui.BlendMode.colorBurn,
  'Lighten': ui.BlendMode.lighten,
  'Screen': ui.BlendMode.screen,
  'Color Dodge': ui.BlendMode.colorDodge,
  'Linear Dodge (Add)': ui.BlendMode.plus,
  'Overlay': ui.BlendMode.overlay,
  'Soft Light': ui.BlendMode.softLight,
  'Hard Light': ui.BlendMode.hardLight,
  'Difference': ui.BlendMode.difference,
  'Exclusion': ui.BlendMode.exclusion,
  'Hue': ui.BlendMode.hue,
  'Saturation': ui.BlendMode.saturation,
  'Color': ui.BlendMode.color,
  'Luminosity': ui.BlendMode.luminosity,
};

/// The nearest thing for modes the canvas doesn't have. [LayerComposer.approximate] is then true.
const _nearest = {
  'Linear Burn': ui.BlendMode.multiply,
  'Darker Color': ui.BlendMode.darken,
  'Lighter Color': ui.BlendMode.lighten,
  'Vivid Light': ui.BlendMode.hardLight,
  'Linear Light': ui.BlendMode.hardLight,
  'Pin Light': ui.BlendMode.hardLight,
  'Hard Mix': ui.BlendMode.hardLight,
  'Subtract': ui.BlendMode.difference,
  'Divide': ui.BlendMode.colorDodge,
};

/// Lets the user hide and show layers, and draws the picture that gives. Nothing is written to
/// the file. While everything is as saved, the file's own merged image is used instead.
class LayerComposer extends ChangeNotifier {
  LayerComposer(this.report) : available = canRenderLayers(report) && report.width != null && report.height != null;

  final ImageReport report;

  /// False when the layers can't be read, for example in 32-bit files.
  bool available;

  final _flipped = <LayerNode>{};
  Worker<LayerPixelSet>? _job;
  LayerPixelSet? _set;
  final _images = <int, ui.Image>{};
  final _offsets = <int, ui.Offset>{};
  ui.Image? _result;
  int _generation = 0;
  bool _disposed = false;

  bool get changed => _flipped.isNotEmpty;
  bool get loading => _job != null;

  /// Reading the layers failed; the picture stays as saved.
  bool failed = false;

  /// The picture with the chosen layers, or null to show the file's own.
  ui.Image? get image => changed ? _result : null;

  /// The layer's own switch. Its group can still hide it, see [isShown].
  bool isOn(LayerNode n) => n.visible != _flipped.contains(n);

  /// Whether the layer takes part in the picture: its groups, and the layer it is clipped to,
  /// must be on as well.
  bool isShown(LayerNode n) {
    bool? find(List<LayerNode> ls, bool parent) {
      for (final (base, clipped) in _stack(ls)) {
        final on = parent && isOn(base);
        if (base == n) return on;
        for (final c in clipped) {
          if (c == n) return on && isOn(c);
          final r = find(c.children, on && isOn(c));
          if (r != null) return r;
        }
        final r = find(base.children, on);
        if (r != null) return r;
      }
      return null;
    }

    return find(report.layers, true) ?? false;
  }

  void toggle(LayerNode n) {
    if (!available) return;
    if (!_flipped.remove(n)) _flipped.add(n);
    if (!changed) _forget();
    notifyListeners();
    unawaited(_update());
  }

  /// Drops the drawn picture, so the next change never starts by showing an old one.
  void _forget() {
    _result?.dispose();
    _result = null;
  }

  void reset() {
    _flipped.clear();
    _forget();
    _generation++;
    notifyListeners();
  }

  /// The file uses something the preview can't show exactly.
  bool get approximate {
    bool check(List<LayerNode> ls) => ls.any((n) {
          if (!isOn(n)) return false;
          if (!_blend.containsKey(n.blendMode) || n.inexact || n.kind == LayerKind.adjustment) return true;
          if (_set?.missing.contains(n.index) ?? false) return true;
          // Fills and shapes can be stored as a recipe without pixels.
          final recipe = n.kind != LayerKind.pixel && n.kind != LayerKind.group && n.kind != LayerKind.text;
          return recipe && (n.width <= 0 || n.height <= 0) || check(n.children);
        });
    return check(report.layers);
  }

  Future<void> _update() async {
    final generation = ++_generation;
    if (!changed || _job != null) return; // a running job draws the latest state when it is done
    if (_set == null) {
      try {
        final job = _job = loadLayerPixels(report);
        notifyListeners();
        final set = await job.result;
        for (final e in set.layers.entries) {
          final img = await _decode(e.value);
          if (_disposed) {
            img.dispose();
            return;
          }
          _images[e.key] = img;
          _offsets[e.key] = ui.Offset(e.value.left.toDouble(), e.value.top.toDouble());
        }
        // The images hold the pixels now.
        _set = LayerPixelSet(set.width, set.height, const {}, set.missing);
      } catch (_) {
        if (_disposed) return;
        available = false;
        failed = true;
        _flipped.clear();
      }
      _job = null;
      if (changed) return _update();
      notifyListeners();
      return;
    }
    final img = await _draw(_set!.width, _set!.height);
    if (_disposed || generation != _generation) {
      img.dispose(); // switched again in the meantime
      return;
    }
    _result?.dispose();
    _result = img;
    notifyListeners();
  }

  static Future<ui.Image> _decode(LayerPixels p) {
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(p.rgba, p.width, p.height, ui.PixelFormat.rgba8888, done.complete);
    return done.future;
  }

  Future<ui.Image> _draw(int w, int h) async {
    final recorder = ui.PictureRecorder();
    final all = ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
    _drawAll(ui.Canvas(recorder, all), all, report.layers);
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(w, h);
    } finally {
      picture.dispose();
    }
  }

  /// Bottom to top, each layer with the layers that are clipped to it.
  static List<(LayerNode, List<LayerNode>)> _stack(List<LayerNode> ls) {
    final out = <(LayerNode, List<LayerNode>)>[];
    for (final n in ls.reversed) {
      n.clipping && out.isNotEmpty ? out.last.$2.add(n) : out.add((n, []));
    }
    return out;
  }

  void _drawAll(ui.Canvas c, ui.Rect all, List<LayerNode> ls) {
    for (final (base, clipped) in _stack(ls)) {
      if (isOn(base)) _drawNode(c, all, base, clipped.where(isOn).toList());
    }
  }

  void _drawNode(ui.Canvas c, ui.Rect all, LayerNode n, List<LayerNode> clipped) {
    final group = n.kind == LayerKind.group;
    final px = _images[n.index];
    if (!group && px == null) return;
    final opacity = n.opacity / 255 * (n.fillOpacity ?? 255) / 255;
    if (group && n.blendMode == 'Pass Through' && opacity == 1 && px == null && clipped.isEmpty) {
      return _drawAll(c, all, n.children);
    }
    final paint = ui.Paint()
      ..blendMode = _blend[n.blendMode] ?? _nearest[n.blendMode] ?? ui.BlendMode.srcOver
      ..color = ui.Color.from(alpha: opacity, red: 0, green: 0, blue: 0);

    void image(ui.Paint p) => c.drawImage(px!, _offsets[n.index]!, p);

    void body() {
      if (!group) return image(ui.Paint());
      _drawAll(c, all, n.children);
      if (px != null) image(ui.Paint()..blendMode = ui.BlendMode.dstIn);
    }

    if (!group && clipped.isEmpty) return image(paint);
    c.saveLayer(all, paint);
    if (clipped.isEmpty) {
      body();
    } else {
      // Blend onto the base as if it were solid, then cut everything to the base's own shape.
      // That keeps soft edges exactly as soft as they were.
      c.saveLayer(all, ui.Paint()..colorFilter = const ui.ColorFilter.matrix(_solid));
      body();
      c.restore();
      for (final x in clipped) {
        _drawNode(c, all, x, const []);
      }
      c.saveLayer(all, ui.Paint()..blendMode = ui.BlendMode.dstIn);
      body();
      c.restore();
    }
    c.restore();
  }

  static const _solid = <double>[1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 255];

  @override
  void dispose() {
    _disposed = true;
    _job?.cancel();
    _result?.dispose();
    for (final i in _images.values) {
      i.dispose();
    }
    super.dispose();
  }
}
