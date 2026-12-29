import '../logging/app_log.dart';
import 'token_store.dart';

/// Something under way that the app keeps in its secure storage while it
/// lasts, as the phone may end the app while Telegram is in front (a sign-in
/// or a linking through the Lookly bot).
abstract interface class StoredAttempt {
  /// After this the server has forgotten it.
  DateTime get deadline;

  String encode();
}

/// Keeps one [StoredAttempt] under a key. A storage that does not work costs
/// only that the attempt is not restored. Reads and writes run in the order
/// they were asked for, so a removal is never overtaken by an earlier write.
class AttemptStore<T extends StoredAttempt> {
  AttemptStore(this._kv, {required this._decode});
  final SecureKeyValueStore _kv;

  /// Null when the text is not an attempt that goes on.
  final T? Function(String raw) _decode;

  static const _patience = Duration(seconds: 5);

  /// No attempt lasts longer: a deadline further ahead means that the phone's
  /// clock was set back.
  static const _longest = Duration(hours: 1);

  Future<void> _last = Future.value();

  /// The attempt whose deadline is after [now]; anything else is removed.
  Future<T?> read(String key, DateTime now) => _next('read', () async {
    final raw = await _kv.read(key).timeout(_patience);
    if (raw == null) return null;
    final attempt = _decode(raw);
    if (attempt != null && attempt.deadline.isAfter(now) && attempt.deadline.difference(now) <= _longest) {
      return attempt;
    }
    await _kv.delete(key).timeout(_patience);
    return null;
  });

  Future<void> save(String key, T attempt) => _next('saved', () => _kv.write(key, attempt.encode()).timeout(_patience));

  Future<void> remove(String key) => _next('removed', () => _kv.delete(key).timeout(_patience));

  Future<R?> _next<R>(String what, Future<R?> Function() op) {
    final done = _last.then<R?>((_) async {
      try {
        return await op();
      } on Object catch (e) {
        AppLog.warn('$T not $what (${e.runtimeType})');
        return null;
      }
    });
    _last = done;
    return done;
  }
}
