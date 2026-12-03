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

  // The app opens these links outside itself, so it checks each value as
  // the server does (apps/api/internal/appsettings) and opens nothing
  // else, even if such a value ever reached it.

  /// The API's email rule (`platform.ValidEmail`): no "?", "&", "%" or
  /// spaces, so the mail app gets a bare address and nothing more.
  static final _email = RegExp(r"^[A-Za-z0-9_'+\-.]*[A-Za-z0-9_+\-]@([A-Za-z0-9][A-Za-z0-9\-]*\.)+[A-Za-z]{2,}$");
  static final _telegram = RegExp(r'^[A-Za-z0-9_]{5,32}$');
  static final _printableAscii = RegExp(r'^[!-~]+$');

  Uri? get emailLink => switch (email) {
    final e? when !e.startsWith('.') && !e.contains('..') && _email.hasMatch(e) => Uri(scheme: 'mailto', path: e),
    _ => null,
  };

  Uri? get telegramLink => switch (telegram) {
    final t? when _telegram.hasMatch(t) => Uri.https('t.me', '/$t'),
    _ => null,
  };

  /// Only an https page with a host and no user or password.
  Uri? get faqLink {
    final url = faqUrl;
    if (url == null || url.length > 2048 || !url.startsWith('https://') || !_printableAscii.hasMatch(url)) return null;
    final link = Uri.tryParse(url);
    return link != null && link.scheme == 'https' && link.host.isNotEmpty && link.userInfo.isEmpty ? link : null;
  }

  /// Nothing that can be opened (no empty "Yordam" card).
  bool get isEmpty => emailLink == null && telegramLink == null && faqLink == null;

  @override
  bool operator ==(Object other) =>
      other is AppSupport && other.email == email && other.telegram == telegram && other.faqUrl == faqUrl;

  @override
  int get hashCode => Object.hash(email, telegram, faqUrl);
}
