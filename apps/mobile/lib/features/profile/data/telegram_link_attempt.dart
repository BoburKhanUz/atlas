import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/links/telegram_url.dart';
import '../../../core/session/attempt_store.dart';
import '../../../core/session/local_user_data.dart';
import '../../../core/session/token_store.dart';

/// The linking of a Telegram account that is under way: [url] opens it in the
/// bot. It is never shown or logged, and [toString] does not have it.
@immutable
class TelegramLinkAttempt implements StoredAttempt {
  const TelegramLinkAttempt({required this.url, required this.deadline});

  final Uri url;

  @override
  final DateTime deadline;

  /// [text] as the bot's link for a linking; null when it is not
  /// `https://t.me/<bot>?start=ln_…`.
  static Uri? linkUrl(String text) {
    final url = telegramUrl(text);
    final start = url?.queryParametersAll['start'];
    return start?.length == 1 && start!.single.startsWith('ln_') ? url : null;
  }

  @override
  String encode() => jsonEncode({'url': '$url', 'deadline': deadline.toUtc().toIso8601String()});

  /// Null when [raw] is not one.
  static TelegramLinkAttempt? decode(String raw) {
    try {
      if (jsonDecode(raw) case {'url': final String link, 'deadline': final String deadline}) {
        final url = linkUrl(link);
        return url == null ? null : TelegramLinkAttempt(url: url, deadline: DateTime.parse(deadline));
      }
    } on Object {
      // Not ours, or half of it: no attempt.
    }
    return null;
  }

  @override
  String toString() => 'TelegramLinkAttempt';
}

/// Keeps the linking under way in the app's secure storage, per user.
class TelegramLinkAttemptStore {
  TelegramLinkAttemptStore(SecureKeyValueStore kv) : _store = AttemptStore(kv, decode: TelegramLinkAttempt.decode);
  final AttemptStore<TelegramLinkAttempt> _store;

  /// The attempt whose deadline is after [now]; anything else is removed.
  Future<TelegramLinkAttempt?> read(String userId, DateTime now) =>
      _store.read(LocalUserData.telegramLinkKey(userId), now);

  Future<void> save(String userId, TelegramLinkAttempt attempt) =>
      _store.save(LocalUserData.telegramLinkKey(userId), attempt);

  Future<void> remove(String userId) => _store.remove(LocalUserData.telegramLinkKey(userId));
}
