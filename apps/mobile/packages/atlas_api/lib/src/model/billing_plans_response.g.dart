// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'billing_plans_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const BillingPlansResponseTrialDaysEnum _$billingPlansResponseTrialDaysEnum_number7 =
    const BillingPlansResponseTrialDaysEnum._('number7');
const BillingPlansResponseTrialDaysEnum _$billingPlansResponseTrialDaysEnum_unknownDefaultOpenApi =
    const BillingPlansResponseTrialDaysEnum._('unknownDefaultOpenApi');

BillingPlansResponseTrialDaysEnum _$billingPlansResponseTrialDaysEnumValueOf(String name) {
  switch (name) {
    case 'number7':
      return _$billingPlansResponseTrialDaysEnum_number7;
    case 'unknownDefaultOpenApi':
      return _$billingPlansResponseTrialDaysEnum_unknownDefaultOpenApi;
    default:
      return _$billingPlansResponseTrialDaysEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<BillingPlansResponseTrialDaysEnum> _$billingPlansResponseTrialDaysEnumValues =
    BuiltSet<BillingPlansResponseTrialDaysEnum>(const <BillingPlansResponseTrialDaysEnum>[
      _$billingPlansResponseTrialDaysEnum_number7,
      _$billingPlansResponseTrialDaysEnum_unknownDefaultOpenApi,
    ]);

const BillingPlansResponseProvidersEnum _$billingPlansResponseProvidersEnum_click =
    const BillingPlansResponseProvidersEnum._('click');
const BillingPlansResponseProvidersEnum _$billingPlansResponseProvidersEnum_payme =
    const BillingPlansResponseProvidersEnum._('payme');
const BillingPlansResponseProvidersEnum _$billingPlansResponseProvidersEnum_unknownDefaultOpenApi =
    const BillingPlansResponseProvidersEnum._('unknownDefaultOpenApi');

BillingPlansResponseProvidersEnum _$billingPlansResponseProvidersEnumValueOf(String name) {
  switch (name) {
    case 'click':
      return _$billingPlansResponseProvidersEnum_click;
    case 'payme':
      return _$billingPlansResponseProvidersEnum_payme;
    case 'unknownDefaultOpenApi':
      return _$billingPlansResponseProvidersEnum_unknownDefaultOpenApi;
    default:
      return _$billingPlansResponseProvidersEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<BillingPlansResponseProvidersEnum> _$billingPlansResponseProvidersEnumValues =
    BuiltSet<BillingPlansResponseProvidersEnum>(const <BillingPlansResponseProvidersEnum>[
      _$billingPlansResponseProvidersEnum_click,
      _$billingPlansResponseProvidersEnum_payme,
      _$billingPlansResponseProvidersEnum_unknownDefaultOpenApi,
    ]);

Serializer<BillingPlansResponseTrialDaysEnum> _$billingPlansResponseTrialDaysEnumSerializer =
    _$BillingPlansResponseTrialDaysEnumSerializer();
Serializer<BillingPlansResponseProvidersEnum> _$billingPlansResponseProvidersEnumSerializer =
    _$BillingPlansResponseProvidersEnumSerializer();

class _$BillingPlansResponseTrialDaysEnumSerializer implements PrimitiveSerializer<BillingPlansResponseTrialDaysEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{'number7': 7, 'unknownDefaultOpenApi': 11184809};
  static const Map<Object, String> _fromWire = const <Object, String>{7: 'number7', 11184809: 'unknownDefaultOpenApi'};

  @override
  final Iterable<Type> types = const <Type>[BillingPlansResponseTrialDaysEnum];
  @override
  final String wireName = 'BillingPlansResponseTrialDaysEnum';

  @override
  Object serialize(
    Serializers serializers,
    BillingPlansResponseTrialDaysEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  BillingPlansResponseTrialDaysEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => BillingPlansResponseTrialDaysEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$BillingPlansResponseProvidersEnumSerializer implements PrimitiveSerializer<BillingPlansResponseProvidersEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'click': 'click',
    'payme': 'payme',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'click': 'click',
    'payme': 'payme',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[BillingPlansResponseProvidersEnum];
  @override
  final String wireName = 'BillingPlansResponseProvidersEnum';

  @override
  Object serialize(
    Serializers serializers,
    BillingPlansResponseProvidersEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  BillingPlansResponseProvidersEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => BillingPlansResponseProvidersEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$BillingPlansResponse extends BillingPlansResponse {
  @override
  final bool enabled;
  @override
  final int? monthlyTiyin;
  @override
  final int? yearlyTiyin;
  @override
  final BillingPlansResponseTrialDaysEnum trialDays;
  @override
  final BuiltList<PremiumFeature> premiumFeatures;
  @override
  final SubscriptionLimits? premiumLimits;
  @override
  final BuiltList<BillingPlansResponseProvidersEnum> providers;

  factory _$BillingPlansResponse([void Function(BillingPlansResponseBuilder)? updates]) =>
      (BillingPlansResponseBuilder()..update(updates))._build();

  _$BillingPlansResponse._({
    required this.enabled,
    this.monthlyTiyin,
    this.yearlyTiyin,
    required this.trialDays,
    required this.premiumFeatures,
    this.premiumLimits,
    required this.providers,
  }) : super._();
  @override
  BillingPlansResponse rebuild(void Function(BillingPlansResponseBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  BillingPlansResponseBuilder toBuilder() => BillingPlansResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is BillingPlansResponse &&
        enabled == other.enabled &&
        monthlyTiyin == other.monthlyTiyin &&
        yearlyTiyin == other.yearlyTiyin &&
        trialDays == other.trialDays &&
        premiumFeatures == other.premiumFeatures &&
        premiumLimits == other.premiumLimits &&
        providers == other.providers;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, enabled.hashCode);
    _$hash = $jc(_$hash, monthlyTiyin.hashCode);
    _$hash = $jc(_$hash, yearlyTiyin.hashCode);
    _$hash = $jc(_$hash, trialDays.hashCode);
    _$hash = $jc(_$hash, premiumFeatures.hashCode);
    _$hash = $jc(_$hash, premiumLimits.hashCode);
    _$hash = $jc(_$hash, providers.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'BillingPlansResponse')
          ..add('enabled', enabled)
          ..add('monthlyTiyin', monthlyTiyin)
          ..add('yearlyTiyin', yearlyTiyin)
          ..add('trialDays', trialDays)
          ..add('premiumFeatures', premiumFeatures)
          ..add('premiumLimits', premiumLimits)
          ..add('providers', providers))
        .toString();
  }
}

class BillingPlansResponseBuilder implements Builder<BillingPlansResponse, BillingPlansResponseBuilder> {
  _$BillingPlansResponse? _$v;

  bool? _enabled;
  bool? get enabled => _$this._enabled;
  set enabled(bool? enabled) => _$this._enabled = enabled;

  int? _monthlyTiyin;
  int? get monthlyTiyin => _$this._monthlyTiyin;
  set monthlyTiyin(int? monthlyTiyin) => _$this._monthlyTiyin = monthlyTiyin;

  int? _yearlyTiyin;
  int? get yearlyTiyin => _$this._yearlyTiyin;
  set yearlyTiyin(int? yearlyTiyin) => _$this._yearlyTiyin = yearlyTiyin;

  BillingPlansResponseTrialDaysEnum? _trialDays;
  BillingPlansResponseTrialDaysEnum? get trialDays => _$this._trialDays;
  set trialDays(BillingPlansResponseTrialDaysEnum? trialDays) => _$this._trialDays = trialDays;

  ListBuilder<PremiumFeature>? _premiumFeatures;
  ListBuilder<PremiumFeature> get premiumFeatures => _$this._premiumFeatures ??= ListBuilder<PremiumFeature>();
  set premiumFeatures(ListBuilder<PremiumFeature>? premiumFeatures) => _$this._premiumFeatures = premiumFeatures;

  SubscriptionLimitsBuilder? _premiumLimits;
  SubscriptionLimitsBuilder get premiumLimits => _$this._premiumLimits ??= SubscriptionLimitsBuilder();
  set premiumLimits(SubscriptionLimitsBuilder? premiumLimits) => _$this._premiumLimits = premiumLimits;

  ListBuilder<BillingPlansResponseProvidersEnum>? _providers;
  ListBuilder<BillingPlansResponseProvidersEnum> get providers =>
      _$this._providers ??= ListBuilder<BillingPlansResponseProvidersEnum>();
  set providers(ListBuilder<BillingPlansResponseProvidersEnum>? providers) => _$this._providers = providers;

  BillingPlansResponseBuilder() {
    BillingPlansResponse._defaults(this);
  }

  BillingPlansResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _enabled = $v.enabled;
      _monthlyTiyin = $v.monthlyTiyin;
      _yearlyTiyin = $v.yearlyTiyin;
      _trialDays = $v.trialDays;
      _premiumFeatures = $v.premiumFeatures.toBuilder();
      _premiumLimits = $v.premiumLimits?.toBuilder();
      _providers = $v.providers.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(BillingPlansResponse other) {
    _$v = other as _$BillingPlansResponse;
  }

  @override
  void update(void Function(BillingPlansResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  BillingPlansResponse build() => _build();

  _$BillingPlansResponse _build() {
    _$BillingPlansResponse _$result;
    try {
      _$result =
          _$v ??
          _$BillingPlansResponse._(
            enabled: BuiltValueNullFieldError.checkNotNull(enabled, r'BillingPlansResponse', 'enabled'),
            monthlyTiyin: monthlyTiyin,
            yearlyTiyin: yearlyTiyin,
            trialDays: BuiltValueNullFieldError.checkNotNull(trialDays, r'BillingPlansResponse', 'trialDays'),
            premiumFeatures: premiumFeatures.build(),
            premiumLimits: _premiumLimits?.build(),
            providers: providers.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'premiumFeatures';
        premiumFeatures.build();
        _$failedField = 'premiumLimits';
        _premiumLimits?.build();
        _$failedField = 'providers';
        providers.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'BillingPlansResponse', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
