import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/logging/app_log.dart';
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
class TelegramAttempt {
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

  /// After this the server has forgotten it.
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
    final url = Uri.tryParse(text);
    if (url == null || !url.isScheme('https') || url.host != 't.me' || url.port != 443) return null;
    final start = url.queryParametersAll['start'];
    return url.userInfo.isEmpty && start?.length == 1 && start!.single == id ? url : null;
  }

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

/// Keeps the attempt that is under way in the app's secure storage: the phone
/// may end the app while the user is in Telegram. A storage that does not
/// work costs only that. Reads and writes run in the order they were asked
/// for, so a removal is never overtaken by an earlier write.
class TelegramAttemptStore {
  TelegramAttemptStore(this._kv);
  final SecureKeyValueStore _kv;

  static const _entry = 'atlas.telegram.signin.v1';
  static const _patience = Duration(seconds: 5);

  /// No attempt lasts longer: a deadline further ahead means that the phone's
  /// clock was set back.
  static const _longest = Duration(hours: 1);

  Future<void> _last = Future.value();

  /// The attempt whose deadline is after [now]; anything else is removed.
  Future<TelegramAttempt?> read(DateTime now) => _next('read', () async {
    final raw = await _kv.read(_entry).timeout(_patience);
    if (raw == null) return null;
    final attempt = TelegramAttempt.decode(raw);
    if (attempt != null && attempt.deadline.isAfter(now) && attempt.deadline.difference(now) <= _longest) {
      return attempt;
    }
    await _kv.delete(_entry).timeout(_patience);
    return null;
  });

  Future<void> save(TelegramAttempt attempt) =>
      _next('saved', () => _kv.write(_entry, attempt.encode()).timeout(_patience));

  Future<void> remove() => _next('removed', () => _kv.delete(_entry).timeout(_patience));

  Future<T?> _next<T>(String what, Future<T?> Function() op) {
    final done = _last.then<T?>((_) async {
      try {
        return await op();
      } on Object catch (e) {
        AppLog.warn('Telegram sign-in not $what (${e.runtimeType})');
        return null;
      }
    });
    _last = done;
    return done;
  }
}
