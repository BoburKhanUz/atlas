import '../../../core/l10n/l10n.dart';
import '../../../core/password/new_password_rules.dart';

/// Client-side checks matching the contract (LoginRequest / RegisterRequest).
abstract final class AuthValidators {
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[A-Za-z]{2,}$');

  static String? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return AppStrings.current.authEmailRequired;
    if (!_email.hasMatch(v)) return AppStrings.current.authEmailInvalid;
    return null;
  }

  static String? loginPassword(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return AppStrings.current.authPasswordRequired;
    if (v.length > 200) return AppStrings.current.authPasswordTooLong;
    return null;
  }

  /// A password being set (registration, the reset by code):
  /// [NewPasswordRules]. Signing in never checks them: passwords set before
  /// the rules keep working.
  static String? newPassword(String? value) => NewPasswordRules.validate(value);
}
