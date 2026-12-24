// Buying Premium, restoring purchases and the trial (B11) against the fake
// backend and a fake store: what is sent, what the user is told, and that
// nothing touches the store while the owner's payments switch is off.
import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/core/network/api_error_code.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/core/session/providers.dart';
import 'package:atlas_mobile/core/subscription/entitlement.dart';
import 'package:atlas_mobile/core/subscription/providers.dart';
import 'package:atlas_mobile/core/subscription/subscription_controller.dart';
import 'package:atlas_mobile/features/premium/data/store_billing.dart';
import 'package:atlas_mobile/features/premium/domain/purchase_flow.dart';
import 'package:atlas_mobile/features/premium/presentation/premium_purchase_controller.dart';
import 'package:atlas_mobile/features/premium/presentation/store_offers_controller.dart';
import 'package:atlas_mobile/features/premium/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../../support/premium_fixtures.dart';

Future<void> _settle() async {
  for (var i = 0; i < 30; i++) {
    await pumpEventQueue();
  }
}

/// The signed-in app with the payments switch as [payments] says.
SessionHarness _harness({bool payments = true, StorePlatform? platform = StorePlatform.googlePlay}) {
  final h = SessionHarness(stored: livePair(1));
  h.backend.script(P.subscription, [JsonReply(200, subscriptionJson(payments: payments))]);
  h.billing.platform = platform;
  return h;
}

/// The time [subscriptionClockProvider] reads in [_start]'s app.
var _now = DateTime.utc(2026, 10, 5, 10);

Future<ProviderContainer> _start(SessionHarness h) async {
  _now = DateTime.utc(2026, 10, 5, 10);
  final c = ProviderContainer(overrides: [...appOverrides(h), subscriptionClockProvider.overrideWithValue(() => _now)]);
  addTearDown(c.dispose);
  await h.session.restore();
  // As the tab shell does (PremiumKeeper).
  c
    ..listen(subscriptionProvider, (_, _) {})
    ..listen(premiumPurchaseProvider, (_, _) {});
  await _settle();
  return c;
}

Map<String, Object?> _body(SentRequest r) => jsonDecode(r.bodyText) as Map<String, Object?>;

PurchaseFlowState _flow(ProviderContainer c) => c.read(premiumPurchaseProvider);
PremiumPurchaseController _purchase(ProviderContainer c) => c.read(premiumPurchaseProvider.notifier);
Entitlement _entitlement(ProviderContainer c) => c.read(subscriptionProvider).entitlement!;

ApiErrorCode? _code(PurchaseOutcome? o) => switch (o?.failure) {
  ApiHttpFailure(:final code) => code,
  _ => null,
};

/// Opens the sheet for the monthly plan (the store's answer comes later).
Future<void> _buy(ProviderContainer c) async {
  unawaited(_purchase(c).buy(monthlyOffer));
  await _settle();
}

void main() {
  group('the payments switch off (as at release)', () {
    test('Premium is read once; the store is never touched and nothing is offered', () async {
      final h = _harness(payments: false);
      final c = await _start(h);
      expect(h.backend.calls(P.subscription), 1);
      expect(c.read(subscriptionProvider).status, SubscriptionStatus.ready);
      expect(_entitlement(c).paymentsEnabled, isFalse);
      expect(c.read(premiumOfferProvider), isFalse);
      c.listen(storeOffersProvider, (_, _) {});
      await _settle();
      expect(h.billing.calls, isEmpty, reason: 'no store call, not even a listener');
      expect(h.billing.listening, isFalse);

      // A purchase the store reports meanwhile is not sent.
      h.billing.send([storePurchase(StorePurchaseStatus.purchased)]);
      await _settle();
      expect(h.backend.calls(P.googlePurchase), 0);

      // Asked anyway (a stale screen), it refuses without the store.
      await _purchase(c).buy(monthlyOffer);
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.storeUnavailable);
      await _purchase(c).restore();
      expect(h.billing.calls, isEmpty);
    });

    test('signed out: Premium is not read', () async {
      final h = SessionHarness();
      final c = ProviderContainer(overrides: appOverrides(h));
      addTearDown(c.dispose);
      await h.session.restore();
      c.listen(subscriptionProvider, (_, _) {});
      await _settle();
      expect(h.backend.calls(P.subscription), 0);
      expect(c.read(subscriptionProvider).status, SubscriptionStatus.signedOut);
    });
  });

  group('the payments switch on', () {
    test('the store\'s prices for the server\'s products; the store\'s updates are listened to', () async {
      final h = _harness();
      final c = await _start(h);
      expect(c.read(premiumOfferProvider), isTrue);
      expect(h.billing.listening, isTrue);
      c.listen(storeOffersProvider, (_, _) {});
      await _settle();
      final offers = c.read(storeOffersProvider);
      expect(offers.status, StoreOffersStatus.ready);
      expect(offers.of(PremiumPlan.monthly)?.price, '49 000 so‘m');
      expect(offers.of(PremiumPlan.yearly)?.price, '399 000 so‘m');
      expect(h.billing.calls, ['listen', 'available', 'offers']);
    });

    test('no store on the phone, or no products in it yet: unavailable, not loading', () async {
      for (final setUp in <void Function(SessionHarness)>[
        (h) => h.billing.available = false,
        (h) => h.billing.offerList = const [],
        (h) => h.billing.offersFailure = const StoreFailure(StoreFailureKind.unavailable),
      ]) {
        final h = _harness();
        setUp(h);
        final c = await _start(h);
        c.listen(storeOffersProvider, (_, _) {});
        await _settle();
        expect(c.read(storeOffersProvider).status, StoreOffersStatus.unavailable);
      }
    });

    test('the store does not answer for the prices: failed, then a retry loads them', () async {
      final h = _harness()..billing.offersFailure = const StoreFailure(StoreFailureKind.timeout);
      final c = await _start(h);
      c.listen(storeOffersProvider, (_, _) {});
      await _settle();
      expect(c.read(storeOffersProvider).status, StoreOffersStatus.failed);
      h.billing.offersFailure = null;
      await c.read(storeOffersProvider.notifier).retry();
      expect(c.read(storeOffersProvider).status, StoreOffersStatus.ready);
    });
  });

  group('buying on Google Play', () {
    test(
      'success: the sheet carries the store account token; the purchase goes to the server; Premium is on',
      () async {
        final h = _harness();
        final c = await _start(h);
        h.backend.script(P.googlePurchase, [JsonReply(200, premiumJson())]);
        await _buy(c);
        expect(h.billing.calls, contains('buy:monthly:$storeToken'));
        expect(_flow(c).step, PurchaseStep.buying);

        h.billing.send([storePurchase(StorePurchaseStatus.purchased)]);
        await _settle();
        final sent = h.backend.to(P.googlePurchase).single;
        expect(_body(sent), {'productId': googleSubscription, 'purchaseToken': 'gp-token-1'});
        expect(_flow(c).step, PurchaseStep.idle);
        expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.premiumOn);
        expect(_entitlement(c).tier, PremiumTier.premium);
        expect(c.read(premiumOfferProvider), isFalse, reason: 'refusals offer no paywall now');
      },
    );

    test('pending: the user is told the payment waits; nothing is sent until it completes', () async {
      final h = _harness();
      final c = await _start(h);
      await _buy(c);
      h.billing.send([storePurchase(StorePurchaseStatus.pending, token: null)]);
      await _settle();
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.pending);
      expect(_flow(c).busy, isFalse);
      expect(h.backend.calls(P.googlePurchase), 0);

      // Paid later (the app still open): sent by itself; "the payment waits"
      // gives way to Premium on.
      h.backend.script(P.googlePurchase, [JsonReply(200, premiumJson())]);
      h.billing.send([storePurchase(StorePurchaseStatus.purchased)]);
      await _settle();
      expect(h.backend.calls(P.googlePurchase), 1);
      expect(_entitlement(c).isPremium, isTrue);
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.premiumOn);
    });

    test('a renewal with nothing on show is sent without a word', () async {
      final h = _harness();
      final c = await _start(h);
      h.backend.script(P.googlePurchase, [JsonReply(200, premiumJson())]);
      h.billing.send([storePurchase(StorePurchaseStatus.purchased)]);
      await _settle();
      expect(_entitlement(c).isPremium, isTrue);
      expect(_flow(c).outcome, isNull);
    });

    test('cancelled', () async {
      final h = _harness();
      final c = await _start(h);
      await _buy(c);
      h.billing.send([storePurchase(StorePurchaseStatus.cancelled, token: null)]);
      await _settle();
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.cancelled);
      expect(h.backend.calls(P.googlePurchase), 0);
    });

    test('the store fails the purchase, or cannot open its sheet', () async {
      final h = _harness();
      final c = await _start(h);
      await _buy(c);
      h.billing.send([storePurchase(StorePurchaseStatus.failed, token: null)]);
      await _settle();
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.storeFailed);

      h.billing.buyFailure = const StoreFailure(StoreFailureKind.unavailable);
      await _purchase(c).buy(monthlyOffer);
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.storeUnavailable);
      h.billing.buyFailure = const StoreFailure(StoreFailureKind.failed, 'developerError');
      await _purchase(c).buy(monthlyOffer);
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.storeFailed);
      expect(_flow(c).busy, isFalse);
    });

    test('already owned: the purchases are restored instead', () async {
      final h = _harness()
        ..billing.buyFailure = const StoreFailure(StoreFailureKind.alreadyOwned)
        ..billing.restoreResult = [storePurchase(StorePurchaseStatus.restored)];
      final c = await _start(h);
      h.backend.script(P.restorePurchases, [
        JsonReply(200, {...premiumJson(), 'restored': 1, 'skipped': 0}),
      ]);
      await _purchase(c).buy(monthlyOffer);
      await _settle();
      expect(h.billing.calls, containsAllInOrder(['buy:monthly:$storeToken', 'restore']));
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.restored);
      expect(_entitlement(c).isPremium, isTrue);

      // Google Play's own "already owned" answer on the stream does the same.
      final h2 = _harness()..billing.restoreResult = const [];
      final c2 = await _start(h2);
      await _buy(c2);
      h2.billing.send([storePurchase(StorePurchaseStatus.failed, token: null, alreadyOwned: true)]);
      await _settle();
      expect(h2.billing.calls.last, 'restore');
      expect(_flow(c2).outcome?.kind, PurchaseOutcomeKind.nothingToRestore);
    });

    test('the store account token is read again when the entitlement has none', () async {
      final h = SessionHarness(stored: livePair(1));
      // The first answer has none (made at the first read with payments on).
      var reads = 0;
      h.backend.handlers[P.subscription] = (_) {
        final json = subscriptionJson(payments: true);
        if (++reads == 1) (json['subscription']! as Map<String, Object?>)['storeAccountToken'] = null;
        return JsonReply(200, json);
      };
      final c = await _start(h);
      expect(_entitlement(c).storeAccountToken, isNull);
      await _buy(c);
      expect(h.backend.calls(P.subscription), 2);
      expect(h.billing.calls, contains('buy:monthly:$storeToken'));
    });

    test('no answer from the store in five minutes: the sheet is given up, never a spinner for ever', () {
      // A fake clock: the five minutes pass at once.
      return _withFakeTime((advance) async {
        final h = _harness();
        final c = await _start(h);
        await _buy(c);
        expect(_flow(c).step, PurchaseStep.buying);
        await advance(PremiumPurchaseController.storeAnswerWait);
        expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.noAnswer);
        expect(_flow(c).busy, isFalse);
      });
    });
  });

  group('the server refuses the purchase', () {
    Future<(SessionHarness, ProviderContainer)> refusedWith(int status, String code) async {
      final h = _harness();
      final c = await _start(h);
      h.backend.script(P.googlePurchase, [JsonReply(status, errorBody(code))]);
      await _buy(c);
      h.billing.send([storePurchase(StorePurchaseStatus.purchased)]);
      await _settle();
      return (h, c);
    }

    test('PURCHASE_INVALID and PURCHASE_IN_USE: final, said plainly, not sent again', () async {
      for (final (status, code, expected) in [
        (422, 'PURCHASE_INVALID', ApiErrorCode.purchaseInvalid),
        (409, 'PURCHASE_IN_USE', ApiErrorCode.purchaseInUse),
      ]) {
        final (h, c) = await refusedWith(status, code);
        expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.refused, reason: code);
        expect(_code(_flow(c).outcome), expected);
        expect(_flow(c).canResend, isFalse);
        expect(h.billing.finished, ['gp-token-1'], reason: 'the store stops sending it');
        expect(_entitlement(c).isPremium, isFalse);
      }
    });

    test('PAYMENT_UNAVAILABLE: kept and sent again; the store keeps it meanwhile', () async {
      final (h, c) = await refusedWith(503, 'PAYMENT_UNAVAILABLE');
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.notSent);
      expect(_code(_flow(c).outcome), ApiErrorCode.paymentUnavailable);
      expect(_flow(c).canResend, isTrue);
      expect(h.billing.finished, isEmpty);

      h.backend.script(P.googlePurchase, [JsonReply(200, premiumJson())]);
      await _purchase(c).resend();
      expect(h.backend.calls(P.googlePurchase), 2);
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.premiumOn);
      expect(_flow(c).canResend, isFalse);
    });

    test('no network: kept to send again', () async {
      final h = _harness();
      final c = await _start(h);
      h.backend.handlers[P.googlePurchase] = (_) => TransportFailure(DioExceptionType.connectionError);
      await _buy(c);
      h.billing.send([storePurchase(StorePurchaseStatus.purchased)]);
      await _settle();
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.notSent);
      expect(_flow(c).canResend, isTrue);
    });

    test('FEATURE_DISABLED after the store charged: said honestly; the transaction left to the store; '
        'Premium read again now and later', () {
      return _withFakeTime((advance) async {
        final (h, c) = await refusedWith(503, 'FEATURE_DISABLED');
        expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.paymentsPaused);
        expect(_flow(c).canResend, isFalse, reason: 'the server would refuse it again');
        expect(h.billing.finished, isEmpty, reason: 'the store\'s notification applies it');
        expect(h.backend.calls(P.subscription), 2, reason: 'read again now');

        // The store's notification applied it meanwhile.
        h.backend.script(P.subscription, [JsonReply(200, premiumJson())]);
        await advance(PremiumPurchaseController.pausedRecheck);
        expect(h.backend.calls(P.subscription), 3, reason: 'read again later');
        expect(_entitlement(c).isPremium, isTrue);
      });
    });

    test('payments switched off meanwhile: the paywall\'s offer disappears', () async {
      final h = _harness();
      final c = await _start(h);
      h.backend
        ..script(P.googlePurchase, [JsonReply(503, errorBody('FEATURE_DISABLED'))])
        ..script(P.subscription, [JsonReply(200, subscriptionJson())]);
      await _buy(c);
      h.billing.send([storePurchase(StorePurchaseStatus.purchased)]);
      await _settle();
      expect(_entitlement(c).paymentsEnabled, isFalse);
      expect(c.read(premiumOfferProvider), isFalse);
      expect(h.billing.listening, isFalse, reason: 'the store is let go');
    });
  });

  group('buying on the iPhone', () {
    test('the signed transaction goes to the server; finished only once the server recorded it', () async {
      final h = _harness(platform: StorePlatform.appStore);
      final c = await _start(h);
      h.backend.script(P.applePurchase, [JsonReply(503, errorBody('PAYMENT_UNAVAILABLE'))]);
      unawaited(_purchase(c).buy(monthlyOffer));
      await _settle();
      h.billing.send([storePurchase(StorePurchaseStatus.purchased, productId: appleMonthly, token: 'jws-1')]);
      await _settle();
      expect(_body(h.backend.to(P.applePurchase).single), {'signedTransaction': 'jws-1'});
      expect(h.billing.finished, isEmpty, reason: 'not recorded: StoreKit sends it again');

      h.backend.script(P.applePurchase, [JsonReply(200, premiumJson(source: 'app_store'))]);
      await _purchase(c).resend();
      expect(h.billing.finished, ['jws-1']);
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.premiumOn);
    });

    test('a transaction left unfinished from before is sent at start without a word on screen', () async {
      final h = _harness(platform: StorePlatform.appStore);
      final c = await _start(h);
      h.backend.script(P.applePurchase, [JsonReply(200, premiumJson(source: 'app_store'))]);
      h.billing.send([storePurchase(StorePurchaseStatus.purchased, productId: appleMonthly, token: 'jws-old')]);
      await _settle();
      expect(h.billing.finished, ['jws-old']);
      expect(_entitlement(c).isPremium, isTrue);
      expect(_flow(c).outcome, isNull);
    });

    test('the same transaction twice at once is sent once', () async {
      final h = _harness(platform: StorePlatform.appStore);
      final c = await _start(h);
      final answer = Completer<FakeReply>();
      h.backend.handlers[P.applePurchase] = (_) => answer.future;
      final p = storePurchase(StorePurchaseStatus.purchased, productId: appleMonthly, token: 'jws-1');
      h.billing
        ..send([p])
        ..send([p]);
      await _settle();
      answer.complete(JsonReply(200, premiumJson(source: 'app_store')));
      await _settle();
      expect(h.backend.calls(P.applePurchase), 1);
      expect(_entitlement(c).isPremium, isTrue);
    });
  });

  group('restoring purchases', () {
    test('none in the store: said so, the server not asked', () async {
      final h = _harness()..billing.restoreResult = const [];
      final c = await _start(h);
      await _purchase(c).restore();
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.nothingToRestore);
      expect(_flow(c).outcome?.count, 0);
      expect(h.backend.calls(P.restorePurchases), 0);
    });

    test('one or more: each sent to the server (at most ten); Premium on', () async {
      final h = _harness()
        ..billing.restoreResult = [
          for (var i = 0; i < 12; i++) storePurchase(StorePurchaseStatus.restored, token: 'gp-$i'),
          storePurchase(StorePurchaseStatus.restored, token: null),
        ];
      final c = await _start(h);
      h.backend.script(P.restorePurchases, [
        JsonReply(200, {...premiumJson(), 'restored': 2, 'skipped': 8}),
      ]);
      await _purchase(c).restore();
      final body = _body(h.backend.to(P.restorePurchases).single);
      expect(body['platform'], 'android');
      final purchases = body['purchases']! as List<Object?>;
      expect(purchases, hasLength(10));
      expect(purchases.first, {'productId': googleSubscription, 'purchaseToken': 'gp-0'});
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.restored);
      expect(_flow(c).outcome?.count, 2);
      expect(_entitlement(c).isPremium, isTrue);
    });

    test('the iPhone sends signed transactions', () async {
      final h = _harness(platform: StorePlatform.appStore)
        ..billing.restoreResult = [storePurchase(StorePurchaseStatus.restored, productId: appleYearly, token: 'jws-9')];
      final c = await _start(h);
      h.backend.script(P.restorePurchases, [
        JsonReply(200, {...premiumJson(source: 'app_store'), 'restored': 1, 'skipped': 0}),
      ]);
      await _purchase(c).restore();
      final body = _body(h.backend.to(P.restorePurchases).single);
      expect(body, {
        'platform': 'ios',
        'purchases': [
          {'signedTransaction': 'jws-9'},
        ],
      });
    });

    test('the store\'s purchases give no Premium: said so', () async {
      final h = _harness()..billing.restoreResult = [storePurchase(StorePurchaseStatus.restored)];
      final c = await _start(h);
      h.backend.script(P.restorePurchases, [
        JsonReply(200, {...subscriptionJson(payments: true), 'restored': 0, 'skipped': 1}),
      ]);
      await _purchase(c).restore();
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.nothingToRestore);
      expect(_flow(c).outcome?.count, 1);
    });

    test('the store or the server fails: said so, nothing spins', () async {
      final h = _harness()..billing.restoreFailure = const StoreFailure(StoreFailureKind.timeout);
      final c = await _start(h);
      await _purchase(c).restore();
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.noAnswer);

      h.billing
        ..restoreFailure = null
        ..restoreResult = [storePurchase(StorePurchaseStatus.restored)];
      h.backend.script(P.restorePurchases, [JsonReply(503, errorBody('PAYMENT_UNAVAILABLE'))]);
      await _purchase(c).restore();
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.refused);
      expect(_code(_flow(c).outcome), ApiErrorCode.paymentUnavailable);
      expect(_flow(c).busy, isFalse);
    });

    test('the server stops part way (a limit): what it applied before shows, read again', () async {
      for (final (status, code) in [(429, 'RATE_LIMITED'), (503, 'PAYMENT_UNAVAILABLE')]) {
        final h = _harness()
          ..billing.restoreResult = [
            storePurchase(StorePurchaseStatus.restored, token: 'gp-1'),
            storePurchase(StorePurchaseStatus.restored, token: 'gp-2'),
          ];
        final c = await _start(h);
        h.backend
          ..script(P.restorePurchases, [JsonReply(status, errorBody(code))])
          // The first purchase was applied before the server stopped.
          ..script(P.subscription, [JsonReply(200, premiumJson())]);
        await _purchase(c).restore();
        await _settle();
        expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.refused, reason: code);
        expect(h.backend.calls(P.subscription), 2, reason: '$code: read again');
        expect(_entitlement(c).isPremium, isTrue, reason: code);
      }
    });

    test('Google Play lists a purchase still waiting for its payment: said to wait, not sent', () async {
      final h = _harness()..billing.restoreResult = [storePurchase(StorePurchaseStatus.pending)];
      final c = await _start(h);
      await _purchase(c).restore();
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.pending);
      expect(h.backend.calls(P.restorePurchases), 0);

      // Next to one that gives Premium: only that one is sent.
      h.billing.restoreResult = [
        storePurchase(StorePurchaseStatus.pending, token: 'gp-waiting'),
        storePurchase(StorePurchaseStatus.restored, token: 'gp-paid'),
      ];
      h.backend.script(P.restorePurchases, [
        JsonReply(200, {...premiumJson(), 'restored': 1, 'skipped': 0}),
      ]);
      await _purchase(c).restore();
      expect(_body(h.backend.to(P.restorePurchases).single)['purchases'], [
        {'productId': googleSubscription, 'purchaseToken': 'gp-paid'},
      ]);
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.restored);
    });
  });

  group('the trial', () {
    test('started by the server; the entitlement it answers replaces the app\'s', () async {
      final h = _harness();
      final c = await _start(h);
      h.backend.script(P.trial, [
        JsonReply(201, premiumJson(state: 'trial', source: 'trial', plan: 'trial', autoRenew: false)),
      ]);
      await _purchase(c).startTrial();
      expect(h.backend.to(P.trial).single.method, 'POST');
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.trialStarted);
      expect(_entitlement(c).state, PremiumState.trial);
      expect(h.billing.calls.where((call) => call != 'listen'), isEmpty, reason: 'the store has no part in it');
    });

    test('TRIAL_ALREADY_USED and FEATURE_DISABLED: said plainly, Premium read again', () async {
      for (final (status, code, expected) in [
        (409, 'TRIAL_ALREADY_USED', ApiErrorCode.trialAlreadyUsed),
        (503, 'FEATURE_DISABLED', ApiErrorCode.featureDisabled),
      ]) {
        final h = _harness();
        final c = await _start(h);
        h.backend
          ..script(P.trial, [JsonReply(status, errorBody(code))])
          ..script(P.subscription, [JsonReply(200, subscriptionJson(payments: true, trialAvailable: false))]);
        await _purchase(c).startTrial();
        await _settle();
        expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.refused, reason: code);
        expect(_code(_flow(c).outcome), expected);
        expect(h.backend.calls(P.subscription), 2, reason: 'read again');
        expect(_entitlement(c).trialAvailable, isFalse);
      }
    });
  });

  group('the user\'s Premium is kept fresh', () {
    test('a Premium-only refusal of any request reads it again, at most every half minute', () async {
      // A trial that ended while the app stayed open.
      final h = SessionHarness(stored: livePair(1));
      h.backend.script(P.subscription, [
        JsonReply(200, premiumJson(state: 'trial', source: 'trial', plan: 'trial', autoRenew: false)),
      ]);
      final c = await _start(h);
      expect(_entitlement(c).isPremium, isTrue);
      expect(c.read(premiumOfferProvider), isFalse);
      h.backend
        ..script(P.subscription, [JsonReply(200, subscriptionJson(payments: true, state: 'expired'))])
        ..script(P.colorProfile, [JsonReply(403, errorBody('PREMIUM_REQUIRED'))]);
      Future<void> refused() async {
        await expectLater(
          h.client.call((api) => api.getProfileApi().getColorProfile()),
          throwsA(isA<ApiHttpFailure>()),
        );
        await _settle();
      }

      // Read moments ago: not again yet.
      await refused();
      expect(h.backend.calls(P.subscription), 1);
      _now = _now.add(SubscriptionController.staleAfter);
      await refused();
      expect(h.backend.calls(P.subscription), 2);
      expect(_entitlement(c).isPremium, isFalse);
      expect(_entitlement(c).state, PremiumState.expired);
      expect(c.read(premiumOfferProvider), isTrue, reason: 'the refusal can offer the paywall now');

      // A full free wardrobe says the same.
      _now = _now.add(SubscriptionController.staleAfter);
      h.backend.script(P.wardrobe, [JsonReply(403, errorBody('WARDROBE_LIMIT_REACHED'))]);
      await expectLater(
        h.client.call((api) => api.getWardrobeApi().listWardrobeItems()),
        throwsA(isA<ApiHttpFailure>()),
      );
      await _settle();
      expect(h.backend.calls(P.subscription), 3);
    });

    test('payments switched on while the app runs: the first refusal brings the offer', () async {
      final h = _harness(payments: false);
      final c = await _start(h);
      expect(c.read(premiumOfferProvider), isFalse);
      _now = _now.add(SubscriptionController.staleAfter);
      h.backend.script(P.subscription, [JsonReply(200, subscriptionJson(payments: true))]);
      h.premiumRefusals.report();
      await _settle();
      expect(c.read(premiumOfferProvider), isTrue);
      expect(h.billing.listening, isTrue);
    });

    test('expired and refunded read as free: the paywall is offered', () async {
      for (final state in ['expired', 'refunded']) {
        final h = SessionHarness(stored: livePair(1));
        h.backend.script(P.subscription, [
          JsonReply(200, subscriptionJson(payments: true, state: state, source: 'google_play', plan: 'monthly')),
        ]);
        final c = await _start(h);
        expect(_entitlement(c).tier, PremiumTier.free, reason: state);
        expect(_entitlement(c).isPremium, isFalse, reason: state);
        expect(_entitlement(c).canBuy, isTrue, reason: state);
        expect(c.read(premiumOfferProvider), isTrue, reason: state);
      }
    });

    test('a read running at sign-out leaves nothing behind', () async {
      final h = _harness();
      final c = await _start(h);
      h.backend
        ..gates[P.subscription] = Gate()
        ..script(P.logout, [JsonReply(204, null)]);
      unawaited(c.read(subscriptionProvider.notifier).refresh());
      await _settle();
      expect(c.read(subscriptionProvider).status, SubscriptionStatus.loading);
      await h.session.logout();
      await _settle();
      h.backend.gates[P.subscription]!.open();
      await _settle();
      expect(c.read(subscriptionProvider).status, SubscriptionStatus.signedOut);
      expect(c.read(subscriptionProvider).entitlement, isNull);
      expect(c.read(premiumOfferProvider), isFalse);
      expect(h.billing.listening, isFalse);
    });

    test('read again after the maintenance mode, keeping what was known meanwhile; '
        'an older answer landing late is dropped', () async {
      final h = _harness();
      final c = await _start(h);
      final older = Completer<FakeReply>();
      var reads = 0;
      h.backend.handlers[P.subscription] = (_) => switch (++reads) {
        1 => older.future,
        _ => JsonReply(200, premiumJson()),
      };
      unawaited(c.read(subscriptionProvider.notifier).refresh());
      await _settle();
      c.read(userDataReloadsProvider.notifier).reload();
      await _settle();
      expect(reads, 2, reason: 'a read of its own, not the one already running');
      expect(_entitlement(c).isPremium, isTrue);
      older.complete(JsonReply(200, subscriptionJson(payments: true)));
      await _settle();
      expect(_entitlement(c).isPremium, isTrue, reason: 'the older answer is dropped');
      expect(c.read(subscriptionProvider).status, SubscriptionStatus.ready);
    });

    test('nothing of Premium flickers while it is read again after the maintenance mode', () async {
      final h = _harness();
      final c = await _start(h);
      h.backend.gates[P.subscription] = Gate();
      c.read(userDataReloadsProvider.notifier).reload();
      await _settle();
      expect(c.read(subscriptionProvider).status, SubscriptionStatus.loading);
      expect(c.read(subscriptionProvider).onSale, isTrue);
      expect(h.billing.listening, isTrue);
      h.backend.gates[P.subscription]!.open();
      await _settle();
      expect(c.read(subscriptionProvider).status, SubscriptionStatus.ready);
    });
  });

  group('the purchase flow holds up', () {
    test('the maintenance mode ending while a purchase is sent: it completes and is shown', () async {
      final h = _harness(platform: StorePlatform.appStore);
      final c = await _start(h);
      final answer = Completer<FakeReply>();
      h.backend.handlers[P.applePurchase] = (_) => answer.future;
      await _buy(c);
      h.billing.send([storePurchase(StorePurchaseStatus.purchased, productId: appleMonthly, token: 'jws-1')]);
      await _settle();
      expect(_flow(c).step, PurchaseStep.verifying);
      c.read(userDataReloadsProvider.notifier).reload();
      await _settle();
      expect(_flow(c).step, PurchaseStep.verifying, reason: 'the flow is not started over');
      answer.complete(JsonReply(200, premiumJson(source: 'app_store')));
      await _settle();
      expect(h.billing.finished, ['jws-1']);
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.premiumOn);
      expect(_entitlement(c).isPremium, isTrue);
    });

    test('signed out while the store is told: the transaction is finished, the answer not kept', () async {
      final h = _harness(platform: StorePlatform.appStore);
      final c = await _start(h);
      h.backend
        ..script(P.applePurchase, [JsonReply(200, premiumJson(source: 'app_store'))])
        ..script(P.logout, [JsonReply(204, null)]);
      final finishing = h.billing.finishGate = Completer<void>();
      await _buy(c);
      h.billing.send([storePurchase(StorePurchaseStatus.purchased, productId: appleMonthly, token: 'jws-1')]);
      await _settle();
      await h.session.logout();
      await _settle();
      finishing.complete();
      await _settle();
      expect(h.billing.finished, ['jws-1'], reason: 'the server recorded it');
      expect(c.read(subscriptionProvider).status, SubscriptionStatus.signedOut);
      expect(c.read(subscriptionProvider).entitlement, isNull, reason: 'not given to nobody');
      expect(_flow(c).outcome, isNull);
      expect(_flow(c).busy, isFalse);
    });

    test('a purchase not sent before sign-out is not sent for the next user', () async {
      final h = _harness();
      final c = await _start(h);
      h.backend.script(P.googlePurchase, [JsonReply(503, errorBody('PAYMENT_UNAVAILABLE'))]);
      await _buy(c);
      h.billing.send([storePurchase(StorePurchaseStatus.purchased)]);
      await _settle();
      expect(_flow(c).canResend, isTrue);
      h.backend.script(P.logout, [JsonReply(204, null)]);
      await h.session.logout();
      await _settle();
      expect(_flow(c).canResend, isFalse);
      await _purchase(c).resend();
      expect(h.backend.calls(P.googlePurchase), 1);
    });

    test('"Qayta yuborish" stays when the paywall opens again', () async {
      final h = _harness();
      final c = await _start(h);
      h.backend.script(P.googlePurchase, [JsonReply(503, errorBody('PAYMENT_UNAVAILABLE'))]);
      await _buy(c);
      h.billing.send([storePurchase(StorePurchaseStatus.purchased)]);
      await _settle();
      _purchase(c).clearOutcome();
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.notSent);
      expect(_code(_flow(c).outcome), ApiErrorCode.paymentUnavailable);
      expect(_flow(c).canResend, isTrue);

      // Another flow's result in between: the paywall opened later still
      // offers to send it.
      await _buy(c);
      h.billing.send([storePurchase(StorePurchaseStatus.cancelled, token: null)]);
      await _settle();
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.cancelled);
      _purchase(c).clearOutcome();
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.notSent);
      expect(_flow(c).canResend, isTrue);
    });

    test('a purchase the store completes after the five-minute wait clears "no answer"', () {
      return _withFakeTime((advance) async {
        final h = _harness();
        final c = await _start(h);
        h.backend.script(P.googlePurchase, [JsonReply(200, premiumJson())]);
        await _buy(c);
        await advance(PremiumPurchaseController.storeAnswerWait);
        expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.noAnswer);
        h.billing.send([storePurchase(StorePurchaseStatus.purchased)]);
        await _settle();
        expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.premiumOn);
        expect(_entitlement(c).isPremium, isTrue);
      });
    });

    test('one store update that fails does not stop the next', () async {
      final h = _harness();
      final c = await _start(h);
      h.backend.script(P.googlePurchase, [JsonReply(200, premiumJson())]);
      h.billing.platformFailures = 1;
      h.billing.send([storePurchase(StorePurchaseStatus.purchased, token: 'gp-broken')]);
      await _settle();
      expect(h.backend.calls(P.googlePurchase), 0);
      h.billing.send([storePurchase(StorePurchaseStatus.purchased, token: 'gp-next')]);
      await _settle();
      expect(h.backend.calls(P.googlePurchase), 1);
      expect(_entitlement(c).isPremium, isTrue);
    });
  });

  group('the second review', () {
    test('a read that started before a purchase was applied does not take Premium back', () async {
      final h = _harness();
      final c = await _start(h);
      h.backend.script(P.googlePurchase, [JsonReply(200, premiumJson())]);
      await _buy(c);
      // The app comes back from the store's sheet: a read starts.
      final reading = h.backend.gates[P.subscription] = Gate();
      _now = _now.add(SubscriptionController.staleAfter);
      unawaited(c.read(subscriptionProvider.notifier).refreshIfStale());
      await _settle();
      h.billing.send([storePurchase(StorePurchaseStatus.purchased)]);
      await _settle();
      expect(_entitlement(c).isPremium, isTrue);
      // The read's answer, from before the purchase, lands last.
      reading.open();
      await _settle();
      expect(_entitlement(c).isPremium, isTrue, reason: 'the older answer is dropped');
      expect(c.read(subscriptionProvider).status, SubscriptionStatus.ready);

      // Nor does it count as a fresh read: the next trigger reads again.
      h.backend
        ..gates.remove(P.subscription)
        ..script(P.subscription, [JsonReply(200, premiumJson())]);
      final before = h.backend.calls(P.subscription);
      _now = _now.add(SubscriptionController.staleAfter);
      await c.read(subscriptionProvider.notifier).refreshIfStale();
      expect(h.backend.calls(P.subscription), before + 1);
    });

    test('payments switched off while the store\'s sheet is open: its answer still arrives', () async {
      final h = _harness();
      final c = await _start(h);
      await _buy(c);
      expect(_flow(c).step, PurchaseStep.buying);
      h.backend.script(P.subscription, [JsonReply(200, subscriptionJson())]);
      await c.read(subscriptionProvider.notifier).refresh();
      await _settle();
      expect(c.read(subscriptionProvider).onSale, isFalse);
      expect(h.billing.listening, isTrue, reason: 'the sheet\'s answer is awaited');

      h.backend.script(P.googlePurchase, [JsonReply(503, errorBody('FEATURE_DISABLED'))]);
      h.billing.send([storePurchase(StorePurchaseStatus.purchased)]);
      await _settle();
      expect(h.backend.calls(P.googlePurchase), 1);
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.paymentsPaused);
      expect(h.billing.listening, isFalse, reason: 'let go once the flow ended');
    });

    test('"payments were switched off" gives way to Premium on when a later read shows it', () async {
      final h = _harness();
      final c = await _start(h);
      h.backend
        ..script(P.googlePurchase, [JsonReply(503, errorBody('FEATURE_DISABLED'))])
        ..script(P.subscription, [JsonReply(200, subscriptionJson())]);
      await _buy(c);
      h.billing.send([storePurchase(StorePurchaseStatus.purchased)]);
      await _settle();
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.paymentsPaused);
      h.backend.script(P.subscription, [JsonReply(200, _paidWhileOff())]);
      await c.read(subscriptionProvider.notifier).refresh();
      await _settle();
      expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.premiumOn);
    });
  });

  group('payments switched off while the user holds Premium', () {
    test('Premium stays known with its end date; nothing is sold or offered', () async {
      final h = SessionHarness(stored: livePair(1));
      h.backend.script(P.subscription, [JsonReply(200, _paidWhileOff())]);
      final c = await _start(h);
      expect(_entitlement(c).isPremium, isTrue);
      expect(_entitlement(c).endsAt, DateTime.utc(2026, 11, 5, 10));
      expect(_entitlement(c).canBuy, isFalse);
      expect(c.read(premiumOfferProvider), isFalse);
      expect(h.billing.listening, isFalse, reason: 'the store is not touched');
    });
  });

  test('a result is forgotten when the paywall opens afresh, never while a step runs', () async {
    final h = _harness();
    final c = await _start(h);
    await _buy(c);
    _purchase(c).clearOutcome();
    expect(_flow(c).step, PurchaseStep.buying);
    h.billing.send([storePurchase(StorePurchaseStatus.cancelled, token: null)]);
    await _settle();
    expect(_flow(c).outcome?.kind, PurchaseOutcomeKind.cancelled);
    _purchase(c).clearOutcome();
    expect(_flow(c).outcome, isNull);
  });
}

/// Runs [body] on a fake clock; [advance] moves it on.
Future<void> _withFakeTime(Future<void> Function(Future<void> Function(Duration) advance) body) async {
  // The controller's timer is the only one waiting minutes; the test's own
  // zone keeps every other timer real.
  final timers = <(Duration, void Function())>[];
  var now = Duration.zero;
  final spec = ZoneSpecification(
    createTimer: (self, parent, zone, duration, callback) {
      if (duration < const Duration(minutes: 1)) return parent.createTimer(zone, duration, callback);
      final at = now + duration;
      timers.add((at, callback));
      return parent.createTimer(zone, const Duration(days: 365), () {});
    },
  );
  await runZoned(
    () => body((d) async {
      now += d;
      for (final (at, callback) in [...timers]) {
        if (at <= now) {
          timers.remove((at, callback));
          callback();
        }
      }
      await _settle();
    }),
    zoneSpecification: spec,
  );
}

/// A paid Premium that runs on after the owner switched payments off.
Map<String, Object?> _paidWhileOff() => {
  'subscription': entitlementJson(
    tier: 'premium',
    state: 'active',
    source: 'google_play',
    plan: 'monthly',
    endsAt: '2026-11-05T10:00:00.000Z',
    trialAvailable: false,
  ),
};
