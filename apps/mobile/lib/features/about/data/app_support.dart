import 'package:flutter/foundation.dart';

/// How to reach Lookly, as the server serves it (the owner edits it in the
/// admin panel). Each is null until it is set.
@immutable
class AppSupport {
  const AppSupport({this.email, this.telegram, this.faqUrl});

  final String? email;

  /// A Telegram username without "@".
  final String? telegram;

  /// An https page with the frequently asked questions.
  final String? faqUrl;

  Uri? get emailLink => email == null ? null : Uri(scheme: 'mailto', path: email);
  Uri? get telegramLink => telegram == null ? null : Uri.https('t.me', '/$telegram');
  Uri? get faqLink => faqUrl == null ? null : Uri.tryParse(faqUrl!);

  bool get isEmpty => email == null && telegram == null && faqUrl == null;

  @override
  bool operator ==(Object other) =>
      other is AppSupport && other.email == email && other.telegram == telegram && other.faqUrl == faqUrl;

  @override
  int get hashCode => Object.hash(email, telegram, faqUrl);
}
