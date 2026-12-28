import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logging/app_log.dart';
import '../session/providers.dart';
import '../session/token_store.dart';
import 'providers.dart';

/// After someone confirmed a birth date under 18, this phone takes no other
/// birth date for [length], so that a second try with an older date does not
/// simply pass. It belongs to the phone, not to an account, and holds only
/// the time of the refusal, never the date typed.
///
/// It is a hurdle, not a proof of age: clearing the app's data or another
/// phone goes around it (ADR 0024).
class AgePause extends AsyncNotifier<bool> {
  static const length = Duration(hours: 24);
  static const _key = 'atlas.age.refused.v1';

  SecureKeyValueStore get _store => ref.read(secureKeyValueStoreProvider);
  DateTime _now() => ref.read(birthDateClockProvider)().toUtc();

  /// Set when a refusal could not be saved: it still holds in this run.
  DateTime? _refusedAt;

  @override
  Future<bool> build() => _read();

  /// Whether the pause runs now (read again: it ends while a screen is open).
  Future<bool> active() async {
    final on = await _read();
    if (ref.mounted) state = AsyncData(on);
    return on;
  }

  Future<bool> _read() async {
    var at = _refusedAt;
    try {
      final raw = await _store.read(_key).timeout(const Duration(seconds: 5));
      at = DateTime.tryParse(raw ?? '') ?? at;
    } on Object catch (e) {
      AppLog.warn('age pause unreadable (${e.runtimeType})');
    }
    if (at == null) return false;
    final since = _now().difference(at);
    // A refusal "in the future" comes from a clock set back since: it must
    // not hold someone for years.
    return !since.isNegative && since < length;
  }

  /// A birth date under 18 was confirmed now.
  Future<void> begin() async {
    final at = _refusedAt = _now();
    state = const AsyncData(true);
    try {
      await _store.write(_key, at.toIso8601String()).timeout(const Duration(seconds: 5));
    } on Object catch (e) {
      AppLog.warn('age pause not saved (${e.runtimeType})');
    }
  }
}

final agePauseProvider = AsyncNotifierProvider<AgePause, bool>(AgePause.new);
