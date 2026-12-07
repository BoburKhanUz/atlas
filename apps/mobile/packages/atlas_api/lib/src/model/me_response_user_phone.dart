//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/model_null.dart';

import 'dart:core';

import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';
import 'package:one_of/any_of.dart';

part 'me_response_user_phone.g.dart';

/// The linked phone number, +998 and 9 digits; null when none. Shown in full to its owner.
@BuiltValue()
abstract class MeResponseUserPhone implements Built<MeResponseUserPhone, MeResponseUserPhoneBuilder> {
  /// Any Of [ModelNull], [String]
  AnyOf get anyOf;

  MeResponseUserPhone._();

  factory MeResponseUserPhone([void updates(MeResponseUserPhoneBuilder b)]) = _$MeResponseUserPhone;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(MeResponseUserPhoneBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<MeResponseUserPhone> get serializer => _$MeResponseUserPhoneSerializer();
}

class _$MeResponseUserPhoneSerializer implements PrimitiveSerializer<MeResponseUserPhone> {
  @override
  final Iterable<Type> types = const [MeResponseUserPhone, _$MeResponseUserPhone];

  @override
  final String wireName = r'MeResponseUserPhone';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    MeResponseUserPhone object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {}

  @override
  Object serialize(
    Serializers serializers,
    MeResponseUserPhone object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final anyOf = object.anyOf;
    return serializers.serialize(
      anyOf,
      specifiedType: FullType(AnyOf, anyOf.valueTypes.map((type) => FullType(type)).toList()),
    )!;
  }

  @override
  MeResponseUserPhone deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = MeResponseUserPhoneBuilder();
    Object? anyOfDataSrc;
    final targetType = const FullType(AnyOf, [FullType(String), FullType(ModelNull)]);
    anyOfDataSrc = serialized;
    result.anyOf = serializers.deserialize(anyOfDataSrc, specifiedType: targetType) as AnyOf;
    return result.build();
  }
}
