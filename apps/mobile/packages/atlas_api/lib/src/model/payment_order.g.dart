// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'payment_order.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const PaymentOrderPlanEnum _$paymentOrderPlanEnum_monthly = const PaymentOrderPlanEnum._('monthly');
const PaymentOrderPlanEnum _$paymentOrderPlanEnum_yearly = const PaymentOrderPlanEnum._('yearly');
const PaymentOrderPlanEnum _$paymentOrderPlanEnum_unknownDefaultOpenApi = const PaymentOrderPlanEnum._(
  'unknownDefaultOpenApi',
);

PaymentOrderPlanEnum _$paymentOrderPlanEnumValueOf(String name) {
  switch (name) {
    case 'monthly':
      return _$paymentOrderPlanEnum_monthly;
    case 'yearly':
      return _$paymentOrderPlanEnum_yearly;
    case 'unknownDefaultOpenApi':
      return _$paymentOrderPlanEnum_unknownDefaultOpenApi;
    default:
      return _$paymentOrderPlanEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<PaymentOrderPlanEnum> _$paymentOrderPlanEnumValues = BuiltSet<PaymentOrderPlanEnum>(
  const <PaymentOrderPlanEnum>[
    _$paymentOrderPlanEnum_monthly,
    _$paymentOrderPlanEnum_yearly,
    _$paymentOrderPlanEnum_unknownDefaultOpenApi,
  ],
);

const PaymentOrderProviderEnum _$paymentOrderProviderEnum_click = const PaymentOrderProviderEnum._('click');
const PaymentOrderProviderEnum _$paymentOrderProviderEnum_payme = const PaymentOrderProviderEnum._('payme');
const PaymentOrderProviderEnum _$paymentOrderProviderEnum_unknownDefaultOpenApi = const PaymentOrderProviderEnum._(
  'unknownDefaultOpenApi',
);

PaymentOrderProviderEnum _$paymentOrderProviderEnumValueOf(String name) {
  switch (name) {
    case 'click':
      return _$paymentOrderProviderEnum_click;
    case 'payme':
      return _$paymentOrderProviderEnum_payme;
    case 'unknownDefaultOpenApi':
      return _$paymentOrderProviderEnum_unknownDefaultOpenApi;
    default:
      return _$paymentOrderProviderEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<PaymentOrderProviderEnum> _$paymentOrderProviderEnumValues = BuiltSet<PaymentOrderProviderEnum>(
  const <PaymentOrderProviderEnum>[
    _$paymentOrderProviderEnum_click,
    _$paymentOrderProviderEnum_payme,
    _$paymentOrderProviderEnum_unknownDefaultOpenApi,
  ],
);

const PaymentOrderStateEnum _$paymentOrderStateEnum_pending = const PaymentOrderStateEnum._('pending');
const PaymentOrderStateEnum _$paymentOrderStateEnum_paid = const PaymentOrderStateEnum._('paid');
const PaymentOrderStateEnum _$paymentOrderStateEnum_cancelled = const PaymentOrderStateEnum._('cancelled');
const PaymentOrderStateEnum _$paymentOrderStateEnum_expired = const PaymentOrderStateEnum._('expired');
const PaymentOrderStateEnum _$paymentOrderStateEnum_unknownDefaultOpenApi = const PaymentOrderStateEnum._(
  'unknownDefaultOpenApi',
);

PaymentOrderStateEnum _$paymentOrderStateEnumValueOf(String name) {
  switch (name) {
    case 'pending':
      return _$paymentOrderStateEnum_pending;
    case 'paid':
      return _$paymentOrderStateEnum_paid;
    case 'cancelled':
      return _$paymentOrderStateEnum_cancelled;
    case 'expired':
      return _$paymentOrderStateEnum_expired;
    case 'unknownDefaultOpenApi':
      return _$paymentOrderStateEnum_unknownDefaultOpenApi;
    default:
      return _$paymentOrderStateEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<PaymentOrderStateEnum> _$paymentOrderStateEnumValues = BuiltSet<PaymentOrderStateEnum>(
  const <PaymentOrderStateEnum>[
    _$paymentOrderStateEnum_pending,
    _$paymentOrderStateEnum_paid,
    _$paymentOrderStateEnum_cancelled,
    _$paymentOrderStateEnum_expired,
    _$paymentOrderStateEnum_unknownDefaultOpenApi,
  ],
);

Serializer<PaymentOrderPlanEnum> _$paymentOrderPlanEnumSerializer = _$PaymentOrderPlanEnumSerializer();
Serializer<PaymentOrderProviderEnum> _$paymentOrderProviderEnumSerializer = _$PaymentOrderProviderEnumSerializer();
Serializer<PaymentOrderStateEnum> _$paymentOrderStateEnumSerializer = _$PaymentOrderStateEnumSerializer();

class _$PaymentOrderPlanEnumSerializer implements PrimitiveSerializer<PaymentOrderPlanEnum> {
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
  final Iterable<Type> types = const <Type>[PaymentOrderPlanEnum];
  @override
  final String wireName = 'PaymentOrderPlanEnum';

  @override
  Object serialize(
    Serializers serializers,
    PaymentOrderPlanEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  PaymentOrderPlanEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PaymentOrderPlanEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$PaymentOrderProviderEnumSerializer implements PrimitiveSerializer<PaymentOrderProviderEnum> {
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
  final Iterable<Type> types = const <Type>[PaymentOrderProviderEnum];
  @override
  final String wireName = 'PaymentOrderProviderEnum';

  @override
  Object serialize(
    Serializers serializers,
    PaymentOrderProviderEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  PaymentOrderProviderEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PaymentOrderProviderEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$PaymentOrderStateEnumSerializer implements PrimitiveSerializer<PaymentOrderStateEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'pending': 'pending',
    'paid': 'paid',
    'cancelled': 'cancelled',
    'expired': 'expired',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'pending': 'pending',
    'paid': 'paid',
    'cancelled': 'cancelled',
    'expired': 'expired',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[PaymentOrderStateEnum];
  @override
  final String wireName = 'PaymentOrderStateEnum';

  @override
  Object serialize(
    Serializers serializers,
    PaymentOrderStateEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  PaymentOrderStateEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PaymentOrderStateEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$PaymentOrder extends PaymentOrder {
  @override
  final String id;
  @override
  final PaymentOrderPlanEnum plan;
  @override
  final PaymentOrderProviderEnum provider;
  @override
  final int amountTiyin;
  @override
  final PaymentOrderStateEnum state;
  @override
  final DateTime createdAt;
  @override
  final DateTime? paidAt;
  @override
  final DateTime? premiumEndsAt;

  factory _$PaymentOrder([void Function(PaymentOrderBuilder)? updates]) =>
      (PaymentOrderBuilder()..update(updates))._build();

  _$PaymentOrder._({
    required this.id,
    required this.plan,
    required this.provider,
    required this.amountTiyin,
    required this.state,
    required this.createdAt,
    this.paidAt,
    this.premiumEndsAt,
  }) : super._();
  @override
  PaymentOrder rebuild(void Function(PaymentOrderBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  PaymentOrderBuilder toBuilder() => PaymentOrderBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PaymentOrder &&
        id == other.id &&
        plan == other.plan &&
        provider == other.provider &&
        amountTiyin == other.amountTiyin &&
        state == other.state &&
        createdAt == other.createdAt &&
        paidAt == other.paidAt &&
        premiumEndsAt == other.premiumEndsAt;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, id.hashCode);
    _$hash = $jc(_$hash, plan.hashCode);
    _$hash = $jc(_$hash, provider.hashCode);
    _$hash = $jc(_$hash, amountTiyin.hashCode);
    _$hash = $jc(_$hash, state.hashCode);
    _$hash = $jc(_$hash, createdAt.hashCode);
    _$hash = $jc(_$hash, paidAt.hashCode);
    _$hash = $jc(_$hash, premiumEndsAt.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PaymentOrder')
          ..add('id', id)
          ..add('plan', plan)
          ..add('provider', provider)
          ..add('amountTiyin', amountTiyin)
          ..add('state', state)
          ..add('createdAt', createdAt)
          ..add('paidAt', paidAt)
          ..add('premiumEndsAt', premiumEndsAt))
        .toString();
  }
}

class PaymentOrderBuilder implements Builder<PaymentOrder, PaymentOrderBuilder> {
  _$PaymentOrder? _$v;

  String? _id;
  String? get id => _$this._id;
  set id(String? id) => _$this._id = id;

  PaymentOrderPlanEnum? _plan;
  PaymentOrderPlanEnum? get plan => _$this._plan;
  set plan(PaymentOrderPlanEnum? plan) => _$this._plan = plan;

  PaymentOrderProviderEnum? _provider;
  PaymentOrderProviderEnum? get provider => _$this._provider;
  set provider(PaymentOrderProviderEnum? provider) => _$this._provider = provider;

  int? _amountTiyin;
  int? get amountTiyin => _$this._amountTiyin;
  set amountTiyin(int? amountTiyin) => _$this._amountTiyin = amountTiyin;

  PaymentOrderStateEnum? _state;
  PaymentOrderStateEnum? get state => _$this._state;
  set state(PaymentOrderStateEnum? state) => _$this._state = state;

  DateTime? _createdAt;
  DateTime? get createdAt => _$this._createdAt;
  set createdAt(DateTime? createdAt) => _$this._createdAt = createdAt;

  DateTime? _paidAt;
  DateTime? get paidAt => _$this._paidAt;
  set paidAt(DateTime? paidAt) => _$this._paidAt = paidAt;

  DateTime? _premiumEndsAt;
  DateTime? get premiumEndsAt => _$this._premiumEndsAt;
  set premiumEndsAt(DateTime? premiumEndsAt) => _$this._premiumEndsAt = premiumEndsAt;

  PaymentOrderBuilder() {
    PaymentOrder._defaults(this);
  }

  PaymentOrderBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _id = $v.id;
      _plan = $v.plan;
      _provider = $v.provider;
      _amountTiyin = $v.amountTiyin;
      _state = $v.state;
      _createdAt = $v.createdAt;
      _paidAt = $v.paidAt;
      _premiumEndsAt = $v.premiumEndsAt;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PaymentOrder other) {
    _$v = other as _$PaymentOrder;
  }

  @override
  void update(void Function(PaymentOrderBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PaymentOrder build() => _build();

  _$PaymentOrder _build() {
    final _$result =
        _$v ??
        _$PaymentOrder._(
          id: BuiltValueNullFieldError.checkNotNull(id, r'PaymentOrder', 'id'),
          plan: BuiltValueNullFieldError.checkNotNull(plan, r'PaymentOrder', 'plan'),
          provider: BuiltValueNullFieldError.checkNotNull(provider, r'PaymentOrder', 'provider'),
          amountTiyin: BuiltValueNullFieldError.checkNotNull(amountTiyin, r'PaymentOrder', 'amountTiyin'),
          state: BuiltValueNullFieldError.checkNotNull(state, r'PaymentOrder', 'state'),
          createdAt: BuiltValueNullFieldError.checkNotNull(createdAt, r'PaymentOrder', 'createdAt'),
          paidAt: paidAt,
          premiumEndsAt: premiumEndsAt,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
