import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:wfm/hash.dart';

void main() {
  test('sha256 streams and byte lists match the known digest', () async {
    const expected =
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
    expect(await sha256Bytes('abc'.codeUnits), expected);
    expect(
      await sha256Stream(Stream.fromIterable([
        Uint8List.fromList('a'.codeUnits),
        Uint8List.fromList('bc'.codeUnits),
      ])),
      expected,
    );
  });
}
