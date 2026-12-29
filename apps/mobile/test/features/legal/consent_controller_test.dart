import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/core/legal/ai_consents.dart';
import 'package:atlas_mobile/core/legal/consent_gate.dart';
import 'package:atlas_mobile/core/legal/legal_repository.dart';
import 'package:atlas_mobile/core/legal/providers.dart';
import 'package:atlas_mobile/core/network/providers.dart';
import 'package:atlas_mobile/core/profile/providers.dart';
import 'package:atlas_mobile/features/legal/presentation/consent_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';

/// A legal repository whose accept fails with something that is not an API
/// failure (a bug in the app, not a refusal of the server).
class _BrokenAccept extends LegalRepository {
  _BrokenAccept(super.client);

  @override
  Future<void> accept({required String version, DateTime? birthDate, Set<ConsentPurpose> consents = const {}}) async =>
      throw StateError('a bug');
}

const _legalChanged = 'Foydalanish shartlari yangilangan. Ularni qayta ko‘rib chiqing va tasdiqlang.';

/// The app's providers on a fake backend, signed in as u1 with the changed
/// texts to accept, and the consent screen open: its notifier and the
/// documents listened to, as the screen does.
class _Consent {
  _Consent({List<Override> extra = const []}) {
    c = ProviderContainer(overrides: [...appOverrides(h, consentRequired: true), ...extra]);
    addTearDown(c.dispose);
  }

  final h = SessionHarness(stored: pair(1));
  late final ProviderContainer c;
  late ProviderSubscription<ConsentState> screen;

  ConsentController get ctl => c.read(consentControllerProvider.notifier);
  ConsentState get state => c.read(consentControllerProvider);
  ConsentStatus get gate => c.read(consentGateProvider).status;

  Future<void> open() async {
    await h.session.restore();
    for (var i = 0; i < 20 && gate != ConsentStatus.required; i++) {
      await pumpEventQueue();
    }
    expect(gate, ConsentStatus.required);
    screen = c.listen(consentControllerProvider, (_, _) {});
    c.listen(legalDocumentsProvider, (_, _) {});
    await pumpEventQueue();
  }

  void refuse(int status, String code, {List<Map<String, Object?>>? details}) =>
      h.backend.script(P.legalConsent, [JsonReply(status, errorBody(code, details: details))]);
}

void main() {
  test('nothing is sent before the user asks', () async {
    final a = _Consent();
    await a.open();
    expect(a.state.busy, isFalse);
    expect(a.state.error, isNull);
    expect(a.state.consentResets, 0);
    expect(a.h.backend.calls(P.legalConsent), 0);
  });

  test('accepted: the loaded version is sent, the gate lets the user in, no error', () async {
    final a = _Consent();
    await a.open();
    a.h.backend.script(P.legalConsent, [
      JsonReply(200, {'ok': true}),
    ]);
    final running = a.ctl.accept();
    expect(a.state.busy, isTrue);
    await running;
    expect(jsonDecode(a.h.backend.to(P.legalConsent).single.bodyText), {
      'acceptedLegalVersion': '2026-10-17-draft',
      'ageConfirmed': true,
      'aiProcessingConsent': false,
      'crossBorderConsent': false,
    });
    expect(a.gate, ConsentStatus.notRequired);
    expect(a.state.busy, isFalse);
    expect(a.state.error, isNull);
    expect(a.state.consentResets, 0);
  });

  test('changed again since they were loaded: its message, a consent reset, the texts reloaded', () async {
    final a = _Consent();
    await a.open();
    a.refuse(
      400,
      'VALIDATION_ERROR',
      details: [
        {'path': 'acceptedLegalVersion', 'message': _legalChanged},
      ],
    );
    final legalLoads = a.h.backend.calls(P.legal);
    await a.ctl.accept();
    expect(a.state.error, _legalChanged);
    expect(a.state.consentResets, 1);
    expect(a.state.busy, isFalse);
    expect(a.gate, ConsentStatus.required);
    await pumpEventQueue();
    expect(a.h.backend.calls(P.legal), legalLoads + 1, reason: 'the open screen loads the new texts');

    // Accepting the new texts sends their version.
    a.h.backend.script(P.legal, [JsonReply(200, legalJson(version: '2026-12-01'))]);
    a.c.invalidate(legalDocumentsProvider);
    a.h.backend.script(P.legalConsent, [
      JsonReply(200, {'ok': true}),
    ]);
    await a.ctl.accept();
    expect(
      (jsonDecode(a.h.backend.to(P.legalConsent).last.bodyText) as Map<String, Object?>)['acceptedLegalVersion'],
      '2026-12-01',
    );
    expect(a.gate, ConsentStatus.notRequired);
    expect(a.state.error, isNull);
    expect(a.state.consentResets, 1, reason: 'a success resets nothing');
  });

  test('another field refused: its own message; the consent stays ticked', () async {
    final a = _Consent();
    await a.open();
    a.refuse(
      400,
      'VALIDATION_ERROR',
      details: [
        {'path': 'ageConfirmed', 'message': 'Yoshingizni tasdiqlang.'},
      ],
    );
    await a.ctl.accept();
    expect(a.state.error, 'Yoshingizni tasdiqlang.');
    expect(a.state.consentResets, 0);
  });

  test('a refusal without field errors: the general message for it', () async {
    final a = _Consent();
    await a.open();
    a.refuse(500, 'INTERNAL');
    await a.ctl.accept();
    expect(a.state.error, 'Serverda xatolik yuz berdi. Birozdan so‘ng qayta urinib ko‘ring.');
    expect(a.state.consentResets, 0);
    expect(a.state.busy, isFalse);
    expect(a.gate, ConsentStatus.required);
  });

  test('a new attempt clears the previous error', () async {
    final a = _Consent();
    await a.open();
    a.h.backend.script(P.legalConsent, [
      JsonReply(500, errorBody('INTERNAL')),
      JsonReply(200, {'ok': true}),
    ]);
    await a.ctl.accept();
    expect(a.state.error, isNotNull);
    final retry = a.ctl.accept();
    expect(a.state.error, isNull, reason: 'cleared as soon as the retry starts');
    await retry;
    expect(a.state.error, isNull);
    expect(a.gate, ConsentStatus.notRequired);
  });

  test('a failure that is not from the server still ends in an error, never stuck on busy', () async {
    final a = _Consent(
      extra: [legalRepositoryProvider.overrideWith((ref) => _BrokenAccept(ref.watch(atlasApiClientProvider)))],
    );
    await a.open();
    await a.ctl.accept();
    expect(a.state.error, 'Nimadir noto‘g‘ri ketdi. Qayta urinib ko‘ring.');
    expect(a.state.busy, isFalse);
    expect(a.gate, ConsentStatus.required);
  });

  test('texts that failed to load are loaded again first; then the consent is sent', () async {
    final a = _Consent();
    a.h.backend.script(P.legal, [JsonReply(500, errorBody('INTERNAL')), JsonReply(200, legalJson())]);
    await a.open();
    expect(a.c.read(legalDocumentsProvider).hasError, isTrue);
    a.h.backend.script(P.legalConsent, [
      JsonReply(200, {'ok': true}),
    ]);
    await a.ctl.accept();
    expect(a.h.backend.calls(P.legal), 2);
    expect(a.h.backend.calls(P.legalConsent), 1);
    expect(a.gate, ConsentStatus.notRequired);
  });

  test('texts that cannot be loaded: an error, nothing sent', () async {
    final a = _Consent();
    a.h.backend.script(P.legal, [JsonReply(500, errorBody('INTERNAL'))]);
    await a.open();
    await a.ctl.accept();
    expect(a.state.error, 'Serverda xatolik yuz berdi. Birozdan so‘ng qayta urinib ko‘ring.');
    expect(a.state.busy, isFalse);
    expect(a.h.backend.calls(P.legalConsent), 0);
  });

  test('a second tap while accepting sends nothing more', () async {
    final a = _Consent();
    await a.open();
    final gate = a.h.backend.gates[P.legalConsent] = Gate();
    a.h.backend.script(P.legalConsent, [
      JsonReply(200, {'ok': true}),
    ]);
    final first = a.ctl.accept();
    await pumpEventQueue();
    await a.ctl.accept();
    expect(a.state.busy, isTrue);
    gate.open();
    await first;
    expect(a.h.backend.calls(P.legalConsent), 1);
    expect(a.gate, ConsentStatus.notRequired);
  });

  test('the screen closes while accepting: the late answer touches no disposed state', () async {
    final a = _Consent();
    await a.open();
    final answer = Completer<FakeReply>();
    a.h.backend.handlers[P.legalConsent] = (_) => answer.future;
    final running = a.ctl.accept();
    await pumpEventQueue();
    a.screen.close();
    await pumpEventQueue();
    expect(a.c.exists(consentControllerProvider), isFalse);
    answer.complete(JsonReply(200, {'ok': true}));
    await running; // throws if the disposed notifier's state or ref is touched
    expect(a.gate, ConsentStatus.required, reason: 'as before: a closed screen marks nothing');
  });

  group('an account without a birth date', () {
    final clock = birthDateClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 3, 4));

    test('the date and the AI consents ticked go with the acceptance; the consents are read again', () async {
      final a = _Consent(extra: [clock]);
      await a.open();
      a.c.listen(aiConsentsProvider, (_, _) {});
      await pumpEventQueue();
      final reads = a.h.backend.calls(P.consents);
      a.h.backend.script(P.legalConsent, [
        JsonReply(200, {'ok': true}),
      ]);
      final outcome = await a.ctl.accept(birthDate: DateTime(2008, 12, 3), consents: {ConsentPurpose.crossBorder});
      expect(outcome, ConsentOutcome.done);
      expect(jsonDecode(a.h.backend.to(P.legalConsent).single.bodyText), {
        'acceptedLegalVersion': '2026-10-17-draft',
        'birthDate': '2008-12-03',
        'ageConfirmed': true,
        'aiProcessingConsent': false,
        'crossBorderConsent': true,
      });
      await pumpEventQueue();
      expect(a.h.backend.calls(P.consents), reads + 1);
    });

    test('under 18: asked about first; confirmed, nothing is sent and the phone takes no other date', () async {
      final a = _Consent(extra: [clock]);
      await a.open();
      expect(await a.ctl.accept(birthDate: DateTime(2008, 12, 4)), ConsentOutcome.confirmAge);
      expect(a.state.busy, isFalse);
      expect(await a.ctl.accept(birthDate: DateTime(2008, 12, 4), ageConfirmed: true), ConsentOutcome.tooYoung);
      expect(await a.ctl.accept(birthDate: DateTime(1990)), ConsentOutcome.tooYoung);
      expect(a.h.backend.calls(P.legalConsent), 0);
      expect(a.gate, ConsentStatus.required);
    });
  });
}
