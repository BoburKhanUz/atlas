import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/session/providers.dart';
import '../../../core/subscription/entitlement.dart';
import '../../../core/subscription/providers.dart';
import '../data/premium_repository.dart';
import '../data/store_billing.dart';
import '../domain/purchase_flow.dart';
import '../providers.dart';

/// Buying Premium through the store, restoring purchases and starting the
/// trial (B11). One for the app: it lives while a user is signed in, so a
/// purchase the store reports later (a pending payment that completed, a
/// StoreKit transaction left unfinished, a renewal) still reaches the
/// server.
///
/// - The store is not touched while payments are off (nothing new shows).
/// - Every store purchase goes to the server; the entitlement it answers
///   replaces the app's ([SubscriptionController.replace]).
/// - Android: nothing is acknowledged here, the server does it. StoreKit: a
///   transaction is finished once the server recorded it, or refused it for
///   good ([purchaseRefusalIsFinal]); otherwise it is kept to send again.
/// - No step waits without end: the store's sheet has [storeAnswerWait],
///   each call its own timeout.
class PremiumPurchaseController extends Notifier<PurchaseFlowState> {
  /// How long a purchase sheet may stay without an answer from the store.
  static const storeAnswerWait = Duration(minutes: 5);

  StreamSubscription<List<StorePurchase>>? _updates;
  Timer? _waiting;

  /// The store's updates, handled one after another.
  Future<void> _queue = Future.value();

  /// Purchases being sent now (by their verification data).
  final _sending = <String>{};

  /// Purchases the server answered for good in this run of the app: the
  /// store sending one again (StoreKit before it is finished, a second
  /// update of the same purchase) is not sent again by itself.
  final _answered = <String>{};

  /// A purchase the server did not get, to send again.
  StorePurchase? _unsent;

  StoreBilling get _store => ref.read(storeBillingProvider);
  PremiumRepository get _repository => ref.read(premiumRepositoryProvider);

  @override
  PurchaseFlowState build() {
    final user = ref.watch(authStateProvider.select((s) => s.user?.id));
    final onSale = ref.watch(subscriptionProvider.select((s) => s.onSale));
    ref.onDispose(() {
      _waiting?.cancel();
      unawaited(_updates?.cancel());
    });
    if (user != null && onSale && _store.platform != null) {
      _updates = _store.purchases.listen(
        (purchases) => _queue = _queue.then((_) => _handleAll(purchases)),
        onError: (Object error, StackTrace stack) => AppLog.warn('store update failed (${error.runtimeType})'),
      );
    }
    return const PurchaseFlowState();
  }

  /// Forgets the last result (the paywall opens afresh); a step that runs
  /// keeps going.
  void clearOutcome() {
    if (state.busy || state.outcome == null) return;
    state = PurchaseFlowState(canResend: _unsent != null);
  }

  /// Opens the store's sheet for [offer].
  Future<void> buy(StoreOffer offer) async {
    if (state.busy) return;
    final platform = _store.platform;
    if (platform == null || !ref.read(subscriptionProvider).onSale) {
      return _end(const PurchaseOutcome(PurchaseOutcomeKind.storeUnavailable));
    }
    state = PurchaseFlowState(step: PurchaseStep.buying, plan: offer.plan);
    var token = ref.read(subscriptionProvider).entitlement?.storeAccountToken;
    if (token == null) {
      // Made at the first read while payments are on: read it again.
      await ref.read(subscriptionProvider.notifier).refresh();
      if (!ref.mounted) return;
      token = ref.read(subscriptionProvider).entitlement?.storeAccountToken;
      if (token == null) {
        final failure = ref.read(subscriptionProvider).failure;
        return _end(
          failure == null
              ? const PurchaseOutcome(PurchaseOutcomeKind.storeFailed)
              : PurchaseOutcome(PurchaseOutcomeKind.refused, failure: failure),
        );
      }
    }
    _waiting = Timer(storeAnswerWait, () {
      if (state.step == PurchaseStep.buying) _end(const PurchaseOutcome(PurchaseOutcomeKind.noAnswer));
    });
    try {
      await _store.buy(offer, accountToken: token);
    } on StoreFailure catch (f) {
      AppLog.info('store purchase not started: $f');
      if (!ref.mounted || state.step != PurchaseStep.buying) return;
      if (f.kind == StoreFailureKind.alreadyOwned) return _restore();
      _end(PurchaseOutcome(_storeKind(f)));
    } catch (error, stack) {
      failureOf(error, stack);
      if (!ref.mounted || state.step != PurchaseStep.buying) return;
      _end(const PurchaseOutcome(PurchaseOutcomeKind.storeFailed));
    }
  }

  /// Sends the purchase the server did not get once more.
  Future<void> resend() async {
    final purchase = _unsent;
    if (state.busy || purchase == null) return;
    _unsent = null;
    await _verify(purchase, shown: true);
  }

  /// "Xaridlarni tiklash": the store's purchases on this phone, each
  /// verified by the server.
  Future<void> restore() async {
    if (state.busy) return;
    if (_store.platform == null || !ref.read(subscriptionProvider).onSale) {
      return _end(const PurchaseOutcome(PurchaseOutcomeKind.storeUnavailable));
    }
    await _restore();
  }

  /// The server's own 7-day trial.
  Future<void> startTrial() async {
    if (state.busy) return;
    state = const PurchaseFlowState(step: PurchaseStep.startingTrial);
    try {
      final e = await _repository.startTrial();
      if (!ref.mounted) return;
      _replace(e);
      _end(const PurchaseOutcome(PurchaseOutcomeKind.trialStarted));
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted) return;
      AppLog.info('trial not started: ${f.describe()}');
      _refreshAfter(f);
      _end(PurchaseOutcome(PurchaseOutcomeKind.refused, failure: f));
    }
  }

  Future<void> _restore() async {
    final platform = _store.platform!;
    state = const PurchaseFlowState(step: PurchaseStep.restoring);
    _waiting?.cancel();
    try {
      final found = [
        for (final p in await _store.restore())
          if (p.verification != null) p,
      ].take(PremiumRepository.maxRestore).toList();
      if (!ref.mounted) return;
      if (found.isEmpty) return _end(const PurchaseOutcome(PurchaseOutcomeKind.nothingToRestore));
      final r = await _repository.restore(platform, found);
      if (!ref.mounted) return;
      _replace(r.entitlement);
      _end(
        r.restored > 0
            ? PurchaseOutcome(PurchaseOutcomeKind.restored, count: r.restored)
            : PurchaseOutcome(PurchaseOutcomeKind.nothingToRestore, count: r.skipped),
      );
    } on StoreFailure catch (f) {
      AppLog.info('store purchases not restored: $f');
      if (ref.mounted) _end(PurchaseOutcome(_storeKind(f)));
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted) return;
      AppLog.info('purchases not restored: ${f.describe()}');
      _refreshAfter(f);
      _end(PurchaseOutcome(PurchaseOutcomeKind.refused, failure: f));
    }
  }

  Future<void> _handleAll(List<StorePurchase> purchases) async {
    for (final p in purchases) {
      if (!ref.mounted) return;
      await _handle(p);
    }
  }

  Future<void> _handle(StorePurchase p) async {
    final buying = state.step == PurchaseStep.buying;
    switch (p.status) {
      // A restore's own list; [restore] sends it.
      case StorePurchaseStatus.restored:
        return;
      case StorePurchaseStatus.pending:
        if (buying) _end(const PurchaseOutcome(PurchaseOutcomeKind.pending));
      case StorePurchaseStatus.cancelled:
        if (buying) _end(const PurchaseOutcome(PurchaseOutcomeKind.cancelled));
      case StorePurchaseStatus.failed:
        if (!buying) return;
        if (p.alreadyOwned) return _restore();
        _end(const PurchaseOutcome(PurchaseOutcomeKind.storeFailed));
      case StorePurchaseStatus.purchased:
        // A purchase the user is not buying now (a renewal, one left from
        // before) is sent without a word on screen.
        await _verify(p, shown: buying);
    }
  }

  Future<void> _verify(StorePurchase p, {required bool shown}) async {
    final token = p.verification;
    final platform = _store.platform;
    if (token == null || platform == null) {
      if (shown) _end(const PurchaseOutcome(PurchaseOutcomeKind.storeFailed));
      return;
    }
    if (!shown && _answered.contains(token)) return;
    if (!_sending.add(token)) return;
    if (shown) {
      _waiting?.cancel();
      state = PurchaseFlowState(step: PurchaseStep.verifying, plan: state.plan);
    }
    try {
      final e = await _repository.submit(platform, p);
      _answered.add(token);
      if (!ref.mounted) return;
      _replace(e);
      await _finish(p);
      if (shown && ref.mounted) _end(const PurchaseOutcome(PurchaseOutcomeKind.premiumOn));
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted) return;
      AppLog.info('store purchase not applied: ${f.describe()}');
      if (purchaseRefusalIsFinal(f)) {
        _answered.add(token);
        await _finish(p);
        if (shown && ref.mounted) _end(PurchaseOutcome(PurchaseOutcomeKind.refused, failure: f));
        return;
      }
      _refreshAfter(f);
      // Payments switched off, or Premium on already: the entitlement read
      // again says what holds; the transaction stays with the store (a
      // restore can send it later).
      if (f case ApiHttpFailure(code: ApiErrorCode.featureDisabled || ApiErrorCode.subscriptionActive)) {
        if (shown) _end(PurchaseOutcome(PurchaseOutcomeKind.refused, failure: f));
        return;
      }
      _unsent = p;
      if (shown) _end(PurchaseOutcome(PurchaseOutcomeKind.notSent, failure: f));
    } finally {
      _sending.remove(token);
    }
  }

  Future<void> _finish(StorePurchase p) async {
    try {
      await _store.finish(p);
    } on Object catch (e) {
      AppLog.warn('store purchase not finished (${e.runtimeType})');
    }
  }

  void _replace(Entitlement e) => ref.read(subscriptionProvider.notifier).replace(e);

  /// After a refusal that says the entitlement changed (payments switched
  /// off, the trial used, Premium already on), it is read again.
  void _refreshAfter(ApiFailure f) {
    if (f case ApiHttpFailure(
      code: ApiErrorCode.featureDisabled || ApiErrorCode.trialAlreadyUsed || ApiErrorCode.subscriptionActive,
    )) {
      unawaited(ref.read(subscriptionProvider.notifier).refresh());
    }
  }

  void _end(PurchaseOutcome outcome) {
    _waiting?.cancel();
    _waiting = null;
    state = PurchaseFlowState(outcome: outcome, canResend: _unsent != null);
  }

  static PurchaseOutcomeKind _storeKind(StoreFailure f) => switch (f.kind) {
    StoreFailureKind.unavailable => PurchaseOutcomeKind.storeUnavailable,
    StoreFailureKind.timeout => PurchaseOutcomeKind.noAnswer,
    StoreFailureKind.alreadyOwned || StoreFailureKind.failed => PurchaseOutcomeKind.storeFailed,
  };
}
