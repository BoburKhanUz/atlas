// Why the server refused a selfie, read from its error (code and the
// `reason` field error of PHOTO_QUALITY_TOO_LOW).
import 'package:atlas_mobile/core/network/api_error_code.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/features/profile/domain/photo_rejection.dart';
import 'package:flutter_test/flutter_test.dart';

ApiHttpFailure _refused(String code, {List<FieldError> fieldErrors = const []}) =>
    ApiHttpFailure(statusCode: 422, code: ApiErrorCode.fromWire(code), fieldErrors: fieldErrors);

void main() {
  test('photo quality too low: the reason the server gives', () {
    for (final (reason, expected) in [
      ('too_dark', PhotoRejection.tooDark),
      ('overexposed', PhotoRejection.overexposed),
      ('blurry', PhotoRejection.blurry),
      ('background', PhotoRejection.background),
      ('a_newer_reason', PhotoRejection.lowQuality),
    ]) {
      expect(
        photoRejectionOf(_refused('PHOTO_QUALITY_TOO_LOW', fieldErrors: [FieldError('reason', reason)])),
        expected,
        reason: reason,
      );
    }
  });

  test('photo quality too low without a reason, or with it under another field: low quality', () {
    expect(photoRejectionOf(_refused('PHOTO_QUALITY_TOO_LOW')), PhotoRejection.lowQuality);
    expect(
      photoRejectionOf(_refused('PHOTO_QUALITY_TOO_LOW', fieldErrors: const [FieldError('image', 'blurry')])),
      PhotoRejection.lowQuality,
    );
  });

  test('the first "reason" wins when the server sends more than one', () {
    expect(
      photoRejectionOf(
        _refused(
          'PHOTO_QUALITY_TOO_LOW',
          fieldErrors: const [
            FieldError('image', 'x'),
            FieldError('reason', 'blurry'),
            FieldError('reason', 'too_dark'),
          ],
        ),
      ),
      PhotoRejection.blurry,
    );
  });

  test('skin not visible, too small, anything else', () {
    expect(photoRejectionOf(_refused('SKIN_NOT_VISIBLE')), PhotoRejection.skinNotVisible);
    expect(photoRejectionOf(_refused('IMAGE_DIMENSIONS')), PhotoRejection.tooSmall);
    expect(photoRejectionOf(_refused('INVALID_IMAGE')), PhotoRejection.other);
    expect(photoRejectionOf(_refused('SOMETHING_NEW')), PhotoRejection.other);
    expect(
      photoRejectionOf(_refused('SKIN_NOT_VISIBLE', fieldErrors: const [FieldError('reason', 'blurry')])),
      PhotoRejection.skinNotVisible,
      reason: 'a reason only counts for PHOTO_QUALITY_TOO_LOW',
    );
  });

  test('no failure, or one that is not the server\'s answer: other', () {
    expect(photoRejectionOf(null), PhotoRejection.other);
    expect(photoRejectionOf(const NoNetworkFailure()), PhotoRejection.other);
  });
}
