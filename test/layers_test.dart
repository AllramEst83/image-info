import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:imageinfo/metadata/extractors/psd_layers.dart';
import 'package:imageinfo/metadata/metadata_service.dart';
import 'package:imageinfo/metadata/model.dart';
import 'package:imageinfo/ui/layer_composer.dart';

import 'helpers.dart';

late Directory tmp;

const paper = [200, 100, 50];
TestLayer full(String n, List<int> rgb) => TestLayer(n, 0, 0, 8, 8, rgb);

/// A dummy that is switched off to get a drawn picture instead of the file's own.
final dummy = TestLayer('dummy', 0, 0, 1, 1, [9, 9, 9]);

class Art {
  Art(this.composer);
  final LayerComposer composer;
  late ByteData _px;
  late int _w;

  LayerNode node(String name) {
    LayerNode? find(List<LayerNode> ls) {
      for (final n in ls) {
        final r = n.name == name ? n : find(n.children);
        if (r != null) return r;
      }
      return null;
    }

    return find(composer.report.layers)!;
  }

  Future<void> toggle(String name) async {
    composer.toggle(node(name));
    await settle();
  }

  Future<void> settle() async {
    for (var i = 0; i < 500 && composer.changed && (composer.loading || composer.image == null); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await Future<void>.delayed(const Duration(milliseconds: 30)); // a second drawing may follow
    final img = composer.image;
    if (img == null) return;
    _w = img.width;
    _px = (await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!;
  }

  List<int> at(int x, int y) => [for (var i = 0; i < 4; i++) _px.getUint8((y * _w + x) * 4 + i)];
}

Future<Art> open(List<TestLayer> layers, {int w = 8, int h = 8}) async {
  final f = File('${tmp.path}/a.psd')..writeAsBytesSync(buildPsd(w, h, layers));
  final c = LayerComposer(await analyzeImage(f.path, 'a.psd'));
  addTearDown(c.dispose);
  return Art(c);
}

Matcher near(List<int> want) =>
    predicate<List<int>>((v) => [for (var i = 0; i < 4; i++) (v[i] - want[i]).abs()].every((d) => d <= 2), 'about $want');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => tmp = Directory.systemTemp.createTempSync('imageinfo_layers'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test('hiding a layer shows what is under it, and back again', () async {
    final a = await open([full('Paper', paper), TestLayer('Ink', 2, 2, 6, 6, [0, 0, 255])]);
    expect(a.composer.image, isNull); // the file's own picture
    await a.toggle('Ink');
    expect(a.at(3, 3), near([...paper, 255]));
    await a.toggle('Paper');
    expect(a.at(3, 3)[3], 0); // nothing left
    await a.toggle('Ink');
    expect(a.at(3, 3), near([0, 0, 255, 255]));
    expect(a.at(0, 0)[3], 0);
    await a.toggle('Paper');
    expect(a.composer.changed, isFalse);
    expect(a.composer.image, isNull);
  });

  test('a layer that was saved hidden can be shown', () async {
    final a = await open([full('Paper', paper), TestLayer('Sketch', 0, 0, 4, 8, [1, 2, 3], hidden: true)]);
    expect(a.composer.isOn(a.node('Sketch')), isFalse);
    await a.toggle('Sketch');
    expect(a.at(1, 1), near([1, 2, 3, 255]));
    expect(a.at(6, 1), near([...paper, 255]));
  });

  test('opacity and blend modes', () async {
    for (final (blend, opacity, want) in [
      ('norm', 128, [100, 100, 100, 255]),
      ('mul ', 255, [0, 39, 39, 255]),
      ('scrn', 255, [200, 161, 130, 255]),
      ('lddg', 255, [200, 200, 150, 255]),
      ('diff', 255, [200, 0, 50, 255]),
    ]) {
      final top = blend == 'norm' ? [0, 100, 150] : (blend == 'mul ' ? [0, 100, 200] : [0, 100, 100]);
      final a = await open([full('Paper', paper), TestLayer('Top', 0, 0, 8, 8, top, blend: blend, opacity: opacity), dummy]);
      await a.toggle('dummy');
      expect(a.at(4, 4), near(want), reason: blend);
      expect(a.composer.approximate, isFalse, reason: blend);
    }
  });

  test('blend modes without an exact match are announced', () async {
    final a = await open([full('Paper', paper), TestLayer('Top', 0, 0, 8, 8, [1, 2, 3], blend: 'vLit'), dummy]);
    await a.toggle('dummy');
    expect(a.composer.approximate, isTrue);
    await a.toggle('Top'); // not visible, so nothing is approximate any more
    expect(a.composer.approximate, isFalse);
  });

  test('a hidden group hides its layers without changing their own switch', () async {
    final a = await open([
      full('Paper', paper),
      TestLayer('</g>', 0, 0, 0, 0, [0, 0, 0], divider: 3),
      TestLayer('Leaf', 0, 0, 8, 8, [0, 200, 0]),
      TestLayer('Tree', 0, 0, 0, 0, [0, 0, 0], divider: 1),
      dummy,
    ]);
    await a.toggle('dummy');
    expect(a.at(4, 4), near([0, 200, 0, 255]));
    await a.toggle('Tree');
    expect(a.at(4, 4), near([...paper, 255]));
    expect(a.composer.isOn(a.node('Leaf')), isTrue);
    expect(a.composer.isShown(a.node('Leaf')), isFalse);
    expect(a.composer.isShown(a.node('Paper')), isTrue);
  });

  test('group opacity applies to the group as a whole', () async {
    final a = await open([
      full('Paper', [0, 0, 0]),
      TestLayer('</g>', 0, 0, 0, 0, [0, 0, 0], divider: 3),
      full('A', [255, 0, 0]),
      full('B', [0, 0, 255]),
      TestLayer('G', 0, 0, 0, 0, [0, 0, 0], divider: 1, opacity: 128, blend: 'scrn'),
      dummy,
    ]);
    await a.toggle('dummy');
    expect(a.at(4, 4), near([0, 0, 128, 255])); // no red shining through B
  });

  test('a clipped layer stays inside its base and keeps the base edges soft', () async {
    final a = await open([
      TestLayer('Base', 0, 0, 4, 8, [255, 255, 255], alpha: 128),
      TestLayer('Shade', 0, 0, 8, 8, [255, 0, 0], clip: true),
      dummy,
    ]);
    await a.toggle('dummy');
    expect(a.at(2, 4), near([255, 0, 0, 128]));
    expect(a.at(6, 4)[3], 0);
    expect(a.composer.isShown(a.node('Shade')), isTrue);
    await a.toggle('Base');
    expect(a.at(2, 4)[3], 0); // goes with its base
    expect(a.composer.isShown(a.node('Shade')), isFalse);
    await a.toggle('Base');
    await a.toggle('Shade');
    expect(a.at(2, 4), near([255, 255, 255, 128]));
  });

  test('masks on layers and groups', () async {
    final a = await open([
      full('Paper', paper),
      TestLayer('Ink', 0, 0, 8, 8, [0, 0, 0], mask: [0, 0, 4, 8, 0, 255]),
      dummy,
    ]);
    await a.toggle('dummy');
    expect(a.at(1, 1), near([...paper, 255]));
    expect(a.at(6, 1), near([0, 0, 0, 255]));

    final g = await open([
      full('Paper', paper),
      TestLayer('</g>', 0, 0, 0, 0, [0, 0, 0], divider: 3),
      full('Ink', [0, 0, 0]),
      TestLayer('G', 0, 0, 0, 0, [0, 0, 0], divider: 1, mask: [0, 0, 4, 8, 255, 0]),
      dummy,
    ]);
    await g.toggle('dummy');
    expect(g.at(1, 1), near([0, 0, 0, 255]));
    expect(g.at(6, 1), near([...paper, 255]));
  });

  test('large pictures are shrunk with every layer in the right place', () async {
    final a = await open([
      TestLayer('Paper', 0, 0, 3300, 210, [255, 255, 255]),
      TestLayer('Bar', 1100, -20, 2200, 400, [255, 0, 0]), // reaches outside the canvas
      TestLayer('Off', 5000, 5000, 5010, 5010, [0, 0, 0]),
      dummy,
    ], w: 3300, h: 210);
    await a.toggle('dummy');
    expect((a.composer.image!.width, a.composer.image!.height), (1600, 102));
    for (final y in [0, 101]) {
      expect(a.at(531, y), near([255, 255, 255, 255]));
      expect(a.at(535, y), near([255, 0, 0, 255]));
      expect(a.at(1064, y), near([255, 0, 0, 255]));
      expect(a.at(1069, y), near([255, 255, 255, 255]));
    }
  });

  test('many layers share a memory limit', () async {
    final a = await open([for (var i = 0; i < 10; i++) TestLayer('L$i', 0, 0, 400, 200, [i, i, i])], w: 400, h: 200);
    final r = a.composer.report;
    const budget = 800000; // a quarter of what full size needs
    final set = renderLayerPixels(r.path, r.layers, 400, 200, 8, 3, budget: budget);
    expect((set.width, set.height), (200, 100));
    expect(set.layers.values.fold<int>(0, (n, l) => n + l.rgba.length), lessThanOrEqualTo(budget));
  });

  test('quick switching ends with the last choice', () async {
    final a = await open([full('Paper', paper), full('Ink', [0, 0, 255])]);
    for (var i = 0; i < 5; i++) {
      a.composer.toggle(a.node('Ink'));
    }
    await a.settle();
    expect(a.at(4, 4), near([...paper, 255]));
  });

  test('a file that is gone leaves the picture as saved', () async {
    final a = await open([full('Paper', paper), full('Ink', [0, 0, 255])]);
    File(a.composer.report.path).deleteSync();
    await a.toggle('Ink');
    expect(a.composer.failed, isTrue);
    expect(a.composer.changed, isFalse);
    expect(a.composer.image, isNull);
    expect(a.composer.available, isFalse);
  });
}
