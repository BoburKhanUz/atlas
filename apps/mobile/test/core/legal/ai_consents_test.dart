import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/core/legal/ai_consents.dart';
import 'package:atlas_mobile/core/legal/ai_consents_controller.dart';
import 'package:atlas_mobile/core/legal/providers.dart';
import 'package:atlas_mobile/core/network/api_error_code.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';

/// The two AI consents (docs/plan/A1-adults-and-consents.md) as the app
/// keeps them: each its own, and the server's word is the last.
void main() {
  Future<(SessionHarness, ProviderContainer)> open(List<FakeReply> replies) async {
    final h = SessionHarness(stored: livePair(1));
    h.backend.script(P.consents, replies);
    final c = ProviderContainer(overrides: appOverrides(h));
    addTearDown(c.dispose);
    await h.session.restore();
    c.listen(aiConsentsProvider, (_, _) {});
    await pumpEventQueue();
    return (h, c);
  }

  Map<String, Object?> body(SessionHarness h, String kind, [int i = 0]) =>
      jsonDecode(h.backend.to(P.consent(kind))[i].bodyText) as Map<String, Object?>;

  test('the AI functions need both; what is missing is listed in order', () async {
    for (final (ai, abroad, missing) in [
      (true, true, <ConsentPurpose>[]),
      (false, true, [ConsentPurpose.aiProcessing]),
      (true, false, [ConsentPurpose.crossBorder]),
      (false, false, ConsentPurpose.values),
    ]) {
      final (_, c) = await open([JsonReply(200, consentsJson(ai: ai, abroad: abroad))]);
      final s = c.read(aiConsentsProvider);
      expect(s.consents!.missing, missing);
      expect(s.consents!.allowAi, missing.isEmpty);
      expect(s.knownMissing, missing.isNotEmpty);
    }
  });

  test('not known yet, or unreadable: not "missing" (the server decides)', () async {
    expect(const AiConsentsState().knownMissing, isFalse);
    final (_, c) = await open([JsonReply(500, errorBody('INTERNAL'))]);
    final s = c.read(aiConsentsProvider);
    expect(s.consents, isNull);
    expect(s.failure, isNotNull);
    expect(s.knownMissing, isFalse);
  });

  test('the first answer is waited for, also when a newer read took the first one\u2019s place', () async {
    final h = SessionHarness(stored: livePair(1));
    h.backend.script(P.consents, [JsonReply(200, consentsJson()), JsonReply(200, consentsJson(abroad: false))]);
    final c = ProviderContainer(overrides: appOverrides(h));
    addTearDown(c.dispose);
    await h.session.restore();
    c.listen(aiConsentsProvider, (_, _) {});
    final n = c.read(aiConsentsProvider.notifier);
    final first = n.firstRead();
    unawaited(n.refresh());
    await first;
    expect(c.read(aiConsentsProvider).consents, isNotNull);
  });

  test('a purpose the server leaves out counts as not given', () async {
    final (_, c) = await open([
      JsonReply(200, {'consents': <Object>[]}),
    ]);
    expect(c.read(aiConsentsProvider).consents!.missing, ConsentPurpose.values);
  });

  test('giving: one request for each, with the version of the texts; the answers are shown', () async {
    final (h, c) = await open([JsonReply(200, consentsJson(ai: false, abroad: false))]);
    h.backend.script(P.consent('ai_processing'), [JsonReply(200, consentsJson(abroad: false))]);
    h.backend.script(P.consent('cross_border'), [JsonReply(200, consentsJson())]);
    final running = c.read(aiConsentsProvider.notifier).give(ConsentPurpose.values);
    expect(c.read(aiConsentsProvider).changing, isTrue);
    expect(await running, isNull);
    for (final kind in ['ai_processing', 'cross_border']) {
      expect(body(h, kind), {'granted': true, 'acceptedLegalVersion': '2026-10-17-draft'});
      expect(h.backend.to(P.consent(kind)).single.method, 'PUT');
    }
    expect(c.read(aiConsentsProvider).consents!.allowAi, isTrue);
    expect(c.read(aiConsentsProvider).changing, isFalse);
  });

  test('withdrawing one leaves the other; no version goes with it', () async {
    final (h, c) = await open([JsonReply(200, consentsJson())]);
    h.backend.script(P.consent('cross_border'), [
      JsonReply(200, consentsJson(abroad: false, withdrawnAt: '2026-12-20T07:00:00.000Z')),
    ]);
    expect(await c.read(aiConsentsProvider.notifier).withdraw(ConsentPurpose.crossBorder), isNull);
    expect(body(h, 'cross_border'), {'granted': false});
    expect(h.backend.calls(P.consent('ai_processing')), 0);
    final consents = c.read(aiConsentsProvider).consents!;
    expect(consents.missing, [ConsentPurpose.crossBorder]);
    expect(consents.of(ConsentPurpose.crossBorder).withdrawnAt, DateTime.utc(2026, 12, 20, 7));
  });

  test('the second of two refused: the first stays given, the reason is told, the server is asked again', () async {
    final (h, c) = await open([
      JsonReply(200, consentsJson(ai: false, abroad: false)),
      JsonReply(200, consentsJson(abroad: false)),
    ]);
    h.backend.script(P.consent('ai_processing'), [JsonReply(200, consentsJson(abroad: false))]);
    h.backend.script(P.consent('cross_border'), [JsonReply(429, errorBody('RATE_LIMITED'))]);
    final failure = await c.read(aiConsentsProvider.notifier).give(ConsentPurpose.values);
    expect(failure, isA<ApiHttpFailure>().having((f) => f.code, 'code', ApiErrorCode.rateLimited));
    expect(c.read(aiConsentsProvider).consents!.missing, [ConsentPurpose.crossBorder]);
    await pumpEventQueue();
    expect(h.backend.calls(P.consents), 2);
  });

  test('a second change while one runs is not sent', () async {
    final (h, c) = await open([JsonReply(200, consentsJson())]);
    final gate = h.backend.gates[P.consent('ai_processing')] = Gate();
    h.backend.script(P.consent('ai_processing'), [JsonReply(200, consentsJson(ai: false))]);
    final ctl = c.read(aiConsentsProvider.notifier);
    final first = ctl.withdraw(ConsentPurpose.aiProcessing);
    await pumpEventQueue();
    await ctl.withdraw(ConsentPurpose.crossBorder);
    gate.open();
    await first;
    expect(h.backend.calls(P.consent('cross_border')), 0);
  });

  test('AI_CONSENT_REQUIRED from any request: the consents are read again; the request can be repeated', () async {
    final (h, c) = await open([JsonReply(200, consentsJson()), JsonReply(200, consentsJson(ai: false))]);
    h.backend.script(P.wardrobe, [JsonReply(403, errorBody('AI_CONSENT_REQUIRED'))]);
    final failure = await h.client
        .call((api) => api.getWardrobeApi().listWardrobeItems())
        .then<ApiFailure?>((_) => null, onError: (Object e) => e as ApiFailure);
    expect(failure!.retryable, isTrue, reason: 'what the user made is kept');
    expect(failure.userMessage, contains('Profil → Roziliklar'));
    await pumpEventQueue();
    expect(c.read(aiConsentsProvider).consents!.missing, [ConsentPurpose.aiProcessing]);
  });

  test('an answer for the user who left is dropped', () async {
    final (h, c) = await open([JsonReply(200, consentsJson())]);
    final answer = Completer<FakeReply>();
    h.backend.handlers[P.consent('ai_processing')] = (_) => answer.future;
    h.backend.script(P.logout, [
      JsonReply(200, {'ok': true}),
    ]);
    final running = c.read(aiConsentsProvider.notifier).withdraw(ConsentPurpose.aiProcessing);
    await pumpEventQueue();
    await h.session.logout();
    answer.complete(JsonReply(200, consentsJson(ai: false)));
    await running;
    expect(c.read(aiConsentsProvider).consents, isNull);
    expect(c.read(aiConsentsProvider).changing, isFalse);
  });
}
