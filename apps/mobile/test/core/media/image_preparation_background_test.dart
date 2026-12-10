import 'dart:async';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:atlas_mobile/core/media/image_preparer.dart';
import 'package:atlas_mobile/core/media/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/jpeg_fixtures.dart';

class _Compressor implements ImageCompressor {
  _Compressor(this.out);
  final Uint8List out;

  @override
  Future<Uint8List> toJpeg(Uint8List source, {required int quality, int? targetShortestSide}) async => out;
}

/// [jpeg] with [extra] bytes of entropy-coded data before its end marker:
/// a photo-sized scan, read byte by byte by every check.
Uint8List withLongScan(Uint8List jpeg, int extra) {
  final random = Random(1);
  final filler = Uint8List(extra);
  for (var i = 0; i < extra; i++) {
    filler[i] = random.nextInt(0xFF); // never 0xFF: no marker inside the scan
  }
  return (BytesBuilder(copy: false)
        ..add(jpeg.sublist(0, jpeg.length - 2))
        ..add(filler)
        ..add(jpeg.sublist(jpeg.length - 2)))
      .toBytes();
}

void main() {
  test('checking a photo-sized JPEG leaves the UI isolate free to run meanwhile', () async {
    final source = withLongScan(fixtureBytes('plain_landscape.jpg'), 7 * 1024 * 1024);
    final preparer = ImagePreparer(_Compressor(source));
    var ticks = 0;
    final timer = Timer.periodic(const Duration(milliseconds: 1), (_) => ticks++);
    addTearDown(timer.cancel);
    final prepared = await preparer.prepare(source, originalName: 'photo.jpg');
    timer.cancel();
    expect(prepared.bytes.length, greaterThan(7 * 1024 * 1024));
    expect(ticks, greaterThan(10), reason: 'the isolate that runs the screen was blocked by the JPEG checks');
  });

  test('the app prepares photos with the checks on another isolate', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(imagePreparerProvider).run, Isolate.run);
  });
}
