// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'entitlement_source.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const EntitlementSource _$trial = const EntitlementSource._('trial');
const EntitlementSource _$website = const EntitlementSource._('website');
const EntitlementSource _$googlePlay = const EntitlementSource._('googlePlay');
const EntitlementSource _$appStore = const EntitlementSource._('appStore');
const EntitlementSource _$unknownDefaultOpenApi = const EntitlementSource._('unknownDefaultOpenApi');

EntitlementSource _$valueOf(String name) {
  switch (name) {
    case 'trial':
      return _$trial;
    case 'website':
      return _$website;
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

final BuiltSet<EntitlementSource> _$values = BuiltSet<EntitlementSource>(const <EntitlementSource>[
  _$trial,
  _$website,
  _$googlePlay,
  _$appStore,
  _$unknownDefaultOpenApi,
]);

class _$EntitlementSourceMeta {
  const _$EntitlementSourceMeta();
  EntitlementSource get trial => _$trial;
  EntitlementSource get website => _$website;
  EntitlementSource get googlePlay => _$googlePlay;
  EntitlementSource get appStore => _$appStore;
  EntitlementSource get unknownDefaultOpenApi => _$unknownDefaultOpenApi;
  EntitlementSource valueOf(String name) => _$valueOf(name);
  BuiltSet<EntitlementSource> get values => _$values;
}

abstract class _$EntitlementSourceMixin {
  // ignore: non_constant_identifier_names
  _$EntitlementSourceMeta get EntitlementSource => const _$EntitlementSourceMeta();
}

Serializer<EntitlementSource> _$entitlementSourceSerializer = _$EntitlementSourceSerializer();

class _$EntitlementSourceSerializer implements PrimitiveSerializer<EntitlementSource> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'trial': 'trial',
    'website': 'website',
    'googlePlay': 'google_play',
    'appStore': 'app_store',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'trial': 'trial',
    'website': 'website',
    'google_play': 'googlePlay',
    'app_store': 'appStore',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[EntitlementSource];
  @override
  final String wireName = 'EntitlementSource';

  @override
  Object serialize(
    Serializers serializers,
    EntitlementSource object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  EntitlementSource deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => EntitlementSource.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
