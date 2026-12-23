import '../l10n/l10n.dart';

/// The rules of a new password, as the server applies them (owner decision,
/// 2026-11-28): at least 8 characters (UTF-16 code units, like the server),
/// with at least one letter (any script) and one digit 0-9. Registration,
/// the reset by code and the password change all check them; signing in
/// never does, so passwords set before the rules keep working.
abstract final class NewPasswordRules {
  static const minLength = 8;
  static final _letter = RegExp(r'\p{L}', unicode: true);
  static final _digit = RegExp('[0-9]');

  static bool longEnough(String v) => v.length >= minLength;
  static bool lettersAndDigits(String v) => _letter.hasMatch(v) && _digit.hasMatch(v);

  static String get message => AppStrings.current.passwordRules;
  static String get tooLong => AppStrings.current.authPasswordTooLong;
  static String get mismatch => AppStrings.current.passwordMismatch;

  /// The form check of a password being set: null when it follows the rules.
  static String? validate(String? value) {
    final v = value ?? '';
    if (v.length > 200) return tooLong;
    if (!longEnough(v) || !lettersAndDigits(v)) return message;
    return null;
  }

  /// The check of the repeated password against [password].
  static String? repeated(String? value, String password) => (value ?? '') == password ? null : mismatch;
}
