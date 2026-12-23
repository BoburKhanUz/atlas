// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'subscription_source.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const SubscriptionSource _$trial = const SubscriptionSource._('trial');
const SubscriptionSource _$click = const SubscriptionSource._('click');
const SubscriptionSource _$payme = const SubscriptionSource._('payme');
const SubscriptionSource _$googlePlay = const SubscriptionSource._('googlePlay');
const SubscriptionSource _$appStore = const SubscriptionSource._('appStore');
const SubscriptionSource _$unknownDefaultOpenApi = const SubscriptionSource._('unknownDefaultOpenApi');

SubscriptionSource _$valueOf(String name) {
  switch (name) {
    case 'trial':
      return _$trial;
    case 'click':
      return _$click;
    case 'payme':
      return _$payme;
    case 'googlePlay':
      return _$googlePlay;
    case 'appStore':
      return _$appStore;
    case 'unknownDefaultOpenApi':
      return _$unknownDefaultOpenApi;
    default:
      return _$unknownDefaultOpenApi;
  }
}

final BuiltSet<SubscriptionSource> _$values = BuiltSet<SubscriptionSource>(const <SubscriptionSource>[
  _$trial,
  _$click,
  _$payme,
  _$googlePlay,
  _$appStore,
  _$unknownDefaultOpenApi,
]);

class _$SubscriptionSourceMeta {
  const _$SubscriptionSourceMeta();
  SubscriptionSource get trial => _$trial;
  SubscriptionSource get click => _$click;
  SubscriptionSource get payme => _$payme;
  SubscriptionSource get googlePlay => _$googlePlay;
  SubscriptionSource get appStore => _$appStore;
  SubscriptionSource get unknownDefaultOpenApi => _$unknownDefaultOpenApi;
  SubscriptionSource valueOf(String name) => _$valueOf(name);
  BuiltSet<SubscriptionSource> get values => _$values;
}

abstract class _$SubscriptionSourceMixin {
  // ignore: non_constant_identifier_names
  _$SubscriptionSourceMeta get SubscriptionSource => const _$SubscriptionSourceMeta();
}

Serializer<SubscriptionSource> _$subscriptionSourceSerializer = _$SubscriptionSourceSerializer();

class _$SubscriptionSourceSerializer implements PrimitiveSerializer<SubscriptionSource> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'trial': 'trial',
    'click': 'click',
    'payme': 'payme',
    'googlePlay': 'google_play',
    'appStore': 'app_store',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'trial': 'trial',
    'click': 'click',
    'payme': 'payme',
    'google_play': 'googlePlay',
    'app_store': 'appStore',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[SubscriptionSource];
  @override
  final String wireName = 'SubscriptionSource';

  @override
  Object serialize(
    Serializers serializers,
    SubscriptionSource object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  SubscriptionSource deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => SubscriptionSource.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
