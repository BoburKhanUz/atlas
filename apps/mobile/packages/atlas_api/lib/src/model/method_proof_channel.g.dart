// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'method_proof_channel.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const MethodProofChannel _$phone = const MethodProofChannel._('phone');
const MethodProofChannel _$email = const MethodProofChannel._('email');
const MethodProofChannel _$unknownDefaultOpenApi = const MethodProofChannel._('unknownDefaultOpenApi');

MethodProofChannel _$valueOf(String name) {
  switch (name) {
    case 'phone':
      return _$phone;
    case 'email':
      return _$email;
    case 'unknownDefaultOpenApi':
      return _$unknownDefaultOpenApi;
    default:
      return _$unknownDefaultOpenApi;
  }
}

final BuiltSet<MethodProofChannel> _$values = BuiltSet<MethodProofChannel>(const <MethodProofChannel>[
  _$phone,
  _$email,
  _$unknownDefaultOpenApi,
]);

class _$MethodProofChannelMeta {
  const _$MethodProofChannelMeta();
  MethodProofChannel get phone => _$phone;
  MethodProofChannel get email => _$email;
  MethodProofChannel get unknownDefaultOpenApi => _$unknownDefaultOpenApi;
  MethodProofChannel valueOf(String name) => _$valueOf(name);
  BuiltSet<MethodProofChannel> get values => _$values;
}

abstract class _$MethodProofChannelMixin {
  // ignore: non_constant_identifier_names
  _$MethodProofChannelMeta get MethodProofChannel => const _$MethodProofChannelMeta();
}

Serializer<MethodProofChannel> _$methodProofChannelSerializer = _$MethodProofChannelSerializer();

class _$MethodProofChannelSerializer implements PrimitiveSerializer<MethodProofChannel> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'phone': 'phone',
    'email': 'email',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'phone': 'phone',
    'email': 'email',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[MethodProofChannel];
  @override
  final String wireName = 'MethodProofChannel';

  @override
  Object serialize(
    Serializers serializers,
    MethodProofChannel object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  MethodProofChannel deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => MethodProofChannel.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
