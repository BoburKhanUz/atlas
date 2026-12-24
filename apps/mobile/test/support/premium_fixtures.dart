import 'dart:async';

import 'package:atlas_mobile/core/subscription/entitlement.dart';
import 'package:atlas_mobile/features/premium/data/store_billing.dart';

/// The user's store account token in the fixtures (a contract UUID).
const storeToken = '6f1d2c4e-1111-4a2b-8c3d-000000000001';

/// The server's product ids (apps/api/internal/stores/service.go).
const googleSubscription = 'premium';
const appleMonthly = 'uz.lookly.premium.monthly';
const appleYearly = 'uz.lookly.premium.yearly';

Map<String, Object?> limitsJson({
  int stylistChat = 10,
  int outfitExplanation = 10,
  int clothingAnalysis = 30,
  int colorAnalysis = 10,
  int purchaseCheck = 3,
  int? wardrobeItems,
}) => {
  'stylistChat': stylistChat,
  'outfitExplanation': outfitExplanation,
  'clothingAnalysis': clothingAnalysis,
  'colorAnalysis': colorAnalysis,
  'purchaseCheck': purchaseCheck,
  'wardrobeItems': wardrobeItems,
};

/// `SubscriptionEntitlement` as the server answers it. The default is the
/// answer while the payments switch is off (B11's release state): nothing
/// sold, nothing locked, the server's own limits.
Map<String, Object?> entitlementJson({
  bool payments = false,
  String tier = 'free',
  String state = 'none',
  String? source,
  String? plan,
  String? endsAt,
  bool autoRenew = false,
  bool? trialAvailable,
  Map<String, Object?>? limits,
  Map<String, Object?>? premiumLimits,
  List<String>? locked,
  List<String>? premiumFeatures,
  String? token,
}) => {
  'paymentsEnabled': payments,
  'tier': tier,
  'state': state,
  'source': source,
  'plan': plan,
  'endsAt': endsAt,
  'autoRenew': autoRenew,
  'trialAvailable': trialAvailable ?? (payments && tier == 'free' && state == 'none'),
  'trialDays': 7,
  'limits': limits ?? (payments && tier == 'free' ? limitsJson(wardrobeItems: 10) : limitsJson()),
  'premiumLimits':
      premiumLimits ??
      (payments ? limitsJson(stylistChat: 50, outfitExplanation: 30, clothingAnalysis: 50, purchaseCheck: 20) : null),
  'lockedFeatures': locked ?? (payments && tier == 'free' ? _defaultPremiumOnly : const <String>[]),
  'premiumFeatures': premiumFeatures ?? (payments ? _defaultPremiumOnly : const <String>[]),
  'storeAccountToken': token ?? (payments ? storeToken : null),
  'storeProducts': {
    'googlePlaySubscriptionId': googleSubscription,
    'googlePlayBasePlans': {'monthly': 'monthly', 'yearly': 'yearly'},
    'appStoreProductIds': {'monthly': appleMonthly, 'yearly': appleYearly},
  },
};

const _defaultPremiumOnly = ['colorProfile', 'wardrobeInsights', 'unlimitedWardrobe'];

/// `{"subscription": …}` (GET /subscription, the purchase and trial answers).
Map<String, Object?> subscriptionJson({
  bool payments = false,
  String tier = 'free',
  String state = 'none',
  String? source,
  String? plan,
  String? endsAt,
  bool autoRenew = false,
  bool? trialAvailable,
  List<String>? locked,
  List<String>? premiumFeatures,
  String? token,
}) => {
  'subscription': entitlementJson(
    payments: payments,
    tier: tier,
    state: state,
    source: source,
    plan: plan,
    endsAt: endsAt,
    autoRenew: autoRenew,
    trialAvailable: trialAvailable,
    locked: locked,
    premiumFeatures: premiumFeatures,
    token: token,
  ),
};

/// Premium after a purchase on [source], until [endsAt].
Map<String, Object?> premiumJson({
  String state = 'active',
  String source = 'google_play',
  String plan = 'monthly',
  String endsAt = '2026-11-05T10:00:00.000Z',
  bool autoRenew = true,
}) => {
  'subscription': entitlementJson(
    payments: true,
    tier: 'premium',
    state: state,
    source: source,
    plan: plan,
    endsAt: endsAt,
    autoRenew: autoRenew,
    trialAvailable: false,
    limits: limitsJson(stylistChat: 50, outfitExplanation: 30, clothingAnalysis: 50),
    locked: const [],
  ),
};

const monthlyOffer = StoreOffer(plan: PremiumPlan.monthly, productId: googleSubscription, price: '49 000 so‘m');
const yearlyOffer = StoreOffer(plan: PremiumPlan.yearly, productId: googleSubscription, price: '399 000 so‘m');

/// A purchase as the store reports it ([token]: Google's purchase token).
StorePurchase storePurchase(
  StorePurchaseStatus status, {
  String productId = googleSubscription,
  String? token = 'gp-token-1',
  bool alreadyOwned = false,
}) => StorePurchase(status: status, productId: productId, verification: token, alreadyOwned: alreadyOwned);

/// The phone's store in tests: what the app asked of it, and what it
/// answers; purchase updates are sent by the test ([send]).
class FakeStoreBilling implements StoreBilling {
  StorePlatform? _platform = StorePlatform.googlePlay;

  /// The next reads of [platform] that throw (a store that breaks).
  int platformFailures = 0;

  @override
  StorePlatform? get platform {
    if (platformFailures > 0) {
      platformFailures--;
      throw StateError('the store broke');
    }
    return _platform;
  }

  set platform(StorePlatform? value) => _platform = value;

  bool available = true;
  List<StoreOffer> offerList = const [monthlyOffer, yearlyOffer];

  /// Thrown by [offers], [buy] or [restore] when set.
  StoreFailure? offersFailure;
  StoreFailure? buyFailure;
  StoreFailure? restoreFailure;

  /// Answers [restore].
  List<StorePurchase> restoreResult = const [];

  /// Held answers, completed by the test.
  Completer<void>? offersGate;

  /// Everything the app asked, in order: `available`, `offers`,
  /// `buy:<plan>:<accountToken>`, `restore`, `finish:<verification>`,
  /// `listen`.
  final calls = <String>[];

  late final _updates = StreamController<List<StorePurchase>>.broadcast(onListen: () => calls.add('listen'));

  /// The app listens to the store's updates now.
  bool get listening => _updates.hasListener;

  /// The store reports [purchases].
  void send(List<StorePurchase> purchases) => _updates.add(purchases);

  List<String> get finished => [
    for (final c in calls)
      if (c.startsWith('finish:')) c.substring('finish:'.length),
  ];

  @override
  Stream<List<StorePurchase>> get purchases => _updates.stream;

  @override
  Future<bool> isAvailable() async {
    calls.add('available');
    return available;
  }

  @override
  Future<List<StoreOffer>> offers(StoreProductIds ids) async {
    calls.add('offers');
    await offersGate?.future;
    if (offersFailure case final f?) throw f;
    return offerList;
  }

  @override
  Future<void> buy(StoreOffer offer, {required String accountToken}) async {
    calls.add('buy:${offer.plan.name}:$accountToken');
    if (buyFailure case final f?) throw f;
  }

  @override
  Future<List<StorePurchase>> restore() async {
    calls.add('restore');
    if (restoreFailure case final f?) throw f;
    return restoreResult;
  }

  /// Holds [finish] until completed by the test (recorded once it ends).
  Completer<void>? finishGate;

  @override
  Future<void> finish(StorePurchase purchase) async {
    await finishGate?.future;
    calls.add('finish:${purchase.verification}');
  }
}
