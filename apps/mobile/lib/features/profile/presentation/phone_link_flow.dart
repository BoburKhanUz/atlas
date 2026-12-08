import '../../../core/logging/app_log.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/phone/phone_code_flow.dart';
import '../../../core/profile/providers.dart';
import '../providers.dart';

/// Linking a phone number to the signed-in account from the profile (M8
/// stories 15–17): the shared code flow with the profile's two server calls.
/// A session that ended or a consent to give again are handled by the
/// app's session machinery, as for every profile request: the router moves
/// the user to sign-in or the consent screen.
class PhoneLinkFlow extends PhoneCodeFlow {
  @override
  Future<PhoneCodeSent> sendCode(String phone) => ref.read(phoneLinkRepositoryProvider).requestCode(phone);

  @override
  Future<void> checkCode(String phone, String code) async {
    await ref.read(phoneLinkRepositoryProvider).verify(phone, code);
    await _reloadProfile();
  }

  /// The profile as the server now has it, so the profile shows the number.
  /// A failed read does not undo the link: the profile loads again on its
  /// own.
  Future<void> _reloadProfile() async {
    try {
      final fresh = await ref.read(profileRepositoryProvider).get();
      if (!ref.mounted) return;
      ref.read(profileProvider.notifier).replace(fresh);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('profile not re-read after linking a phone: ${f.describe()}');
      if (ref.mounted) ref.invalidate(profileProvider);
    }
  }

  /// The account's own number is refused with the server's message on the
  /// `phone` field; `PHONE_IN_USE` and the rest have their usual texts.
  @override
  String messageFor(ApiFailure failure) => switch (failure) {
    ApiHttpFailure(code: ApiErrorCode.validationError, :final fieldErrors)
        when fieldErrors.any((e) => e.path == 'phone') =>
      fieldErrors.firstWhere((e) => e.path == 'phone').message,
    _ => super.messageFor(failure),
  };
}
