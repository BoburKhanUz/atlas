// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'consent_kind.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const ConsentKind _$aiProcessing = const ConsentKind._('aiProcessing');
const ConsentKind _$crossBorder = const ConsentKind._('crossBorder');
const ConsentKind _$unknownDefaultOpenApi = const ConsentKind._('unknownDefaultOpenApi');

ConsentKind _$valueOf(String name) {
  switch (name) {
    case 'aiProcessing':
      return _$aiProcessing;
    case 'crossBorder':
      return _$crossBorder;
    case 'unknownDefaultOpenApi':
      return _$unknownDefaultOpenApi;
    default:
      return _$unknownDefaultOpenApi;
  }
}

final BuiltSet<ConsentKind> _$values = BuiltSet<ConsentKind>(const <ConsentKind>[
  _$aiProcessing,
  _$crossBorder,
  _$unknownDefaultOpenApi,
]);

class _$ConsentKindMeta {
  const _$ConsentKindMeta();
  ConsentKind get aiProcessing => _$aiProcessing;
  ConsentKind get crossBorder => _$crossBorder;
  ConsentKind get unknownDefaultOpenApi => _$unknownDefaultOpenApi;
  ConsentKind valueOf(String name) => _$valueOf(name);
  BuiltSet<ConsentKind> get values => _$values;
}

abstract class _$ConsentKindMixin {
  // ignore: non_constant_identifier_names
  _$ConsentKindMeta get ConsentKind => const _$ConsentKindMeta();
}

Serializer<ConsentKind> _$consentKindSerializer = _$ConsentKindSerializer();

class _$ConsentKindSerializer implements PrimitiveSerializer<ConsentKind> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'aiProcessing': 'ai_processing',
    'crossBorder': 'cross_border',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'ai_processing': 'aiProcessing',
    'cross_border': 'crossBorder',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[ConsentKind];
  @override
  final String wireName = 'ConsentKind';

  @override
  Object serialize(Serializers serializers, ConsentKind object, {FullType specifiedType = FullType.unspecified}) =>
      _toWire[object.name] ?? object.name;

  @override
  ConsentKind deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => ConsentKind.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
