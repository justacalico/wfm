import 'dart:async';

import 'package:crypto/crypto.dart';

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

Future<String> sha256Stream(Stream<List<int>> bytes) async {
  final out = _DigestSink();
  final input = sha256.startChunkedConversion(out);
  await for (final chunk in bytes) {
    input.add(chunk);
  }
  input.close();
  return '${out.value}';
}

Future<String> sha256Bytes(List<int> bytes) =>
    sha256Stream(Stream.value(bytes));
