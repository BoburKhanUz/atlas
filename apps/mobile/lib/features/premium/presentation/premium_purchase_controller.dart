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
///   The switch turning is followed without starting over: a purchase being
///   sent keeps going.
/// - Every store purchase goes to the server; the entitlement it answers
///   replaces the app's ([SubscriptionController.replace]).
/// - Android: nothing is acknowledged here, the server does it. StoreKit: a
///   transaction is finished once the server recorded it, or refused it for
///   good ([purchaseRefusalIsFinal]), whatever happened in the app meanwhile;
///   otherwise it is kept to send again.
/// - No step waits without end: the store's sheet has [storeAnswerWait],
///   each call its own timeout.
/// - Another user (or none) starts it over: an answer for the last one is
///   not shown, and nothing of theirs is sent again.
class PremiumPurchaseController extends Notifier<PurchaseFlowState> {
  /// How long a purchase sheet may stay without an answer from the store.
  static const storeAnswerWait = Duration(minutes: 5);

  /// After a purchase met payments switched off, the user's Premium is read
  /// again this much later: the store's notification has applied it by
  /// then, as a rule.
  static const pausedRecheck = Duration(minutes: 2);

  StreamSubscription<List<StorePurchase>>? _updates;
  Timer? _waiting;
  Timer? _recheck;

  /// The store's updates, handled one after another.
  Future<void> _queue = Future.value();

  /// Purchases being sent now (by their verification data).
  final _sending = <String>{};

  /// Purchases the server answered for good in this run of the app: the
  /// store sending one again (StoreKit before it is finished, a second
  /// update of the same purchase) is not sent again by itself.
  final _answered = <String>{};

  /// A purchase the server did not get, to send again, and why.
  StorePurchase? _unsent;
  ApiFailure? _unsentFailure;

  /// Bumped at every build (another user, or none): a step started under an
  /// earlier one changes nothing here. Riverpod keeps this object across
  /// builds.
  int _epoch = 0;

  StoreBilling get _store => ref.read(storeBillingProvider);
  PremiumRepository get _repository => ref.read(premiumRepositoryProvider);

  bool _current(int epoch) => ref.mounted && epoch == _epoch;

  @override
  PurchaseFlowState build() {
    final user = ref.watch(authStateProvider.select((s) => s.user?.id));
    _epoch++;
    _waiting?.cancel();
    _recheck?.cancel();
    _sending.clear();
    _answered.clear();
    _unsent = null;
    _unsentFailure = null;
    ref.onDispose(() {
      _waiting?.cancel();
      _recheck?.cancel();
      _stopListening();
    });
    if (user != null) {
      ref
        ..listen(subscriptionProvider.select((s) => s.onSale), (previous, onSale) {
          if (onSale) {
            _listen();
          } else if (previous == null || !state.busy) {
            // (null: this build's first call, before its state exists.)
            // Switched off while a sheet is open: its answer is still
            // awaited; the store is let go when the flow ends ([_end]).
            _stopListening();
          }
        }, fireImmediately: true)
        // A read showing Premium (the store's notification applied a
        // purchase, a pending payment completed) replaces a result it makes
        // untrue.
        ..listen(subscriptionProvider.select((s) => s.entitlement?.isPremium ?? false), (was, now) {
          if (now && was == false && _staleOutcome) _end(const PurchaseOutcome(PurchaseOutcomeKind.premiumOn));
        });
    }
    return const PurchaseFlowState();
  }

  void _listen() {
    if (_updates != null || _store.platform == null) return;
    final epoch = _epoch;
    _updates = _store.purchases.listen(
      (purchases) => _queue = _queue
          .then((_) => _handleAll(purchases, epoch))
          .catchError(
            (Object error, StackTrace stack) => AppLog.warn('store update not handled (${error.runtimeType})'),
          ),
      onError: (Object error, StackTrace stack) => AppLog.warn('store update failed (${error.runtimeType})'),
    );
  }

  void _stopListening() {
    unawaited(_updates?.cancel());
    _updates = null;
  }

  /// Forgets the last result (the paywall opens afresh); a step that runs
  /// keeps going. A purchase the server did not get stays on show, with
  /// "Qayta yuborish".
  void clearOutcome() {
    if (state.busy || state.outcome == null) return;
    state = _unsentState();
  }

  /// Opens the store's sheet for [offer].
  Future<void> buy(StoreOffer offer) async {
    if (state.busy) return;
    final store = _store;
    final epoch = _epoch;
    if (store.platform == null || !ref.read(subscriptionProvider).onSale) {
      return _end(const PurchaseOutcome(PurchaseOutcomeKind.storeUnavailable));
    }
    state = PurchaseFlowState(step: PurchaseStep.buying, plan: offer.plan, canResend: _unsent != null);
    var token = ref.read(subscriptionProvider).entitlement?.storeAccountToken;
    if (token == null) {
      // Made at the first read while payments are on: read it again.
      await ref.read(subscriptionProvider.notifier).refresh();
      if (!_current(epoch)) return;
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
      if (_current(epoch) && state.step == PurchaseStep.buying) {
        _end(const PurchaseOutcome(PurchaseOutcomeKind.noAnswer));
      }
    });
    try {
      await store.buy(offer, accountToken: token);
    } on StoreFailure catch (f) {
      AppLog.info('store purchase not started: $f');
      if (!_current(epoch) || state.step != PurchaseStep.buying) return;
      if (f.kind == StoreFailureKind.alreadyOwned) return _restore();
      _end(PurchaseOutcome(_storeKind(f)));
    } catch (error, stack) {
      failureOf(error, stack);
      if (!_current(epoch) || state.step != PurchaseStep.buying) return;
      _end(const PurchaseOutcome(PurchaseOutcomeKind.storeFailed));
    }
  }

  /// Sends the purchase the server did not get once more.
  Future<void> resend() async {
    final purchase = _unsent;
    if (state.busy || purchase == null) return;
    _unsent = null;
    _unsentFailure = null;
    await _verify(purchase, shown: true, epoch: _epoch);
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

  /// The server's own trial.
  Future<void> startTrial() async {
    if (state.busy) return;
    final repository = _repository;
    final epoch = _epoch;
    state = PurchaseFlowState(step: PurchaseStep.startingTrial, canResend: _unsent != null);
    try {
      final e = await repository.startTrial();
      if (!_current(epoch)) return;
      _replace(e);
      _end(const PurchaseOutcome(PurchaseOutcomeKind.trialStarted));
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!_current(epoch)) return;
      AppLog.info('trial not started: ${f.describe()}');
      // The trial used, Premium on already, payments switched off: the
      // entitlement read again says what holds.
      if (f case ApiHttpFailure(
        code: ApiErrorCode.trialAlreadyUsed || ApiErrorCode.subscriptionActive || ApiErrorCode.featureDisabled,
      )) {
        _refreshNow();
      }
      _end(PurchaseOutcome(PurchaseOutcomeKind.refused, failure: f));
    }
  }

  Future<void> _restore() async {
    final store = _store;
    final platform = store.platform!;
    final repository = _repository;
    final epoch = _epoch;
    state = PurchaseFlowState(step: PurchaseStep.restoring, canResend: _unsent != null);
    _waiting?.cancel();
    try {
      final all = await store.restore();
      if (!_current(epoch)) return;
      final found = [
        for (final p in all)
          if (p.status == StorePurchaseStatus.restored && p.verification != null) p,
      ].take(PremiumRepository.maxRestore).toList();
      if (found.isEmpty) {
        // Google Play lists a purchase still waiting for its payment among
        // the restored ones: it gives nothing yet, and is not the user's
        // fault.
        final waiting = all.any((p) => p.status == StorePurchaseStatus.pending);
        return _end(PurchaseOutcome(waiting ? PurchaseOutcomeKind.pending : PurchaseOutcomeKind.nothingToRestore));
      }
      final r = await repository.restore(platform, found);
      if (!_current(epoch)) return;
      _replace(r.entitlement);
      _end(
        r.restored > 0
            ? PurchaseOutcome(PurchaseOutcomeKind.restored, count: r.restored)
            : PurchaseOutcome(PurchaseOutcomeKind.nothingToRestore, count: r.skipped),
      );
    } on StoreFailure catch (f) {
      AppLog.info('store purchases not restored: $f');
      if (_current(epoch)) _end(PurchaseOutcome(_storeKind(f)));
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!_current(epoch)) return;
      AppLog.info('purchases not restored: ${f.describe()}');
      // The server keeps what it applied before it stopped (a limit, the
      // store not reachable): the entitlement is read again.
      _refreshNow();
      _end(PurchaseOutcome(PurchaseOutcomeKind.refused, failure: f));
    }
  }

  Future<void> _handleAll(List<StorePurchase> purchases, int epoch) async {
    for (final p in purchases) {
      if (!_current(epoch)) return;
      await _handle(p, epoch);
    }
  }

  Future<void> _handle(StorePurchase p, int epoch) async {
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
        // A purchase the user is not buying now (a renewal, a pending one
        // that completed, one left from before) is sent without a word on
        // screen, unless a result it changes is on show.
        await _verify(p, shown: buying, epoch: epoch);
    }
  }

  Future<void> _verify(StorePurchase p, {required bool shown, required int epoch}) async {
    final token = p.verification;
    // Taken now: the store is told the server's answer even if this user's
    // session ends meanwhile.
    final store = _store;
    final platform = store.platform;
    final repository = _repository;
    if (token == null || platform == null) {
      if (shown) _end(const PurchaseOutcome(PurchaseOutcomeKind.storeFailed));
      return;
    }
    if (!shown && _answered.contains(token)) return;
    if (!_sending.add(token)) return;
    if (shown) {
      _waiting?.cancel();
      state = PurchaseFlowState(step: PurchaseStep.verifying, plan: state.plan, canResend: _unsent != null);
    }
    try {
      final e = await repository.submit(platform, p);
      _answered.add(token);
      // Recorded by the server: StoreKit's transaction is finished, whatever
      // happened here meanwhile.
      await _finish(store, p);
      if (!_current(epoch)) return;
      _replace(e);
      // A result it makes stale ("the store did not answer", "the payment
      // waits") gives way to it.
      if (shown || _staleOutcome) _end(const PurchaseOutcome(PurchaseOutcomeKind.premiumOn));
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('store purchase not applied: ${f.describe()}');
      if (purchaseRefusalIsFinal(f)) {
        _answered.add(token);
        await _finish(store, p);
        if (shown && _current(epoch)) _end(PurchaseOutcome(PurchaseOutcomeKind.refused, failure: f));
        return;
      }
      // Another user now: theirs is not sent again from here (StoreKit sends
      // an unfinished transaction again at the next start; a restore finds a
      // Google Play one).
      if (!_current(epoch)) return;
      if (f case ApiHttpFailure(code: ApiErrorCode.featureDisabled)) {
        // Payments switched off after the store took the money: the store's
        // notification applies the purchase; the transaction stays with the
        // store meanwhile.
        _refreshNow();
        _recheckLater(epoch);
        if (shown) _end(const PurchaseOutcome(PurchaseOutcomeKind.paymentsPaused));
        return;
      }
      _unsent = p;
      _unsentFailure = f;
      if (shown || !state.busy) _end(PurchaseOutcome(PurchaseOutcomeKind.notSent, failure: f));
    } finally {
      _sending.remove(token);
    }
  }

  /// A result on show that a purchase applied now makes untrue.
  bool get _staleOutcome =>
      !state.busy &&
      switch (state.outcome?.kind) {
        PurchaseOutcomeKind.noAnswer ||
        PurchaseOutcomeKind.pending ||
        PurchaseOutcomeKind.storeFailed ||
        PurchaseOutcomeKind.notSent ||
        PurchaseOutcomeKind.paymentsPaused => true,
        _ => false,
      };

  static Future<void> _finish(StoreBilling store, StorePurchase p) async {
    try {
      await store.finish(p);
    } on Object catch (e) {
      AppLog.warn('store purchase not finished (${e.runtimeType})');
    }
  }

  void _replace(Entitlement e) => ref.read(subscriptionProvider.notifier).replace(e);

  void _refreshNow() => unawaited(ref.read(subscriptionProvider.notifier).refresh());

  void _recheckLater(int epoch) {
    _recheck?.cancel();
    _recheck = Timer(pausedRecheck, () {
      if (_current(epoch)) _refreshNow();
    });
  }

  PurchaseFlowState _unsentState() => _unsent == null
      ? const PurchaseFlowState()
      : PurchaseFlowState(
          outcome: PurchaseOutcome(PurchaseOutcomeKind.notSent, failure: _unsentFailure),
          canResend: true,
        );

  void _end(PurchaseOutcome outcome) {
    _waiting?.cancel();
    _waiting = null;
    state = PurchaseFlowState(outcome: outcome, canResend: _unsent != null);
    if (!ref.read(subscriptionProvider).onSale) _stopListening();
  }

  static PurchaseOutcomeKind _storeKind(StoreFailure f) => switch (f.kind) {
    StoreFailureKind.unavailable => PurchaseOutcomeKind.storeUnavailable,
    StoreFailureKind.timeout => PurchaseOutcomeKind.noAnswer,
    StoreFailureKind.alreadyOwned || StoreFailureKind.failed => PurchaseOutcomeKind.storeFailed,
  };
}
