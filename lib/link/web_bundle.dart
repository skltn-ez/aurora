/// The browser version of Aurora inside the phone app: one file that holds
/// every page file, each packed on its own.
///
/// Layout: four bytes with the length of the index, the index as JSON
/// (path to [offset, length]), then the gzip data of each file.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

const String kWebBundleAsset = 'assets/web/aurora_web.bin';
const String kWebVersionAsset = 'assets/web/version.txt';

Uint8List packWebBundle(Map<String, List<int>> files) {
  final Map<String, List<int>> index = <String, List<int>>{};
  final BytesBuilder data = BytesBuilder(copy: false);
  for (final String path in files.keys.toList()..sort()) {
    final List<int> packed = GZipCodec(level: 9).encode(files[path]!);
    index[path] = <int>[data.length, packed.length];
    data.add(packed);
  }
  final List<int> head = utf8.encode(jsonEncode(index));
  final ByteData size = ByteData(4)..setUint32(0, head.length);
  return (BytesBuilder(copy: false)
        ..add(size.buffer.asUint8List())
        ..add(head)
        ..add(data.takeBytes()))
      .takeBytes();
}

final class WebBundle {
  WebBundle(ByteData raw)
    : _bytes = raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes) {
    final int head = raw.getUint32(0);
    _start = 4 + head;
    final Map<String, Object?> index = jsonDecode(
      utf8.decode(Uint8List.sublistView(_bytes, 4, _start)),
    ) as Map<String, Object?>;
    for (final MapEntry<String, Object?> e in index.entries) {
      final List<Object?> at = e.value! as List<Object?>;
      _index[e.key] = (offset: at[0]! as int, length: at[1]! as int);
    }
  }

  final Uint8List _bytes;
  late final int _start;
  final Map<String, ({int offset, int length})> _index =
      <String, ({int offset, int length})>{};

  Iterable<String> get paths => _index.keys;

  /// One file, unpacked. Null when there is no such file.
  ({List<int> bytes, String type})? read(String path) {
    final ({int offset, int length})? at = _index[path];
    if (at == null) return null;
    final int from = _start + at.offset;
    return (
      bytes: gzip.decode(Uint8List.sublistView(_bytes, from, from + at.length)),
      type: webTypeOf(path),
    );
  }
}

String webTypeOf(String path) {
  final int dot = path.lastIndexOf('.');
  return switch (dot < 0 ? '' : path.substring(dot + 1).toLowerCase()) {
    'html' => 'text/html; charset=utf-8',
    'js' => 'text/javascript; charset=utf-8',
    'json' => 'application/json',
    'wasm' => 'application/wasm',
    'png' => 'image/png',
    'ttf' => 'font/ttf',
    'otf' => 'font/otf',
    'woff2' => 'font/woff2',
    'txt' => 'text/plain; charset=utf-8',
    _ => 'application/octet-stream',
  };
}
