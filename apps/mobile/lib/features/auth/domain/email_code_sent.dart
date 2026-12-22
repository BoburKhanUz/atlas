import 'package:flutter/foundation.dart';

/// The server's answer to "e-mail a code" (`EmailCodeResponse`, B9).
@immutable
class EmailCodeSent {
  const EmailCodeSent({required this.email, required this.resendAfter});

  /// The address, as the server stores it (trimmed, lower case).
  final String email;

  /// How long until a new code may be asked for.
  final Duration resendAfter;
}
