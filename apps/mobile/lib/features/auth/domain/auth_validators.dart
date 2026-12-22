import '../../../core/password/new_password_rules.dart';

/// Client-side checks matching the contract (LoginRequest / RegisterRequest).
abstract final class AuthValidators {
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[A-Za-z]{2,}$');

  static String? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Emailni kiriting';
    if (!_email.hasMatch(v)) return 'Email noto‘g‘ri ko‘rinishda';
    return null;
  }

  static String? loginPassword(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return 'Parolni kiriting';
    if (v.length > 200) return 'Parol juda uzun';
    return null;
  }

  /// A password being set (registration, the reset by code):
  /// [NewPasswordRules]. Signing in never checks them: passwords set before
  /// the rules keep working.
  static String? newPassword(String? value) => NewPasswordRules.validate(value);
}
