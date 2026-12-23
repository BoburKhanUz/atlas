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
  }) : phoneLanguage = AppLanguage.fromTag(deviceLocale.toLanguageTag()) {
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

  LanguageStatus _status = LanguageStatus.checking;
  bool _loaded = false;
  bool _disposed = false;
  bool _syncing = false;

  LanguageStatus get status => _status;

  /// The language the app shows: the choice, or while none is made the
  /// proposal (or the one tapped on the language screen).
  AppLanguage get language => _current.value;

  Future<void> _load() async {
    String? raw;
    try {
      raw = await _store.read(storageKey).timeout(const Duration(seconds: 5));
    } on Object catch (e) {
      // Unreadable: ask again; choosing twice is harmless.
      AppLog.warn('language choice unreadable (${e.runtimeType})');
    }
    if (_disposed) return;
    final stored = AppLanguage.fromTag(raw);
    if (stored != null) {
      _finishLoad(stored, LanguageStatus.chosen);
      return;
    }
    final proposal = await _propose();
    if (_disposed) return;
    _finishLoad(proposal, LanguageStatus.required);
  }

  void _finishLoad(AppLanguage language, LanguageStatus status) {
    _loaded = true;
    _current.value = language;
    _set(status);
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
    if (_status != LanguageStatus.chosen) {
      // Signed in without a choice: an older install (Uzbek only).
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

  /// The profile's language picker: shown at once, kept, and saved in the
  /// profile.
  Future<void> change(AppLanguage language) async {
    final changed = language != _current.value;
    await _keep(language);
    if (changed) _onChanged?.call();
  }

  Future<void> _keep(AppLanguage language) async {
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

  /// Sends the choice to the profile unless the server already has it. A
  /// failure is logged and tried again at the next change of the session
  /// (a start, a sign-in, a token refresh) or of the language.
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
        await _repository.saveToProfile(language);
        sent = language;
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
