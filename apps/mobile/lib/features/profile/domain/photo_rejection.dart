import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';

/// Why the server refused a selfie (422), so the screen can advise on the
/// next photo.
enum PhotoRejection {
  /// PHOTO_QUALITY_TOO_LOW, reason `too_dark`.
  tooDark,

  /// PHOTO_QUALITY_TOO_LOW, reason `overexposed`.
  overexposed,

  /// PHOTO_QUALITY_TOO_LOW, reason `blurry`.
  blurry,

  /// PHOTO_QUALITY_TOO_LOW, reason `background` (face and background could
  /// not be told apart).
  background,

  /// PHOTO_QUALITY_TOO_LOW with no other advice: no reason, `low_detail`,
  /// or a reason the app does not know.
  lowQuality,

  /// SKIN_NOT_VISIBLE.
  skinNotVisible,

  /// IMAGE_DIMENSIONS.
  tooSmall,

  /// Anything else (INVALID_IMAGE, a newer code, no server answer).
  other,
}

/// The kind of refusal in [failure]: its code and, for PHOTO_QUALITY_TOO_LOW,
/// the first field error at path `reason`.
PhotoRejection photoRejectionOf(ApiFailure? failure) {
  if (failure is! ApiHttpFailure) return PhotoRejection.other;
  final reason = failure.fieldErrors.where((e) => e.path == 'reason').firstOrNull?.message;
  return switch (failure.code) {
    ApiErrorCode.photoQualityTooLow => switch (reason) {
      'too_dark' => PhotoRejection.tooDark,
      'overexposed' => PhotoRejection.overexposed,
      'blurry' => PhotoRejection.blurry,
      'background' => PhotoRejection.background,
      _ => PhotoRejection.lowQuality,
    },
    ApiErrorCode.skinNotVisible => PhotoRejection.skinNotVisible,
    ApiErrorCode.imageDimensions => PhotoRejection.tooSmall,
    _ => PhotoRejection.other,
  };
}
