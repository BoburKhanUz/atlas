import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/core/l10n/l10n.dart';
import 'package:atlas_mobile/core/language/app_language.dart';
import 'package:atlas_mobile/core/language/app_language_controller.dart';
import 'package:atlas_mobile/core/language/language_repository.dart';
import 'package:atlas_mobile/core/session/local_user_data.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';

/// The server's language proposal (B10).
const proposalPath = '/api/v1/app/language';

/// The language rules of docs/plan/M3.md on the real session stack against
/// the fake backend: the phone's language, the server's proposal, neither,
/// no network; the choice kept on the phone and in the profile.
void main() {
  late SessionHarness h;
  final controllers = <AppLanguageController>[];

  /// How many times the app was asked to make its loaded data again in
  /// the language (the server's texts, the reminders).
  var reloads = 0;

  AppLanguageController start({Locale phone = const Locale('de', 'DE'), Duration wait = const Duration(seconds: 4)}) {
    final c = AppLanguageController(
      store: h.kv,
      session: h.session,
      current: h.language,
      repository: DioLanguageRepository(h.client),
      network: h.network,
      deviceLocale: phone,
      proposalWait: wait,
      onChanged: () => reloads++,
    );
    controllers.add(c);
    return c;
  }

  /// Lets the store reads, the proposal and the session restore finish.
  Future<void> settle() async {
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }

  List<SentRequest> patches() => h.backend.to(P.profile).where((r) => r.method == 'PATCH').toList();

  setUp(() {
    reloads = 0;
    h = SessionHarness();
    h.backend.handlers[P.profile] = (r) =>
        r.method == 'PATCH' ? profilePatchReply(r) : JsonReply(200, defaultProfileJson());
  });
  tearDown(() {
    AppStrings.use(AppLanguage.uz.locale);
    for (final c in controllers) {
      c.dispose();
    }
    controllers.clear();
  });

  group('the proposal for a new install', () {
    for (final (tag, expected) in [
      (const Locale('uz'), AppLanguage.uz),
      (const Locale('uz', 'UZ'), AppLanguage.uz),
      (const Locale('en', 'GB'), AppLanguage.en),
      (const Locale('ru', 'RU'), AppLanguage.ru),
    ]) {
      test('the phone in $tag: ${expected.name}, the server is not asked', () async {
        unawaited(h.session.restore());
        final c = start(phone: tag);
        await settle();
        expect(c.status, LanguageStatus.required);
        expect(c.language, expected);
        expect(c.phoneLanguage, expected);
        expect(h.backend.calls(proposalPath), 0);
        expect(AppStrings.current.localeName, expected.name, reason: 'texts outside widgets follow');
      });
    }

    test('the phone in another language: the server\'s proposal (the country of the address)', () async {
      h.backend.script(proposalPath, [
        JsonReply(200, {'country': 'KZ', 'language': 'ru'}),
      ]);
      unawaited(h.session.restore());
      final c = start();
      await settle();
      expect(c.status, LanguageStatus.required);
      expect(c.language, AppLanguage.ru);
      expect(c.phoneLanguage, isNull);
      expect(h.backend.calls(proposalPath), 1);
      final sent = h.backend.to(proposalPath).single;
      expect(sent.method, 'GET');
      expect(sent.header('Authorization'), isNull, reason: 'asked before sign-in');
    });

    test('neither: no country known to the server gives Uzbek', () async {
      h.backend.script(proposalPath, [
        JsonReply(200, {'country': null, 'language': null}),
      ]);
      unawaited(h.session.restore());
      final c = start();
      await settle();
      expect(c.status, LanguageStatus.required);
      expect(c.language, AppLanguage.uz);
    });

    test('a language the app does not have gives Uzbek', () async {
      h.backend.script(proposalPath, [
        JsonReply(200, {'country': 'DE', 'language': 'de'}),
      ]);
      unawaited(h.session.restore());
      final c = start();
      await settle();
      expect(c.language, AppLanguage.uz);
    });

    test('no network: Uzbek, and nothing is sent', () async {
      h = SessionHarness(online: false);
      unawaited(h.session.restore());
      final c = start();
      await settle();
      expect(c.status, LanguageStatus.required);
      expect(c.language, AppLanguage.uz);
      expect(h.backend.calls(proposalPath), 0);
    });

    test('no network, the phone in Russian: Russian', () async {
      h = SessionHarness(online: false);
      unawaited(h.session.restore());
      final c = start(phone: const Locale('ru'));
      await settle();
      expect(c.language, AppLanguage.ru);
    });

    for (final (what, reply) in [
      ('a server error', JsonReply(500, errorBody('INTERNAL'))),
      ('an answer outside the contract', JsonReply(200, {'country': 'UZ'})),
      ('a lost connection', TransportFailure(DioExceptionType.connectionError)),
    ]) {
      test('$what: Uzbek', () async {
        h.backend.script(proposalPath, [reply]);
        unawaited(h.session.restore());
        final c = start();
        await settle();
        expect(c.status, LanguageStatus.required);
        expect(c.language, AppLanguage.uz);
      });
    }

    test('a server that does not answer in time: Uzbek after the wait', () async {
      final gate = h.backend.gates[proposalPath] = Gate();
      h.backend.script(proposalPath, [
        JsonReply(200, {'country': 'RU', 'language': 'ru'}),
      ]);
      unawaited(h.session.restore());
      final c = start(wait: const Duration(milliseconds: 300));
      await settle();
      expect(c.status, LanguageStatus.checking, reason: 'the splash while the proposal is awaited');
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await settle();
      expect(c.status, LanguageStatus.required);
      expect(c.language, AppLanguage.uz);
      gate.open();
    });
  });

  group('the choice', () {
    test('a stored choice is used at once: no proposal', () async {
      h.kv.values[AppLanguageController.storageKey] = 'en';
      unawaited(h.session.restore());
      final c = start(phone: const Locale('ru'));
      await settle();
      expect(c.status, LanguageStatus.chosen);
      expect(c.language, AppLanguage.en);
      expect(h.backend.calls(proposalPath), 0);
    });

    test('select shows a language without keeping it; confirm keeps it on the phone', () async {
      unawaited(h.session.restore());
      final c = start(phone: const Locale('ru'));
      await settle();
      c.select(AppLanguage.en);
      expect(c.language, AppLanguage.en);
      expect(c.status, LanguageStatus.required);
      expect(h.kv.values[AppLanguageController.storageKey], isNull);
      await c.confirm();
      expect(c.status, LanguageStatus.chosen);
      expect(h.kv.values[AppLanguageController.storageKey], 'en');
      expect(patches(), isEmpty, reason: 'signed out: nothing to save in a profile');
    });

    test('an unreadable store: the language screen again', () async {
      h.kv.failReads = true;
      unawaited(h.session.restore());
      final c = start(phone: const Locale('en'));
      await settle();
      expect(c.status, LanguageStatus.required);
      expect(c.language, AppLanguage.en);
    });

    test('a store that cannot write: chosen for this run', () async {
      unawaited(h.session.restore());
      final c = start(phone: const Locale('en'));
      await settle();
      h.kv.failWrites = true;
      await c.confirm();
      expect(c.status, LanguageStatus.chosen);
      expect(c.language, AppLanguage.en);
    });
  });

  group('the profile on the server', () {
    test('the choice made before sign-up is saved in the profile at sign-in, once', () async {
      unawaited(h.session.restore());
      final c = start(phone: const Locale('ru'));
      await settle();
      await c.confirm();
      h.backend.script(P.emailVerify, [JsonReply(200, pairJson(1))]);
      await h.session.signInWithEmail(email: 'a@test.local', code: '123456');
      await settle();
      final sent = patches().single;
      expect(jsonDecode(sent.bodyText), {'language': 'ru'});
      expect(sent.header('Authorization'), 'Bearer ${access(1)}');
      expect(sent.header('Accept-Language'), 'ru');
      expect(h.kv.values[LocalUserData.languageSyncedKey('u1')], 'ru');

      // The next start of the app sends nothing again.
      start(phone: const Locale('ru'));
      await settle();
      expect(patches(), hasLength(1));
    });

    test('a change in the profile: shown at once, kept and saved; the same language again sends nothing', () async {
      h = SessionHarness(stored: livePair(1));
      h.backend.handlers[P.profile] = (r) => profilePatchReply(r);
      h.kv.values[AppLanguageController.storageKey] = 'uz';
      h.kv.values[LocalUserData.languageSyncedKey('u1')] = 'uz';
      unawaited(h.session.restore());
      var changes = 0;
      final c = AppLanguageController(
        store: h.kv,
        session: h.session,
        current: h.language,
        repository: DioLanguageRepository(h.client),
        network: h.network,
        deviceLocale: const Locale('ru'),
        onChanged: () => changes++,
      );
      controllers.add(c);
      await settle();
      expect(patches(), isEmpty, reason: 'the profile already has Uzbek');

      await c.change(AppLanguage.en);
      expect(c.language, AppLanguage.en);
      expect(h.language.value, AppLanguage.en);
      expect(h.kv.values[AppLanguageController.storageKey], 'en');
      expect(jsonDecode(patches().single.bodyText), {'language': 'en'});
      expect(changes, 1, reason: 'the server\'s texts are read again');

      await c.change(AppLanguage.en);
      expect(patches(), hasLength(1));
      expect(changes, 1);
    });

    test('a failed save is tried again at the next start', () async {
      h = SessionHarness(stored: livePair(1));
      var fail = true;
      h.backend.handlers[P.profile] = (r) => fail ? JsonReply(500, errorBody('INTERNAL')) : profilePatchReply(r);
      h.kv.values[AppLanguageController.storageKey] = 'ru';
      unawaited(h.session.restore());
      start();
      await settle();
      expect(patches(), hasLength(1));
      expect(h.kv.values[LocalUserData.languageSyncedKey('u1')], isNull);

      fail = false;
      start();
      await settle();
      expect(patches(), hasLength(2));
      expect(h.kv.values[LocalUserData.languageSyncedKey('u1')], 'ru');
    });

    test(
      'an answer without the language (a server that ignored it): not marked, sent again at the next start',
      () async {
        h = SessionHarness(stored: livePair(1));
        h.backend.handlers[P.profile] = (r) => JsonReply(200, {'user': defaultProfileJson()['user']});
        h.kv.values[AppLanguageController.storageKey] = 'ru';
        unawaited(h.session.restore());
        start();
        await settle();
        expect(patches(), hasLength(1));
        expect(h.kv.values[LocalUserData.languageSyncedKey('u1')], isNull, reason: 'the server did not say it has it');

        h.backend.handlers[P.profile] = profilePatchReply;
        start();
        await settle();
        expect(patches(), hasLength(2));
        expect(h.kv.values[LocalUserData.languageSyncedKey('u1')], 'ru');
      },
    );

    test('the choice on this phone wins: a profile in another language gets the phone\'s at sign-in', () async {
      unawaited(h.session.restore());
      final c = start(phone: const Locale('en'));
      await settle();
      await c.confirm();
      // The account was last used in Russian on another phone.
      h.backend.handlers[P.profile] = (r) => r.method == 'PATCH'
          ? profilePatchReply(r)
          : JsonReply(200, {
              ...defaultProfileJson(),
              'user': {...defaultProfileJson()['user']! as Map<String, Object?>, 'language': 'ru'},
            });
      h.backend.script(P.emailVerify, [JsonReply(200, pairJson(1))]);
      await h.session.signInWithEmail(email: 'a@test.local', code: '123456');
      await settle();
      expect(c.language, AppLanguage.en);
      expect(jsonDecode(patches().single.bodyText), {'language': 'en'});
    });

    test('a signed-in start in a language other than Uzbek makes what was loaded again in it', () async {
      h = SessionHarness(stored: livePair(1));
      h.backend.handlers[P.profile] = profilePatchReply;
      h.kv.values[AppLanguageController.storageKey] = 'ru';
      h.kv.values[LocalUserData.languageSyncedKey('u1')] = 'ru';
      unawaited(h.session.restore());
      final c = start();
      await settle();
      expect(c.language, AppLanguage.ru);
      expect(reloads, 1, reason: 'the data read before the choice was read was in Uzbek');

      reloads = 0;
      h.kv.values[AppLanguageController.storageKey] = 'uz';
      h.language.value = AppLanguage.uz;
      start();
      await settle();
      expect(reloads, 0, reason: 'Uzbek was already shown');
    });

    test('a stored choice that cannot be read, signed in: Uzbek for now, nothing written or sent; read again on '
        'return', () async {
      h = SessionHarness(stored: livePair(1));
      h.backend.handlers[P.profile] = profilePatchReply;
      h.kv.values[AppLanguageController.storageKey] = 'ru';
      h.kv.values[LocalUserData.languageSyncedKey('u1')] = 'ru';
      unawaited(h.session.restore());
      await settle();
      // Only the language's read fails.
      h.kv.failReads = true;
      final c = start(phone: const Locale('en'));
      h.kv.failReads = false;
      await settle();
      expect(c.status, LanguageStatus.chosen, reason: 'no language screen for a signed-in user');
      expect(c.language, AppLanguage.uz);
      expect(h.kv.values[AppLanguageController.storageKey], 'ru', reason: 'not overwritten');
      expect(patches(), isEmpty, reason: 'the profile keeps Russian');

      await c.resumed();
      await settle();
      expect(c.language, AppLanguage.ru);
      expect(reloads, greaterThanOrEqualTo(1));
      expect(patches(), isEmpty, reason: 'the server already has it');
    });

    test('a store that fails again on return: still nothing written or sent', () async {
      h = SessionHarness(stored: livePair(1));
      h.backend.handlers[P.profile] = profilePatchReply;
      unawaited(h.session.restore());
      await settle();
      h.kv.values[AppLanguageController.storageKey] = 'ru';
      h.kv.failReads = true;
      final c = start();
      await settle();
      await c.resumed();
      await settle();
      expect(c.language, AppLanguage.uz);
      expect(h.kv.values[AppLanguageController.storageKey], 'ru');
      expect(patches(), isEmpty);
    });

    test('a change applies at once, before a slow save', () async {
      h = SessionHarness(stored: livePair(1));
      final gate = h.backend.gates[P.profile] = Gate();
      h.backend.handlers[P.profile] = profilePatchReply;
      h.kv.values[AppLanguageController.storageKey] = 'uz';
      h.kv.values[LocalUserData.languageSyncedKey('u1')] = 'uz';
      unawaited(h.session.restore());
      final c = start();
      await settle();
      final done = c.change(AppLanguage.ru);
      expect(c.language, AppLanguage.ru);
      expect(AppStrings.current.localeName, 'ru');
      expect(reloads, 1, reason: 'the data and the reminders are made again without waiting for the save');
      await settle();
      expect(patches(), hasLength(1), reason: 'the save is on its way');
      gate.open();
      await done;
      expect(h.kv.values[LocalUserData.languageSyncedKey('u1')], 'ru');
    });

    test('signed in without a choice (an older install, Uzbek only): Uzbek is kept, no language screen', () async {
      h = SessionHarness(stored: livePair(1));
      h.backend.handlers[P.profile] = (r) => profilePatchReply(r);
      unawaited(h.session.restore());
      final c = start(phone: const Locale('en'));
      await settle();
      expect(c.status, LanguageStatus.chosen);
      expect(c.language, AppLanguage.uz);
      expect(h.kv.values[AppLanguageController.storageKey], 'uz');
    });
  });

  test('every request carries the app\'s language, a change applies at once', () async {
    h = SessionHarness(stored: livePair(1));
    h.backend.script(P.me, [JsonReply(200, meJson())]);
    unawaited(h.session.restore());
    await settle();
    await h.tryMe();
    h.language.value = AppLanguage.ru;
    await h.tryMe();
    expect(h.backend.to(P.me).map((r) => r.header('Accept-Language')), ['uz', 'ru']);
  });
}
