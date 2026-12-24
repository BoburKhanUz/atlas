import 'package:flutter/foundation.dart';

import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/subscription/entitlement.dart';

/// What the Premium flow is doing now. Each step ends, in a result or a
/// failure: none waits without end.
enum PurchaseStep {
  idle,

  /// The store's sheet is open; its answer comes on the store's stream.
  buying,

  /// The server verifies the store's purchase.
  verifying,
  restoring,
  startingTrial,
}

enum PurchaseOutcomeKind {
  /// The server verified the purchase: Premium is on.
  premiumOn,
  trialStarted,

  /// The restore gave or extended Premium ([PurchaseOutcome.count] purchases).
  restored,

  /// The store has no purchase on this phone, or none of them gives Premium
  /// ([PurchaseOutcome.count] skipped by the server).
  nothingToRestore,

  /// The store waits for the payment (a cash or bank payment, a parent's
  /// approval): Premium comes when it is paid.
  pending,
  cancelled,
  storeFailed,

  /// The store cannot sell on this phone now.
  storeUnavailable,

  /// The store did not answer in time.
  noAnswer,

  /// The server refused ([PurchaseOutcome.failure] says why).
  refused,

  /// The store took the money, but the owner switched payments off
  /// meanwhile, so the server did not take the purchase from the app
  /// (FEATURE_DISABLED): the store's own notification to the server applies
  /// it (docs/plan/B11.md, decision 8). Premium is read again later.
  paymentsPaused,

  /// The store took the purchase, but the server did not get it: send it
  /// again ([PurchaseOutcome.failure] says why).
  notSent,
}

@immutable
final class PurchaseOutcome {
  const PurchaseOutcome(this.kind, {this.failure, this.count = 0});
  final PurchaseOutcomeKind kind;
  final ApiFailure? failure;
  final int count;

  bool get good => switch (kind) {
    PurchaseOutcomeKind.premiumOn || PurchaseOutcomeKind.trialStarted || PurchaseOutcomeKind.restored => true,
    _ => false,
  };

  @override
  bool operator ==(Object other) =>
      other is PurchaseOutcome && other.kind == kind && other.failure == failure && other.count == count;

  @override
  int get hashCode => Object.hash(kind, failure, count);

  @override
  String toString() => 'PurchaseOutcome(${kind.name}, ${failure?.describe()}, $count)';
}

@immutable
final class PurchaseFlowState {
  const PurchaseFlowState({this.step = PurchaseStep.idle, this.plan, this.outcome, this.canResend = false});

  final PurchaseStep step;

  /// The plan being bought.
  final PremiumPlan? plan;

  /// The last flow's result, shown until the next one starts.
  final PurchaseOutcome? outcome;

  /// A purchase the server did not get is kept to send again.
  final bool canResend;

  bool get busy => step != PurchaseStep.idle;
}

/// The server's answer about a store purchase is final: it will not change
/// if the same purchase is sent again (not ours, another account's, a
/// malformed one). A StoreKit transaction refused so is finished, so the
/// store stops sending it; anything else (no network, the store not
/// reachable from the server, payments off) is tried again later.
bool purchaseRefusalIsFinal(ApiFailure f) => switch (f) {
  ApiHttpFailure(
    code: ApiErrorCode.purchaseInvalid ||
        ApiErrorCode.purchaseInUse ||
        ApiErrorCode.validationError ||
        ApiErrorCode.badRequest,
  ) =>
    true,
  _ => false,
};
