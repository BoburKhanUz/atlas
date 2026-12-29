import '../app_policy/app_policy.dart';
import '../format/breakable.dart';
import '../format/uz_phone.dart';
import '../l10n/l10n.dart';
import '../network/api_error_code.dart';

/// The two ways a six-digit code reaches the user: by SMS to a phone number
/// (M8) or by e-mail to an address (docs/plan/AU-one-sign-in.md). Everything
/// that differs between the two code flows is here; the flow and its two
/// steps are the same.
enum ContactChannel {
  phone(
    feature: AppFeature.smsSignIn,
    invalidCode: ApiErrorCode.phoneCodeInvalid,
    expiredCode: ApiErrorCode.phoneCodeExpired,
  ),
  email(
    feature: AppFeature.emailSignIn,
    invalidCode: ApiErrorCode.emailCodeInvalid,
    expiredCode: ApiErrorCode.emailCodeExpired,
  );

  const ContactChannel({required this.feature, required this.invalidCode, required this.expiredCode});

  /// The server's switch that says whether it can send these codes.
  final AppFeature feature;

  /// The server's answers for a wrong code and for one that has ended.
  final ApiErrorCode invalidCode;
  final ApiErrorCode expiredCode;

  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[A-Za-z]{2,}$');

  /// [typed] as it is sent to the server (`+998…`, or the address trimmed and
  /// in lower case, as the server stores it); null when it cannot be one.
  String? normalized(String typed) {
    switch (this) {
      case phone:
        return uzPhoneE164(typed);
      case email:
        final address = typed.trim().toLowerCase();
        return _email.hasMatch(address) ? address : null;
    }
  }

  /// Why [typed] cannot be sent, for the field; null when it can.
  String? problemWith(String typed) {
    if (normalized(typed) != null) return null;
    return switch (this) {
      phone => AppStrings.current.phoneIncomplete,
      email => typed.trim().isEmpty ? AppStrings.current.authEmailRequired : AppStrings.current.authEmailInvalid,
    };
  }

  /// [contact] as people read it: the number grouped, the address with
  /// places to break.
  String shown(String contact) => switch (this) {
    phone => formatUzPhone(contact),
    email => breakableEmail(contact),
  };

  /// The channel's name in the API's field errors and in the widget keys.
  String get field => name;
}
