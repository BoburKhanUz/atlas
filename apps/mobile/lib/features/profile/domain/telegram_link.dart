import 'package:flutter/foundation.dart';

/// What the Lookly bot can send to a linked Telegram account
/// (docs/plan/TG-telegram-bot.md, TG3).
enum TelegramNotice { newSignIn, premium, garmentAnalysis, morningOutfit }

/// What the user chose to get, and when and for which city the morning
/// outfit is made.
@immutable
class TelegramNoticeSettings {
  const TelegramNoticeSettings({required this.on, required this.morningTime, this.morningCity});

  final Set<TelegramNotice> on;

  /// "08:00", by Tashkent time: one of [morningTimes].
  final String morningTime;

  /// The id of one of the app's cities. The server keeps it only while the
  /// morning outfit is on, and needs it then.
  final String? morningCity;

  /// 05:00 to 12:00 in half hours.
  static final List<String> morningTimes = [
    for (var m = 5 * 60; m <= 12 * 60; m += 30)
      '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}',
  ];

  bool isOn(TelegramNotice notice) => on.contains(notice);

  TelegramNoticeSettings turned(TelegramNotice notice, {required bool on}) => TelegramNoticeSettings(
    on: on ? {...this.on, notice} : this.on.difference({notice}),
    morningTime: morningTime,
    morningCity: morningCity,
  );

  TelegramNoticeSettings morning({String? time, String? city}) =>
      TelegramNoticeSettings(on: on, morningTime: time ?? morningTime, morningCity: city ?? morningCity);

  @override
  bool operator ==(Object other) =>
      other is TelegramNoticeSettings &&
      setEquals(other.on, on) &&
      other.morningTime == morningTime &&
      other.morningCity == morningCity;

  @override
  int get hashCode => Object.hash(Object.hashAllUnordered(on), morningTime, morningCity);
}

/// The Telegram account linked to the user's account, as the server has it.
/// The server keeps only its id, so nothing names it.
@immutable
class TelegramLink {
  const TelegramLink({
    this.linked = false,
    this.since,
    this.blocked = false,
    this.bot,
    this.canUnlink = false,
    this.offered = const {},
    this.settings,
  });

  final bool linked;
  final DateTime? since;

  /// The bot cannot write to the user, so nothing is sent: they blocked it, or
  /// never started one connected since.
  final bool blocked;

  /// The bot in Telegram; null while none is connected.
  final Uri? bot;

  /// Unlinking would leave another way in.
  final bool canUnlink;

  /// The kinds of message the bot sends now (the owner's switches): only
  /// these are shown.
  final Set<TelegramNotice> offered;

  /// Null while nothing is linked.
  final TelegramNoticeSettings? settings;
}
