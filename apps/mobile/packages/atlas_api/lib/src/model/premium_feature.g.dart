// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'premium_feature.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const PremiumFeature _$colorProfile = const PremiumFeature._('colorProfile');
const PremiumFeature _$wardrobeInsights = const PremiumFeature._('wardrobeInsights');
const PremiumFeature _$unlimitedWardrobe = const PremiumFeature._('unlimitedWardrobe');
const PremiumFeature _$calendar = const PremiumFeature._('calendar');
const PremiumFeature _$buyingAdvisor = const PremiumFeature._('buyingAdvisor');
const PremiumFeature _$unknownDefaultOpenApi = const PremiumFeature._('unknownDefaultOpenApi');

PremiumFeature _$valueOf(String name) {
  switch (name) {
    case 'colorProfile':
      return _$colorProfile;
    case 'wardrobeInsights':
      return _$wardrobeInsights;
    case 'unlimitedWardrobe':
      return _$unlimitedWardrobe;
    case 'calendar':
      return _$calendar;
    case 'buyingAdvisor':
      return _$buyingAdvisor;
    case 'unknownDefaultOpenApi':
      return _$unknownDefaultOpenApi;
    default:
      return _$unknownDefaultOpenApi;
  }
}

final BuiltSet<PremiumFeature> _$values = BuiltSet<PremiumFeature>(const <PremiumFeature>[
  _$colorProfile,
  _$wardrobeInsights,
  _$unlimitedWardrobe,
  _$calendar,
  _$buyingAdvisor,
  _$unknownDefaultOpenApi,
]);

class _$PremiumFeatureMeta {
  const _$PremiumFeatureMeta();
  PremiumFeature get colorProfile => _$colorProfile;
  PremiumFeature get wardrobeInsights => _$wardrobeInsights;
  PremiumFeature get unlimitedWardrobe => _$unlimitedWardrobe;
  PremiumFeature get calendar => _$calendar;
  PremiumFeature get buyingAdvisor => _$buyingAdvisor;
  PremiumFeature get unknownDefaultOpenApi => _$unknownDefaultOpenApi;
  PremiumFeature valueOf(String name) => _$valueOf(name);
  BuiltSet<PremiumFeature> get values => _$values;
}

abstract class _$PremiumFeatureMixin {
  // ignore: non_constant_identifier_names
  _$PremiumFeatureMeta get PremiumFeature => const _$PremiumFeatureMeta();
}

Serializer<PremiumFeature> _$premiumFeatureSerializer = _$PremiumFeatureSerializer();

class _$PremiumFeatureSerializer implements PrimitiveSerializer<PremiumFeature> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'colorProfile': 'colorProfile',
    'wardrobeInsights': 'wardrobeInsights',
    'unlimitedWardrobe': 'unlimitedWardrobe',
    'calendar': 'calendar',
    'buyingAdvisor': 'buyingAdvisor',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'colorProfile': 'colorProfile',
    'wardrobeInsights': 'wardrobeInsights',
    'unlimitedWardrobe': 'unlimitedWardrobe',
    'calendar': 'calendar',
    'buyingAdvisor': 'buyingAdvisor',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[PremiumFeature];
  @override
  final String wireName = 'PremiumFeature';

  @override
  Object serialize(Serializers serializers, PremiumFeature object, {FullType specifiedType = FullType.unspecified}) =>
      _toWire[object.name] ?? object.name;

  @override
  PremiumFeature deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PremiumFeature.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
