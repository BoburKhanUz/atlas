// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'wardrobe_stats_kind.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const WardrobeStatsKind _$top = const WardrobeStatsKind._('top');
const WardrobeStatsKind _$bottom = const WardrobeStatsKind._('bottom');
const WardrobeStatsKind _$shoes = const WardrobeStatsKind._('shoes');
const WardrobeStatsKind _$outerwear = const WardrobeStatsKind._('outerwear');
const WardrobeStatsKind _$unknownDefaultOpenApi = const WardrobeStatsKind._('unknownDefaultOpenApi');

WardrobeStatsKind _$valueOf(String name) {
  switch (name) {
    case 'top':
      return _$top;
    case 'bottom':
      return _$bottom;
    case 'shoes':
      return _$shoes;
    case 'outerwear':
      return _$outerwear;
    case 'unknownDefaultOpenApi':
      return _$unknownDefaultOpenApi;
    default:
      return _$unknownDefaultOpenApi;
  }
}

final BuiltSet<WardrobeStatsKind> _$values = BuiltSet<WardrobeStatsKind>(const <WardrobeStatsKind>[
  _$top,
  _$bottom,
  _$shoes,
  _$outerwear,
  _$unknownDefaultOpenApi,
]);

class _$WardrobeStatsKindMeta {
  const _$WardrobeStatsKindMeta();
  WardrobeStatsKind get top => _$top;
  WardrobeStatsKind get bottom => _$bottom;
  WardrobeStatsKind get shoes => _$shoes;
  WardrobeStatsKind get outerwear => _$outerwear;
  WardrobeStatsKind get unknownDefaultOpenApi => _$unknownDefaultOpenApi;
  WardrobeStatsKind valueOf(String name) => _$valueOf(name);
  BuiltSet<WardrobeStatsKind> get values => _$values;
}

abstract class _$WardrobeStatsKindMixin {
  // ignore: non_constant_identifier_names
  _$WardrobeStatsKindMeta get WardrobeStatsKind => const _$WardrobeStatsKindMeta();
}

Serializer<WardrobeStatsKind> _$wardrobeStatsKindSerializer = _$WardrobeStatsKindSerializer();

class _$WardrobeStatsKindSerializer implements PrimitiveSerializer<WardrobeStatsKind> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'top': 'top',
    'bottom': 'bottom',
    'shoes': 'shoes',
    'outerwear': 'outerwear',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'top': 'top',
    'bottom': 'bottom',
    'shoes': 'shoes',
    'outerwear': 'outerwear',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[WardrobeStatsKind];
  @override
  final String wireName = 'WardrobeStatsKind';

  @override
  Object serialize(
    Serializers serializers,
    WardrobeStatsKind object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  WardrobeStatsKind deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => WardrobeStatsKind.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
