// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'subscription_entitlement.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const SubscriptionEntitlementTierEnum _$subscriptionEntitlementTierEnum_free = const SubscriptionEntitlementTierEnum._(
  'free',
);
const SubscriptionEntitlementTierEnum _$subscriptionEntitlementTierEnum_premium =
    const SubscriptionEntitlementTierEnum._('premium');
const SubscriptionEntitlementTierEnum _$subscriptionEntitlementTierEnum_unknownDefaultOpenApi =
    const SubscriptionEntitlementTierEnum._('unknownDefaultOpenApi');

SubscriptionEntitlementTierEnum _$subscriptionEntitlementTierEnumValueOf(String name) {
  switch (name) {
    case 'free':
      return _$subscriptionEntitlementTierEnum_free;
    case 'premium':
      return _$subscriptionEntitlementTierEnum_premium;
    case 'unknownDefaultOpenApi':
      return _$subscriptionEntitlementTierEnum_unknownDefaultOpenApi;
    default:
      return _$subscriptionEntitlementTierEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<SubscriptionEntitlementTierEnum> _$subscriptionEntitlementTierEnumValues =
    BuiltSet<SubscriptionEntitlementTierEnum>(const <SubscriptionEntitlementTierEnum>[
      _$subscriptionEntitlementTierEnum_free,
      _$subscriptionEntitlementTierEnum_premium,
      _$subscriptionEntitlementTierEnum_unknownDefaultOpenApi,
    ]);

const SubscriptionEntitlementTrialDaysEnum _$subscriptionEntitlementTrialDaysEnum_number7 =
    const SubscriptionEntitlementTrialDaysEnum._('number7');
const SubscriptionEntitlementTrialDaysEnum _$subscriptionEntitlementTrialDaysEnum_unknownDefaultOpenApi =
    const SubscriptionEntitlementTrialDaysEnum._('unknownDefaultOpenApi');

SubscriptionEntitlementTrialDaysEnum _$subscriptionEntitlementTrialDaysEnumValueOf(String name) {
  switch (name) {
    case 'number7':
      return _$subscriptionEntitlementTrialDaysEnum_number7;
    case 'unknownDefaultOpenApi':
      return _$subscriptionEntitlementTrialDaysEnum_unknownDefaultOpenApi;
    default:
      return _$subscriptionEntitlementTrialDaysEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<SubscriptionEntitlementTrialDaysEnum> _$subscriptionEntitlementTrialDaysEnumValues =
    BuiltSet<SubscriptionEntitlementTrialDaysEnum>(const <SubscriptionEntitlementTrialDaysEnum>[
      _$subscriptionEntitlementTrialDaysEnum_number7,
      _$subscriptionEntitlementTrialDaysEnum_unknownDefaultOpenApi,
    ]);

Serializer<SubscriptionEntitlementTierEnum> _$subscriptionEntitlementTierEnumSerializer =
    _$SubscriptionEntitlementTierEnumSerializer();
Serializer<SubscriptionEntitlementTrialDaysEnum> _$subscriptionEntitlementTrialDaysEnumSerializer =
    _$SubscriptionEntitlementTrialDaysEnumSerializer();

class _$SubscriptionEntitlementTierEnumSerializer implements PrimitiveSerializer<SubscriptionEntitlementTierEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'free': 'free',
    'premium': 'premium',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'free': 'free',
    'premium': 'premium',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[SubscriptionEntitlementTierEnum];
  @override
  final String wireName = 'SubscriptionEntitlementTierEnum';

  @override
  Object serialize(
    Serializers serializers,
    SubscriptionEntitlementTierEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  SubscriptionEntitlementTierEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => SubscriptionEntitlementTierEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$SubscriptionEntitlementTrialDaysEnumSerializer
    implements PrimitiveSerializer<SubscriptionEntitlementTrialDaysEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{'number7': 7, 'unknownDefaultOpenApi': 11184809};
  static const Map<Object, String> _fromWire = const <Object, String>{7: 'number7', 11184809: 'unknownDefaultOpenApi'};

  @override
  final Iterable<Type> types = const <Type>[SubscriptionEntitlementTrialDaysEnum];
  @override
  final String wireName = 'SubscriptionEntitlementTrialDaysEnum';

  @override
  Object serialize(
    Serializers serializers,
    SubscriptionEntitlementTrialDaysEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  SubscriptionEntitlementTrialDaysEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => SubscriptionEntitlementTrialDaysEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$SubscriptionEntitlement extends SubscriptionEntitlement {
  @override
  final bool paymentsEnabled;
  @override
  final SubscriptionEntitlementTierEnum tier;
  @override
  final SubscriptionState state;
  @override
  final SubscriptionSource? source_;
  @override
  final SubscriptionPlan? plan;
  @override
  final DateTime? endsAt;
  @override
  final bool autoRenew;
  @override
  final bool trialAvailable;
  @override
  final SubscriptionEntitlementTrialDaysEnum trialDays;
  @override
  final SubscriptionLimits limits;
  @override
  final SubscriptionLimits? premiumLimits;
  @override
  final BuiltList<PremiumFeature> lockedFeatures;
  @override
  final BuiltList<PremiumFeature> premiumFeatures;
  @override
  final String storeAccountToken;
  @override
  final StoreProducts storeProducts;

  factory _$SubscriptionEntitlement([void Function(SubscriptionEntitlementBuilder)? updates]) =>
      (SubscriptionEntitlementBuilder()..update(updates))._build();

  _$SubscriptionEntitlement._({
    required this.paymentsEnabled,
    required this.tier,
    required this.state,
    this.source_,
    this.plan,
    this.endsAt,
    required this.autoRenew,
    required this.trialAvailable,
    required this.trialDays,
    required this.limits,
    this.premiumLimits,
    required this.lockedFeatures,
    required this.premiumFeatures,
    required this.storeAccountToken,
    required this.storeProducts,
  }) : super._();
  @override
  SubscriptionEntitlement rebuild(void Function(SubscriptionEntitlementBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  SubscriptionEntitlementBuilder toBuilder() => SubscriptionEntitlementBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is SubscriptionEntitlement &&
        paymentsEnabled == other.paymentsEnabled &&
        tier == other.tier &&
        state == other.state &&
        source_ == other.source_ &&
        plan == other.plan &&
        endsAt == other.endsAt &&
        autoRenew == other.autoRenew &&
        trialAvailable == other.trialAvailable &&
        trialDays == other.trialDays &&
        limits == other.limits &&
        premiumLimits == other.premiumLimits &&
        lockedFeatures == other.lockedFeatures &&
        premiumFeatures == other.premiumFeatures &&
        storeAccountToken == other.storeAccountToken &&
        storeProducts == other.storeProducts;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, paymentsEnabled.hashCode);
    _$hash = $jc(_$hash, tier.hashCode);
    _$hash = $jc(_$hash, state.hashCode);
    _$hash = $jc(_$hash, source_.hashCode);
    _$hash = $jc(_$hash, plan.hashCode);
    _$hash = $jc(_$hash, endsAt.hashCode);
    _$hash = $jc(_$hash, autoRenew.hashCode);
    _$hash = $jc(_$hash, trialAvailable.hashCode);
    _$hash = $jc(_$hash, trialDays.hashCode);
    _$hash = $jc(_$hash, limits.hashCode);
    _$hash = $jc(_$hash, premiumLimits.hashCode);
    _$hash = $jc(_$hash, lockedFeatures.hashCode);
    _$hash = $jc(_$hash, premiumFeatures.hashCode);
    _$hash = $jc(_$hash, storeAccountToken.hashCode);
    _$hash = $jc(_$hash, storeProducts.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'SubscriptionEntitlement')
          ..add('paymentsEnabled', paymentsEnabled)
          ..add('tier', tier)
          ..add('state', state)
          ..add('source_', source_)
          ..add('plan', plan)
          ..add('endsAt', endsAt)
          ..add('autoRenew', autoRenew)
          ..add('trialAvailable', trialAvailable)
          ..add('trialDays', trialDays)
          ..add('limits', limits)
          ..add('premiumLimits', premiumLimits)
          ..add('lockedFeatures', lockedFeatures)
          ..add('premiumFeatures', premiumFeatures)
          ..add('storeAccountToken', storeAccountToken)
          ..add('storeProducts', storeProducts))
        .toString();
  }
}

class SubscriptionEntitlementBuilder implements Builder<SubscriptionEntitlement, SubscriptionEntitlementBuilder> {
  _$SubscriptionEntitlement? _$v;

  bool? _paymentsEnabled;
  bool? get paymentsEnabled => _$this._paymentsEnabled;
  set paymentsEnabled(bool? paymentsEnabled) => _$this._paymentsEnabled = paymentsEnabled;

  SubscriptionEntitlementTierEnum? _tier;
  SubscriptionEntitlementTierEnum? get tier => _$this._tier;
  set tier(SubscriptionEntitlementTierEnum? tier) => _$this._tier = tier;

  SubscriptionState? _state;
  SubscriptionState? get state => _$this._state;
  set state(SubscriptionState? state) => _$this._state = state;

  SubscriptionSource? _source_;
  SubscriptionSource? get source_ => _$this._source_;
  set source_(SubscriptionSource? source_) => _$this._source_ = source_;

  SubscriptionPlan? _plan;
  SubscriptionPlan? get plan => _$this._plan;
  set plan(SubscriptionPlan? plan) => _$this._plan = plan;

  DateTime? _endsAt;
  DateTime? get endsAt => _$this._endsAt;
  set endsAt(DateTime? endsAt) => _$this._endsAt = endsAt;

  bool? _autoRenew;
  bool? get autoRenew => _$this._autoRenew;
  set autoRenew(bool? autoRenew) => _$this._autoRenew = autoRenew;

  bool? _trialAvailable;
  bool? get trialAvailable => _$this._trialAvailable;
  set trialAvailable(bool? trialAvailable) => _$this._trialAvailable = trialAvailable;

  SubscriptionEntitlementTrialDaysEnum? _trialDays;
  SubscriptionEntitlementTrialDaysEnum? get trialDays => _$this._trialDays;
  set trialDays(SubscriptionEntitlementTrialDaysEnum? trialDays) => _$this._trialDays = trialDays;

  SubscriptionLimitsBuilder? _limits;
  SubscriptionLimitsBuilder get limits => _$this._limits ??= SubscriptionLimitsBuilder();
  set limits(SubscriptionLimitsBuilder? limits) => _$this._limits = limits;

  SubscriptionLimitsBuilder? _premiumLimits;
  SubscriptionLimitsBuilder get premiumLimits => _$this._premiumLimits ??= SubscriptionLimitsBuilder();
  set premiumLimits(SubscriptionLimitsBuilder? premiumLimits) => _$this._premiumLimits = premiumLimits;

  ListBuilder<PremiumFeature>? _lockedFeatures;
  ListBuilder<PremiumFeature> get lockedFeatures => _$this._lockedFeatures ??= ListBuilder<PremiumFeature>();
  set lockedFeatures(ListBuilder<PremiumFeature>? lockedFeatures) => _$this._lockedFeatures = lockedFeatures;

  ListBuilder<PremiumFeature>? _premiumFeatures;
  ListBuilder<PremiumFeature> get premiumFeatures => _$this._premiumFeatures ??= ListBuilder<PremiumFeature>();
  set premiumFeatures(ListBuilder<PremiumFeature>? premiumFeatures) => _$this._premiumFeatures = premiumFeatures;

  String? _storeAccountToken;
  String? get storeAccountToken => _$this._storeAccountToken;
  set storeAccountToken(String? storeAccountToken) => _$this._storeAccountToken = storeAccountToken;

  StoreProductsBuilder? _storeProducts;
  StoreProductsBuilder get storeProducts => _$this._storeProducts ??= StoreProductsBuilder();
  set storeProducts(StoreProductsBuilder? storeProducts) => _$this._storeProducts = storeProducts;

  SubscriptionEntitlementBuilder() {
    SubscriptionEntitlement._defaults(this);
  }

  SubscriptionEntitlementBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _paymentsEnabled = $v.paymentsEnabled;
      _tier = $v.tier;
      _state = $v.state;
      _source_ = $v.source_;
      _plan = $v.plan;
      _endsAt = $v.endsAt;
      _autoRenew = $v.autoRenew;
      _trialAvailable = $v.trialAvailable;
      _trialDays = $v.trialDays;
      _limits = $v.limits.toBuilder();
      _premiumLimits = $v.premiumLimits?.toBuilder();
      _lockedFeatures = $v.lockedFeatures.toBuilder();
      _premiumFeatures = $v.premiumFeatures.toBuilder();
      _storeAccountToken = $v.storeAccountToken;
      _storeProducts = $v.storeProducts.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(SubscriptionEntitlement other) {
    _$v = other as _$SubscriptionEntitlement;
  }

  @override
  void update(void Function(SubscriptionEntitlementBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  SubscriptionEntitlement build() => _build();

  _$SubscriptionEntitlement _build() {
    _$SubscriptionEntitlement _$result;
    try {
      _$result =
          _$v ??
          _$SubscriptionEntitlement._(
            paymentsEnabled: BuiltValueNullFieldError.checkNotNull(
              paymentsEnabled,
              r'SubscriptionEntitlement',
              'paymentsEnabled',
            ),
            tier: BuiltValueNullFieldError.checkNotNull(tier, r'SubscriptionEntitlement', 'tier'),
            state: BuiltValueNullFieldError.checkNotNull(state, r'SubscriptionEntitlement', 'state'),
            source_: source_,
            plan: plan,
            endsAt: endsAt,
            autoRenew: BuiltValueNullFieldError.checkNotNull(autoRenew, r'SubscriptionEntitlement', 'autoRenew'),
            trialAvailable: BuiltValueNullFieldError.checkNotNull(
              trialAvailable,
              r'SubscriptionEntitlement',
              'trialAvailable',
            ),
            trialDays: BuiltValueNullFieldError.checkNotNull(trialDays, r'SubscriptionEntitlement', 'trialDays'),
            limits: limits.build(),
            premiumLimits: _premiumLimits?.build(),
            lockedFeatures: lockedFeatures.build(),
            premiumFeatures: premiumFeatures.build(),
            storeAccountToken: BuiltValueNullFieldError.checkNotNull(
              storeAccountToken,
              r'SubscriptionEntitlement',
              'storeAccountToken',
            ),
            storeProducts: storeProducts.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'limits';
        limits.build();
        _$failedField = 'premiumLimits';
        _premiumLimits?.build();
        _$failedField = 'lockedFeatures';
        lockedFeatures.build();
        _$failedField = 'premiumFeatures';
        premiumFeatures.build();

        _$failedField = 'storeProducts';
        storeProducts.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'SubscriptionEntitlement', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
