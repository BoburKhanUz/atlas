import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/links/telegram_url.dart';
import '../../../core/session/attempt_store.dart';
import '../../../core/session/token_store.dart';

/// Where a sign-in through Telegram stands. The first three are of an attempt
/// that goes on, and are kept with it; the other two are how one ended.
enum TelegramStep {
  /// The user gets the code from the bot and types it.
  code,

  /// The code was right and the number has an account: why an SMS code is
  /// needed once.
  proof,

  /// The SMS code is on its way.
  smsCode,

  /// The number has an account, and an SMS code cannot be sent now.
  notLinked,

  /// It expired, was used or took too many wrong codes (the server does not
  /// say which): only a new one goes on.
  over;

  bool get goesOn => index <= smsCode.index;
}

/// One sign-in through the Lookly Telegram bot that is under way
/// (docs/plan/TG-telegram-bot.md, "TG2 design"). [secret] proves to the
/// server that this app started it; [url] opens it in the bot. Neither is
/// ever shown or logged, and [toString] has neither.
@immutable
class TelegramAttempt implements StoredAttempt {
  const TelegramAttempt({
    required this.id,
    required this.secret,
    required this.url,
    required this.deadline,
    this.step = TelegramStep.code,
    this.phone,
    this.resendAt,
  });

  final String id;
  final String secret;
  final Uri url;

  @override
  final DateTime deadline;
  final TelegramStep step;

  /// The number shared with the bot, once the server named it (with the SMS
  /// code); null or empty until then.
  final String? phone;

  /// From when a new SMS code may be asked for; null before the first.
  final DateTime? resendAt;

  TelegramAttempt at(TelegramStep step, {DateTime? deadline, String? phone, DateTime? resendAt}) => TelegramAttempt(
    id: id,
    secret: secret,
    url: url,
    step: step,
    deadline: deadline ?? this.deadline,
    phone: phone ?? this.phone,
    resendAt: resendAt ?? this.resendAt,
  );

  /// [text] as the bot's link for the attempt [id]; null when it is not
  /// `https://t.me/<bot>?start=<id>`, the only kind the app opens.
  static Uri? botLink(String text, {required String id}) {
    final url = telegramUrl(text);
    final start = url?.queryParametersAll['start'];
    return start?.length == 1 && start!.single == id ? url : null;
  }

  @override
  String encode() => jsonEncode({
    'attemptId': id,
    'secret': secret,
    'url': '$url',
    'step': step.name,
    'deadline': deadline.toUtc().toIso8601String(),
    'phone': ?phone,
    'resendAt': ?resendAt?.toUtc().toIso8601String(),
  });

  /// Null when [raw] is not an attempt that goes on.
  static TelegramAttempt? decode(String raw) {
    try {
      if (jsonDecode(raw)
          case {
                'attemptId': final String id,
                'secret': final String secret,
                'url': final String link,
                'step': final String name,
                'deadline': final String deadline,
              } &&
              final Map<String, Object?> json) {
        final url = botLink(link, id: id);
        final step = TelegramStep.values.asNameMap()[name];
        if (url == null || step == null || !step.goesOn) return null;
        final resendAt = json['resendAt'];
        return TelegramAttempt(
          id: id,
          secret: secret,
          url: url,
          step: step,
          deadline: DateTime.parse(deadline),
          phone: json['phone'] as String?,
          resendAt: resendAt == null ? null : DateTime.parse(resendAt as String),
        );
      }
    } on Object {
      // Not ours, or half of it: no attempt.
    }
    return null;
  }

  @override
  String toString() => 'TelegramAttempt(${step.name})';
}

/// Keeps the attempt that is under way in the app's secure storage.
class TelegramAttemptStore {
  TelegramAttemptStore(SecureKeyValueStore kv) : _store = AttemptStore(kv, decode: TelegramAttempt.decode);
  final AttemptStore<TelegramAttempt> _store;

  static const _entry = 'atlas.telegram.signin.v1';

  /// The attempt whose deadline is after [now]; anything else is removed.
  Future<TelegramAttempt?> read(DateTime now) => _store.read(_entry, now);

  Future<void> save(TelegramAttempt attempt) => _store.save(_entry, attempt);

  Future<void> remove() => _store.remove(_entry);
}
