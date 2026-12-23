import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class _LimitedSink extends ByteConversionSink {
  _LimitedSink(this.max);
  final int max;
  final out = BytesBuilder(copy: false);

  @override
  void add(List<int> chunk) {
    final room = max - out.length;
    if (chunk.length > room) {
      if (room > 0) out.add(Uint8List.fromList(chunk.sublist(0, room)));
      throw const _LimitReached();
    }
    out.add(chunk is Uint8List ? chunk : Uint8List.fromList(chunk));
  }

  @override
  void close() {}
}

class _LimitReached implements Exception {
  const _LimitReached();
}

/// Inflates zlib data but never produces more than [max] bytes, so a tiny hostile file
/// cannot fill the memory. Damaged data returns what could be read before the damage.
({Uint8List bytes, bool clean}) inflateLimited(Uint8List data, int max) {
  final sink = _LimitedSink(max);
  var clean = true;
  try {
    final input = ZLibDecoder().startChunkedConversion(sink);
    const step = 4096;
    for (var i = 0; i < data.length; i += step) {
      input.add(Uint8List.sublistView(data, i, i + step > data.length ? data.length : i + step));
    }
    input.close();
  } catch (_) {
    clean = false;
  }
  return (bytes: sink.out.takeBytes(), clean: clean);
}
