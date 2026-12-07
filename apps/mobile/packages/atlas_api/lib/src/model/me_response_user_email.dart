//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/model_null.dart';

import 'dart:core';

import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';
import 'package:one_of/any_of.dart';

part 'me_response_user_email.g.dart';

/// null for an account made by phone sign-in (B9), which has no e-mail
@BuiltValue()
abstract class MeResponseUserEmail implements Built<MeResponseUserEmail, MeResponseUserEmailBuilder> {
  /// Any Of [ModelNull], [String]
  AnyOf get anyOf;

  MeResponseUserEmail._();

  factory MeResponseUserEmail([void updates(MeResponseUserEmailBuilder b)]) = _$MeResponseUserEmail;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(MeResponseUserEmailBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<MeResponseUserEmail> get serializer => _$MeResponseUserEmailSerializer();
}

class _$MeResponseUserEmailSerializer implements PrimitiveSerializer<MeResponseUserEmail> {
  @override
  final Iterable<Type> types = const [MeResponseUserEmail, _$MeResponseUserEmail];

  @override
  final String wireName = r'MeResponseUserEmail';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    MeResponseUserEmail object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {}

  @override
  Object serialize(
    Serializers serializers,
    MeResponseUserEmail object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final anyOf = object.anyOf;
    return serializers.serialize(
      anyOf,
      specifiedType: FullType(AnyOf, anyOf.valueTypes.map((type) => FullType(type)).toList()),
    )!;
  }

  @override
  MeResponseUserEmail deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = MeResponseUserEmailBuilder();
    Object? anyOfDataSrc;
    final targetType = const FullType(AnyOf, [FullType(String), FullType(ModelNull)]);
    anyOfDataSrc = serialized;
    result.anyOf = serializers.deserialize(anyOfDataSrc, specifiedType: targetType) as AnyOf;
    return result.build();
  }
}
