import 'dart:async';

import 'package:flutter/widgets.dart';

import '../logging/app_log.dart';
import '../network/api_failure.dart';
import '../network/connectivity.dart';
import '../session/local_user_data.dart';
import '../session/session_controller.dart';
import '../session/token_store.dart';
import 'app_language.dart';
import 'language_repository.dart';

/// Whether this install has its language yet (docs/plan/M3.md).
enum LanguageStatus {
  /// Reading the choice, or working out the proposal (a moment at start).
  checking,

  /// Not chosen on this install yet: a signed-out user sees the language
  /// screen first, with the proposed language already chosen.
  required,

  /// Chosen (on the language screen or in the profile).
  chosen,
}

/// The app's language: the choice kept on the phone, the proposal for a new
/// install, and the copy in the signed-in user's profile.
///
/// The proposal is the phone's language when it is Uzbek, English or
/// Russian; else the server's, from the country of the caller's address;
/// else Uzbek. Without a network the server is not asked. A user who is
/// signed in without a choice installed an older app that had Uzbek only:
/// they keep Uzbek, and can change it in the profile.
///
/// The choice lives in the app's key-value store under [storageKey], per
/// install (a reinstall asks again). Once signed in, it is saved in the
/// profile; [LocalUserData.languageSyncedKey] remembers what the server has,
/// so it is sent again only after a change or a failure.
class AppLanguageController extends ChangeNotifier {
  AppLanguageController({
    required this._store,
    required this._session,
    required this._current,
    required this._repository,
    required this._network,
    required Locale deviceLocale,
    this.proposalWait = const Duration(seconds: 4),
    this._onChanged,
  }) : phoneLanguage = AppLanguage.fromTag(deviceLocale.toLanguageTag()),
       _initial = _current.value {
    _session.addListener(_onSession);
    unawaited(_load());
  }

  static const storageKey = 'atlas.language.v1';

  final SecureKeyValueStore _store;
  final SessionController _session;
  final CurrentLanguage _current;
  final LanguageRepository _repository;
  final DeviceNetwork _network;

  /// Called after the user changed the language in the profile (the app
  /// reads the server's texts again in it).
  final VoidCallback? _onChanged;

  /// How long the server's proposal is waited for before Uzbek is used.
  final Duration proposalWait;

  /// The phone's own language when it is one of the three, else null.
  final AppLanguage? phoneLanguage;

  /// The language shown before the choice was read (Uzbek): kept, in memory
  /// only, for a signed-in user whose choice could not be read.
  final AppLanguage _initial;

  LanguageStatus _status = LanguageStatus.checking;
  bool _loaded = false;

  /// The stored choice could not be read (the store failed or timed out):
  /// nothing is written or sent for it until a read succeeds ([resumed]).
  bool _readFailed = false;
  bool _disposed = false;
  bool _syncing = false;

  LanguageStatus get status => _status;

  /// The language the app shows: the choice, or while none is made the
  /// proposal (or the one tapped on the language screen).
  AppLanguage get language => _current.value;

  Future<void> _load() async {
    final (read, stored) = await _readChoice();
    if (_disposed) return;
    if (stored != null) {
      _finishLoad(stored, LanguageStatus.chosen);
      return;
    }
    // Unreadable: a signed-out user is asked again (choosing twice is
    // harmless); a signed-in one keeps what is shown ([_onSession]).
    _readFailed = !read;
    final proposal = await _propose();
    if (_disposed) return;
    _finishLoad(proposal, LanguageStatus.required);
  }

  /// Whether the store answered, and the choice it holds.
  Future<(bool, AppLanguage?)> _readChoice() async {
    try {
      final raw = await _store.read(storageKey).timeout(const Duration(seconds: 5));
      return (true, AppLanguage.fromTag(raw));
    } on Object catch (e) {
      AppLog.warn('language choice unreadable (${e.runtimeType})');
      return (false, null);
    }
  }

  void _finishLoad(AppLanguage language, LanguageStatus status) {
    _loaded = true;
    _show(language, reload: status == LanguageStatus.chosen);
    _set(status);
    _onSession();
  }

  /// Shows [language]. With [reload], what was already loaded in another
  /// language (the server's texts, the scheduled reminders) is made again in
  /// it: a signed-in start reads its data before the choice is read.
  void _show(AppLanguage language, {required bool reload}) {
    final changed = language != _current.value;
    _current.value = language;
    if (changed && reload) _onChanged?.call();
  }

  /// The app came back to the foreground: a choice that could not be read
  /// at start is read again.
  Future<void> resumed() async {
    if (!_readFailed || _disposed) return;
    final (read, stored) = await _readChoice();
    if (!read || _disposed || !_readFailed) return;
    _readFailed = false;
    if (stored != null) {
      _show(stored, reload: true);
      _set(LanguageStatus.chosen);
      notifyListeners();
      if (_session.state.hasSession) unawaited(_sync());
      return;
    }
    _onSession();
  }

  Future<AppLanguage> _propose() async {
    if (phoneLanguage case final phone?) return phone;
    try {
      if (!await _network.hasNetwork()) return AppLanguage.uz;
      return await _repository.proposal().timeout(proposalWait) ?? AppLanguage.uz;
    } on ApiFailure catch (f) {
      AppLog.warn('language proposal not received: ${f.describe()}');
    } on TimeoutException {
      AppLog.warn('language proposal not received in time');
    } on Object catch (e) {
      AppLog.warn('language proposal failed (${e.runtimeType})');
    }
    return AppLanguage.uz;
  }

  void _onSession() {
    if (!_loaded || _disposed || !_session.state.hasSession) return;
    if (_readFailed) {
      // The choice may be on the phone but could not be read: shown as
      // before the read, never written or sent, read again at [resumed].
      if (_status != LanguageStatus.chosen) {
        _show(_initial, reload: true);
        _set(LanguageStatus.chosen);
      }
      return;
    }
    if (_status != LanguageStatus.chosen) {
      // Signed in and the phone holds no choice: an older install (Uzbek
      // only).
      unawaited(_keep(AppLanguage.uz));
      return;
    }
    unawaited(_sync());
  }

  /// Shows [language] on the language screen; nothing is kept until
  /// [confirm].
  void select(AppLanguage language) {
    if (_status != LanguageStatus.required) return;
    _current.value = language;
    notifyListeners();
  }

  /// "Davom etish" on the language screen: the shown language is the choice.
  Future<void> confirm() => _keep(_current.value);

  /// The profile's language picker: shown at once (the server's texts and
  /// the reminders made again in it without waiting for the network), kept,
  /// and saved in the profile.
  Future<void> change(AppLanguage language) async {
    _show(language, reload: true);
    await _keep(language);
  }

  Future<void> _keep(AppLanguage language) async {
    // An explicit choice: kept and sent even if the stored one was unreadable.
    _readFailed = false;
    _current.value = language;
    _set(LanguageStatus.chosen);
    notifyListeners();
    try {
      await _store.write(storageKey, language.name).timeout(const Duration(seconds: 5));
    } on Object catch (e) {
      // Kept for this run; the next start asks again.
      AppLog.warn('language choice not saved (${e.runtimeType})');
    }
    if (_session.state.hasSession) await _sync();
  }

  /// Sends the choice to the profile unless the server already has it: the
  /// choice made on this phone wins over the profile's (the first screen
  /// always makes one). A failure is logged and tried again at the next
  /// change of the session (a start, a sign-in, a token refresh) or of the
  /// language.
  Future<void> _sync() async {
    if (_syncing) return;
    _syncing = true;
    try {
      AppLanguage? sent;
      while (!_disposed) {
        final userId = _session.state.user?.id;
        if (userId == null || _status != LanguageStatus.chosen) return;
        final language = _current.value;
        // Sent in this run, and not changed since.
        if (language == sent) return;
        final key = LocalUserData.languageSyncedKey(userId);
        if (sent == null) {
          String? synced;
          try {
            synced = await _store.read(key).timeout(const Duration(seconds: 5));
          } on Object catch (e) {
            AppLog.warn('language sync marker unreadable (${e.runtimeType})');
          }
          if (synced == language.name) return;
        }
        final saved = await _repository.saveToProfile(language);
        sent = language;
        // Marked as the server's only when its answer says so: a server that
        // ignored the field is asked again at the next start.
        if (saved != language) {
          AppLog.warn('the profile answered without the language sent');
          continue;
        }
        try {
          await _store.write(key, language.name).timeout(const Duration(seconds: 5));
        } on Object catch (e) {
          AppLog.warn('language sync marker not saved (${e.runtimeType})');
        }
      }
    } on ApiFailure catch (f) {
      AppLog.warn('language not saved to the profile: ${f.describe()}');
    } on Object catch (e) {
      AppLog.warn('language not saved to the profile (${e.runtimeType})');
    } finally {
      _syncing = false;
    }
  }

  void _set(LanguageStatus next) {
    if (_disposed || next == _status) return;
    _status = next;
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _session.removeListener(_onSession);
    super.dispose();
  }
}
