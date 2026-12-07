import 'dart:math';

import 'package:atlas_mobile/core/network/idempotency_key.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('22 URL-safe characters, as the contract allows', () {
    for (var i = 0; i < 200; i++) {
      expect(newIdempotencyKey(), matches(RegExp(r'^[A-Za-z0-9_-]{22}$')));
    }
  });

  test('a new key each time; the same random source gives the same key', () {
    expect(newIdempotencyKey(), isNot(newIdempotencyKey()));
    expect(newIdempotencyKey(Random(1)), newIdempotencyKey(Random(1)));
  });
}
