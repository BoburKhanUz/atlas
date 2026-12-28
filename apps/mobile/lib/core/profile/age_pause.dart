import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener, mustCallSuper;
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

  /// The refusal of this run: it holds even when it could not be saved.
  DateTime? _refusedAt;

  @override
  Future<bool> build() => _read();

  /// Whether the pause runs now, by the clock: the screens that wait for its
  /// end ask again ([RechecksAgePause]).
  Future<bool> active() async {
    final on = await _read();
    if (ref.mounted) state = AsyncData(on);
    return on;
  }

  Future<bool> _read() async {
    var at = _refusedAt;
    try {
      final raw = await _store.read(_key).timeout(const Duration(seconds: 5));
      final saved = DateTime.tryParse(raw ?? '');
      if (saved != null && (at == null || saved.isAfter(at))) at = saved;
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

/// For a screen the pause closes: it looks again when it opens and when the
/// app comes back to the front, so the pause ends there after its 24 hours.
mixin RechecksAgePause<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  late final AppLifecycleListener _resumes;

  @override
  @mustCallSuper
  void initState() {
    super.initState();
    _resumes = AppLifecycleListener(onResume: _recheck);
    unawaited(Future.microtask(_recheck));
  }

  void _recheck() {
    if (mounted) unawaited(ref.read(agePauseProvider.notifier).active());
  }

  @override
  @mustCallSuper
  void dispose() {
    _resumes.dispose();
    super.dispose();
  }
}
