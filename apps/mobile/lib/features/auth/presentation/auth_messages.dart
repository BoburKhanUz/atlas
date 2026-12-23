import '../../../core/l10n/l10n.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';

/// Texts for failed sign-in / registration. For these screens a 401 means
/// wrong credentials (not an expired session) and a 409 an e-mail that is
/// already registered; the backend's own message is the most specific one.
String authFailureMessage(ApiFailure failure) {
  if (failure is ApiHttpFailure) {
    switch (failure.code) {
      case ApiErrorCode.unauthorized:
        return AppStrings.current.authWrongCredentials;
      case ApiErrorCode.conflict:
        return AppStrings.current.authEmailTaken;
      case ApiErrorCode.validationError || ApiErrorCode.badRequest:
        return failure.fieldErrors.isNotEmpty ? failure.fieldErrors.first.message : failure.userMessage;
      default:
        return failure.userMessage;
    }
  }
  return failure.userMessage;
}
