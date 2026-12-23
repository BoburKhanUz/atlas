// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'checkout_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const CheckoutRequestPlanEnum _$checkoutRequestPlanEnum_monthly = const CheckoutRequestPlanEnum._('monthly');
const CheckoutRequestPlanEnum _$checkoutRequestPlanEnum_yearly = const CheckoutRequestPlanEnum._('yearly');
const CheckoutRequestPlanEnum _$checkoutRequestPlanEnum_unknownDefaultOpenApi = const CheckoutRequestPlanEnum._(
  'unknownDefaultOpenApi',
);

CheckoutRequestPlanEnum _$checkoutRequestPlanEnumValueOf(String name) {
  switch (name) {
    case 'monthly':
      return _$checkoutRequestPlanEnum_monthly;
    case 'yearly':
      return _$checkoutRequestPlanEnum_yearly;
    case 'unknownDefaultOpenApi':
      return _$checkoutRequestPlanEnum_unknownDefaultOpenApi;
    default:
      return _$checkoutRequestPlanEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<CheckoutRequestPlanEnum> _$checkoutRequestPlanEnumValues = BuiltSet<CheckoutRequestPlanEnum>(
  const <CheckoutRequestPlanEnum>[
    _$checkoutRequestPlanEnum_monthly,
    _$checkoutRequestPlanEnum_yearly,
    _$checkoutRequestPlanEnum_unknownDefaultOpenApi,
  ],
);

const CheckoutRequestProviderEnum _$checkoutRequestProviderEnum_click = const CheckoutRequestProviderEnum._('click');
const CheckoutRequestProviderEnum _$checkoutRequestProviderEnum_payme = const CheckoutRequestProviderEnum._('payme');
const CheckoutRequestProviderEnum _$checkoutRequestProviderEnum_unknownDefaultOpenApi =
    const CheckoutRequestProviderEnum._('unknownDefaultOpenApi');

CheckoutRequestProviderEnum _$checkoutRequestProviderEnumValueOf(String name) {
  switch (name) {
    case 'click':
      return _$checkoutRequestProviderEnum_click;
    case 'payme':
      return _$checkoutRequestProviderEnum_payme;
    case 'unknownDefaultOpenApi':
      return _$checkoutRequestProviderEnum_unknownDefaultOpenApi;
    default:
      return _$checkoutRequestProviderEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<CheckoutRequestProviderEnum> _$checkoutRequestProviderEnumValues = BuiltSet<CheckoutRequestProviderEnum>(
  const <CheckoutRequestProviderEnum>[
    _$checkoutRequestProviderEnum_click,
    _$checkoutRequestProviderEnum_payme,
    _$checkoutRequestProviderEnum_unknownDefaultOpenApi,
  ],
);

Serializer<CheckoutRequestPlanEnum> _$checkoutRequestPlanEnumSerializer = _$CheckoutRequestPlanEnumSerializer();
Serializer<CheckoutRequestProviderEnum> _$checkoutRequestProviderEnumSerializer =
    _$CheckoutRequestProviderEnumSerializer();

class _$CheckoutRequestPlanEnumSerializer implements PrimitiveSerializer<CheckoutRequestPlanEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'monthly': 'monthly',
    'yearly': 'yearly',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'monthly': 'monthly',
    'yearly': 'yearly',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[CheckoutRequestPlanEnum];
  @override
  final String wireName = 'CheckoutRequestPlanEnum';

  @override
  Object serialize(
    Serializers serializers,
    CheckoutRequestPlanEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  CheckoutRequestPlanEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => CheckoutRequestPlanEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$CheckoutRequestProviderEnumSerializer implements PrimitiveSerializer<CheckoutRequestProviderEnum> {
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
  final Iterable<Type> types = const <Type>[CheckoutRequestProviderEnum];
  @override
  final String wireName = 'CheckoutRequestProviderEnum';

  @override
  Object serialize(
    Serializers serializers,
    CheckoutRequestProviderEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  CheckoutRequestProviderEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => CheckoutRequestProviderEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$CheckoutRequest extends CheckoutRequest {
  @override
  final CheckoutRequestPlanEnum plan;
  @override
  final CheckoutRequestProviderEnum provider;

  factory _$CheckoutRequest([void Function(CheckoutRequestBuilder)? updates]) =>
      (CheckoutRequestBuilder()..update(updates))._build();

  _$CheckoutRequest._({required this.plan, required this.provider}) : super._();
  @override
  CheckoutRequest rebuild(void Function(CheckoutRequestBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  CheckoutRequestBuilder toBuilder() => CheckoutRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is CheckoutRequest && plan == other.plan && provider == other.provider;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, plan.hashCode);
    _$hash = $jc(_$hash, provider.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'CheckoutRequest')
          ..add('plan', plan)
          ..add('provider', provider))
        .toString();
  }
}

class CheckoutRequestBuilder implements Builder<CheckoutRequest, CheckoutRequestBuilder> {
  _$CheckoutRequest? _$v;

  CheckoutRequestPlanEnum? _plan;
  CheckoutRequestPlanEnum? get plan => _$this._plan;
  set plan(CheckoutRequestPlanEnum? plan) => _$this._plan = plan;

  CheckoutRequestProviderEnum? _provider;
  CheckoutRequestProviderEnum? get provider => _$this._provider;
  set provider(CheckoutRequestProviderEnum? provider) => _$this._provider = provider;

  CheckoutRequestBuilder() {
    CheckoutRequest._defaults(this);
  }

  CheckoutRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _plan = $v.plan;
      _provider = $v.provider;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(CheckoutRequest other) {
    _$v = other as _$CheckoutRequest;
  }

  @override
  void update(void Function(CheckoutRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  CheckoutRequest build() => _build();

  _$CheckoutRequest _build() {
    final _$result =
        _$v ??
        _$CheckoutRequest._(
          plan: BuiltValueNullFieldError.checkNotNull(plan, r'CheckoutRequest', 'plan'),
          provider: BuiltValueNullFieldError.checkNotNull(provider, r'CheckoutRequest', 'provider'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
