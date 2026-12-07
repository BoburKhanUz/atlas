import 'dart:convert';
import 'dart:math';

/// A new Idempotency-Key: 128 random bits, URL-safe base64 without padding
/// (22 characters, matches the contract's `^[A-Za-z0-9_-]{8,128}$`).
String newIdempotencyKey([Random? random]) {
  final r = random ?? Random.secure();
  final bytes = List<int>.generate(16, (_) => r.nextInt(256));
  return base64Url.encode(bytes).replaceAll('=', '');
}
