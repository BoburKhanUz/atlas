import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:atlas_mobile/core/media/providers.dart';
import 'package:atlas_mobile/core/media/sha256.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('hashing in the background gives the same digest', () async {
    expect(
      await sha256HexInBackground(Uint8List.fromList(ascii.encode('abc'))),
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );
  });

  test('a photo-sized hash leaves the UI isolate free to run meanwhile', () async {
    // Eight megabytes, the largest prepared photo: well over a frame to hash.
    final photo = Uint8List(8 * 1024 * 1024);
    var ticks = 0;
    final timer = Timer.periodic(const Duration(milliseconds: 1), (_) => ticks++);
    addTearDown(timer.cancel);
    final digest = await sha256HexInBackground(photo);
    timer.cancel();
    // Worked out independently (Python hashlib over 8 MiB of zero bytes).
    expect(digest, '2daeb1f36095b44b318410b3f4e8b5d989dcc7bb023d1426c492dab0a3053e74');
    expect(ticks, greaterThan(3), reason: 'the isolate that runs the screen was blocked while hashing');
  });

  test('the upload flow hashes through the background hasher', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(contentHasherProvider), sha256HexInBackground);
  });
}
