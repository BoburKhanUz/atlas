// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'subscription_state.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const SubscriptionState _$none = const SubscriptionState._('none');
const SubscriptionState _$trial = const SubscriptionState._('trial');
const SubscriptionState _$active = const SubscriptionState._('active');
const SubscriptionState _$expired = const SubscriptionState._('expired');
const SubscriptionState _$refunded = const SubscriptionState._('refunded');
const SubscriptionState _$unknownDefaultOpenApi = const SubscriptionState._('unknownDefaultOpenApi');

SubscriptionState _$valueOf(String name) {
  switch (name) {
    case 'none':
      return _$none;
    case 'trial':
      return _$trial;
    case 'active':
      return _$active;
    case 'expired':
      return _$expired;
    case 'refunded':
      return _$refunded;
    case 'unknownDefaultOpenApi':
      return _$unknownDefaultOpenApi;
    default:
      return _$unknownDefaultOpenApi;
  }
}

final BuiltSet<SubscriptionState> _$values = BuiltSet<SubscriptionState>(const <SubscriptionState>[
  _$none,
  _$trial,
  _$active,
  _$expired,
  _$refunded,
  _$unknownDefaultOpenApi,
]);

class _$SubscriptionStateMeta {
  const _$SubscriptionStateMeta();
  SubscriptionState get none => _$none;
  SubscriptionState get trial => _$trial;
  SubscriptionState get active => _$active;
  SubscriptionState get expired => _$expired;
  SubscriptionState get refunded => _$refunded;
  SubscriptionState get unknownDefaultOpenApi => _$unknownDefaultOpenApi;
  SubscriptionState valueOf(String name) => _$valueOf(name);
  BuiltSet<SubscriptionState> get values => _$values;
}

abstract class _$SubscriptionStateMixin {
  // ignore: non_constant_identifier_names
  _$SubscriptionStateMeta get SubscriptionState => const _$SubscriptionStateMeta();
}

Serializer<SubscriptionState> _$subscriptionStateSerializer = _$SubscriptionStateSerializer();

class _$SubscriptionStateSerializer implements PrimitiveSerializer<SubscriptionState> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'none': 'none',
    'trial': 'trial',
    'active': 'active',
    'expired': 'expired',
    'refunded': 'refunded',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'none': 'none',
    'trial': 'trial',
    'active': 'active',
    'expired': 'expired',
    'refunded': 'refunded',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[SubscriptionState];
  @override
  final String wireName = 'SubscriptionState';

  @override
  Object serialize(
    Serializers serializers,
    SubscriptionState object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  SubscriptionState deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => SubscriptionState.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
