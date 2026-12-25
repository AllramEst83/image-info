import 'dart:convert';
import 'dart:typed_data';

class W {
  final b = BytesBuilder();
  W u8(int v) => this..b.addByte(v & 0xFF);
  W u16(int v) => this..b.add([(v >> 8) & 0xFF, v & 0xFF]);
  W u32(int v) => this..b.add([(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF]);
  W i32(int v) => u32(v & 0xFFFFFFFF);
  W str(String s) => this..b.add(latin1.encode(s));
  W raw(List<int> v) => this..b.add(v);
  W zeros(int n) => this..b.add(Uint8List(n));
  int get length => b.length;
  Uint8List bytes() => b.toBytes();
}

/// Minimal PNG (no pixel data): IHDR + pHYs + tEXt + IEND. CRCs are not validated by the parser.
Uint8List buildPng({int w = 64, int h = 32}) {
  W chunk(String type, List<int> body) =>
      W()..u32(body.length)..str(type)..raw(body)..u32(0);
  final out = W()..raw([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  out.raw(chunk('IHDR', (W()..u32(w)..u32(h)..u8(8)..u8(6)..u8(0)..u8(0)..u8(0)).bytes()).bytes());
  // 11811 px/m = 300.0 dpi
  out.raw(chunk('pHYs', (W()..u32(11811)..u32(11811)..u8(1)).bytes()).bytes());
  out.raw(chunk('tEXt', [...latin1.encode('Software'), 0, ...latin1.encode('Krita 5.2')]).bytes());
  out.raw(chunk('tEXt', [...latin1.encode('Mood'), 0, ...latin1.encode('calm')]).bytes());
  out.raw(chunk('IEND', const []).bytes());
  return out.bytes();
}

class TestLayer {
  TestLayer(this.name, this.l, this.t, this.r, this.b, this.rgb,
      {this.divider = 0, this.uni, this.blend = 'norm', this.opacity = 255, this.alpha = 255, this.hidden = false,
      this.clip = false, this.mask});
  final String name;
  final int l, t, r, b;
  final List<int> rgb;
  final int divider; // lsct type
  final String? uni;
  final String blend;
  final int opacity, alpha;
  final bool hidden, clip;

  /// left, top, right, bottom, value inside, value outside
  final List<int>? mask;
}

/// 8-bit RGB PSD, raw compression, 3 colour channels + alpha per layer.
Uint8List buildPsd(int w, int h, List<TestLayer> layers, {List<int> bg = const [10, 20, 30]}) {
  final out = W()..str('8BPS')..u16(1)..zeros(6)..u16(3)..u32(h)..u32(w)..u16(8)..u16(3);
  out.u32(0); // color mode data

  final res = W()
    ..str('8BIM')..u16(0x03ED)..u16(0)..u32(16)
    ..u32(300 << 16)..u16(1)..u16(2)..u32(300 << 16)..u16(1)..u16(2);
  out.u32(res.length).raw(res.bytes());

  final recs = W();
  final data = W();
  for (final l in layers) {
    final lw = l.r - l.l, lh = l.b - l.t;
    final chLen = lw * lh > 0 ? 2 + lw * lh : 2;
    final m = l.mask, mArea = m == null ? 0 : (m[2] - m[0]) * (m[3] - m[1]);
    recs..i32(l.t)..i32(l.l)..i32(l.b)..i32(l.r)..u16(m == null ? 4 : 5);
    for (final id in [0, 1, 2, -1]) {
      recs..u16(id & 0xFFFF)..u32(chLen);
    }
    if (m != null) recs..u16(-2 & 0xFFFF)..u32(2 + mArea);
    recs..str('8BIM')..str(l.divider == 0 ? l.blend : 'norm')..u8(l.opacity)..u8(l.clip ? 1 : 0)..u8(l.hidden ? 2 : 0)..u8(0);
    final extra = W();
    if (m == null) {
      extra.u32(0);
    } else {
      extra..u32(20)..i32(m[1])..i32(m[0])..i32(m[3])..i32(m[2])..u8(m[5])..u8(0)..u16(0);
    }
    extra.u32(0);
    final nm = latin1.encode(l.name.length > 31 ? l.name.substring(0, 31) : l.name);
    extra.u8(nm.length).raw(nm);
    extra.zeros((4 - ((1 + nm.length) % 4)) % 4);
    if (l.divider != 0) {
      final own = l.divider == 3 ? 'norm' : (l.blend == 'norm' ? 'pass' : l.blend);
      extra..str('8BIM')..str('lsct')..u32(12)..u32(l.divider)..str('8BIM')..str(own);
    }
    if (l.uni != null) {
      final u = W()..u32(l.uni!.length);
      for (final c in l.uni!.codeUnits) {
        u.u16(c);
      }
      if (u.length.isOdd) u.u8(0);
      extra..str('8BIM')..str('luni')..u32(u.length)..raw(u.bytes());
    }
    recs.u32(extra.length).raw(extra.bytes());
    for (final id in [0, 1, 2, -1]) {
      data.u16(0);
      if (lw * lh > 0) {
        final v = id == -1 ? l.alpha : l.rgb[id];
        data.raw(List.filled(lw * lh, v));
      }
    }
    if (m != null) data..u16(0)..raw(List.filled(mArea, m[4]));
  }
  final info = W()..u16(layers.length)..raw(recs.bytes())..raw(data.bytes());
  if (info.length.isOdd) info.u8(0);
  final section = W()..u32(info.length)..raw(info.bytes())..u32(0);
  out.u32(section.length).raw(section.bytes());

  // composite: raw, 3 planes
  out.u16(0);
  for (var c = 0; c < 3; c++) {
    out.raw(List.filled(w * h, bg[c]));
  }
  return out.bytes();
}

/// TIFF with full control over tags. [blocks] are the raw strips/tiles, already compressed.
/// [tags] maps tag -> (type, values); type 5 values are numerator/denominator pairs.
Uint8List buildTiff(List<List<int>> blocks, Map<int, (int, List<int>)> tags,
    {bool big = false, bool tiled = false, Map<int, (int, List<int>)>? secondPage}) {
  final e = big ? Endian.big : Endian.little;
  final body = BytesBuilder()..add(Uint8List(8));
  final offsets = <int>[];
  for (final b in blocks) {
    offsets.add(body.length);
    body.add(b);
    if (body.length.isOdd) body.addByte(0);
  }
  int writeIfd(Map<int, (int, List<int>)> t, int Function(int end) next) {
    final slots = <int, List<int>>{};
    const size = {1: 1, 2: 1, 3: 2, 4: 4, 5: 4, 7: 1};
    for (final x in t.entries) {
      final (type, v) = x.value;
      final n = size[type]!;
      final d = ByteData(v.length * n);
      for (var i = 0; i < v.length; i++) {
        n == 1 ? d.setUint8(i, v[i]) : (n == 2 ? d.setUint16(i * 2, v[i], e) : d.setUint32(i * 4, v[i], e));
      }
      var raw = d.buffer.asUint8List().toList();
      if (raw.length > 4) {
        final at = body.length;
        body.add(raw);
        if (body.length.isOdd) body.addByte(0);
        raw = (ByteData(4)..setUint32(0, at, e)).buffer.asUint8List();
      }
      slots[x.key] = [...raw, 0, 0, 0, 0].sublist(0, 4);
    }
    final at = body.length;
    final keys = t.keys.toList()..sort();
    final d = ByteData(2 + keys.length * 12 + 4)..setUint16(0, keys.length, e);
    for (var i = 0; i < keys.length; i++) {
      final (type, v) = t[keys[i]]!;
      final o = 2 + i * 12;
      d
        ..setUint16(o, keys[i], e)
        ..setUint16(o + 2, type, e)
        ..setUint32(o + 4, type == 5 ? v.length ~/ 2 : v.length, e);
      for (var k = 0; k < 4; k++) {
        d.setUint8(o + 8 + k, slots[keys[i]]![k]);
      }
    }
    d.setUint32(2 + keys.length * 12, next(at), e);
    body.add(d.buffer.asUint8List());
    return at;
  }

  final second = secondPage == null ? 0 : writeIfd(secondPage, (_) => 0);
  final first = writeIfd({
    ...tags,
    tiled ? 324 : 273: (4, offsets),
    tiled ? 325 : 279: (4, [for (final b in blocks) b.length]),
  }, (_) => second);
  final out = body.toBytes();
  out.setAll(0, big ? [0x4D, 0x4D, 0, 42] : [0x49, 0x49, 42, 0]);
  ByteData.sublistView(out).setUint32(4, first, e);
  return out;
}

/// Plain TIFF-flavoured LZW encoder, written separately from the decoder under test.
Uint8List lzwEncode(List<int> data) {
  final out = BytesBuilder();
  var acc = 0, n = 0, width = 9;
  void put(int code) {
    acc = (acc << width) | code;
    n += width;
    while (n >= 8) {
      out.addByte((acc >> (n - 8)) & 0xFF);
      n -= 8;
    }
    acc &= (1 << n) - 1;
  }

  var table = <String, int>{};
  var next = 258;
  void reset() {
    table = {for (var i = 0; i < 256; i++) String.fromCharCode(i): i};
    next = 258;
  }

  reset();
  put(256);
  var w = '';
  for (final b in data) {
    final wc = w + String.fromCharCode(b);
    if (table.containsKey(wc)) {
      w = wc;
      continue;
    }
    put(table[w]!);
    table[wc] = next++;
    if (next == 512 || next == 1024 || next == 2048) width++;
    if (next == 4094) {
      put(256);
      reset();
      width = 9;
    }
    w = String.fromCharCode(b);
  }
  if (w.isNotEmpty) put(table[w]!);
  // The decoder has added one more entry by now, which can widen the final code.
  next++;
  if (next == 512 || next == 1024 || next == 2048) width++;
  put(257);
  if (n > 0) out.addByte((acc << (8 - n)) & 0xFF);
  return out.toBytes();
}
