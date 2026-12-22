import 'dart:convert';
import 'dart:typed_data';

/// Cursor-style reader over a byte buffer with selectable endianness.
class ByteReader {
  ByteReader(this.bytes, {this.endian = Endian.big, int offset = 0})
      : data = ByteData.sublistView(bytes),
        pos = offset;

  final Uint8List bytes;
  final ByteData data;
  Endian endian;
  int pos;

  int get length => bytes.length;
  int get remaining => bytes.length - pos;
  bool get atEnd => pos >= bytes.length;

  void skip(int n) => pos += n;

  int u8() => bytes[pos++];
  int i8() {
    final v = bytes[pos++];
    return v > 127 ? v - 256 : v;
  }

  int u16() {
    final v = data.getUint16(pos, endian);
    pos += 2;
    return v;
  }

  int i16() {
    final v = data.getInt16(pos, endian);
    pos += 2;
    return v;
  }

  int u32() {
    final v = data.getUint32(pos, endian);
    pos += 4;
    return v;
  }

  int i32() {
    final v = data.getInt32(pos, endian);
    pos += 4;
    return v;
  }

  int u64() {
    final v = data.getUint64(pos, endian);
    pos += 8;
    return v;
  }

  double f64() {
    final v = data.getFloat64(pos, endian);
    pos += 8;
    return v;
  }

  Uint8List take(int n) {
    final v = Uint8List.sublistView(bytes, pos, pos + n);
    pos += n;
    return v;
  }

  String ascii(int n) {
    final s = String.fromCharCodes(bytes, pos, pos + n);
    pos += n;
    return s;
  }

  String latin1String(int n) {
    final s = latin1.decode(bytes.sublist(pos, pos + n), allowInvalid: true);
    pos += n;
    return s;
  }

  String utf8String(int n) {
    final s = utf8.decode(bytes.sublist(pos, pos + n), allowMalformed: true);
    pos += n;
    return s;
  }

  /// UTF-16 big-endian string of [chars] code units.
  String utf16be(int chars) {
    final units = <int>[];
    for (var i = 0; i < chars; i++) {
      units.add(data.getUint16(pos, Endian.big));
      pos += 2;
    }
    return String.fromCharCodes(units);
  }
}

/// Reads a null-terminated Latin-1 string from [b] starting at [start].
(String, int) readCString(Uint8List b, int start) {
  var i = start;
  while (i < b.length && b[i] != 0) {
    i++;
  }
  return (latin1.decode(b.sublist(start, i), allowInvalid: true), i + 1);
}
