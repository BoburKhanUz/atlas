import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../core/media/image_preparer.dart';
import '../../../core/network/idempotency_key.dart';

/// One user upload action: the prepared bytes, their file name and ONE
/// Idempotency-Key. Every retry of the action sends exactly this job; a new
/// key only ever comes with a new photo ([UploadJob.create]).
@immutable
class UploadJob {
  const UploadJob._(this.idempotencyKey, this.image);

  factory UploadJob.create(PreparedImage image, {Random? random}) => UploadJob._(newIdempotencyKey(random), image);

  /// Recovery after an interrupted upload: the SAME prepared payload (hash
  /// and file name verified by the caller) under its earlier key.
  factory UploadJob.recovered(PreparedImage image, String idempotencyKey) => UploadJob._(idempotencyKey, image);

  final String idempotencyKey;
  final PreparedImage image;

  /// The same image under another key — only for tests that provoke
  /// IDEMPOTENCY_KEY_MISMATCH on purpose.
  @visibleForTesting
  UploadJob withKeyForTest(String key) => UploadJob._(key, image);

  /// No key, no bytes.
  @override
  String toString() => 'UploadJob($image)';
}
