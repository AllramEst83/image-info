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
  TestLayer(this.name, this.l, this.t, this.r, this.b, this.rgb, {this.divider = 0, this.uni});
  final String name;
  final int l, t, r, b;
  final List<int> rgb;
  final int divider; // lsct type
  final String? uni;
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
    recs..i32(l.t)..i32(l.l)..i32(l.b)..i32(l.r)..u16(4);
    for (final id in [0, 1, 2, -1]) {
      recs..u16(id & 0xFFFF)..u32(chLen);
    }
    recs..str('8BIM')..str('norm')..u8(255)..u8(0)..u8(0)..u8(0);
    final extra = W()..u32(0)..u32(0);
    final nm = latin1.encode(l.name.length > 31 ? l.name.substring(0, 31) : l.name);
    extra.u8(nm.length).raw(nm);
    extra.zeros((4 - ((1 + nm.length) % 4)) % 4);
    if (l.divider != 0) {
      extra..str('8BIM')..str('lsct')..u32(4)..u32(l.divider);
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
        final v = id == -1 ? 255 : l.rgb[id];
        data.raw(List.filled(lw * lh, v));
      }
    }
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
