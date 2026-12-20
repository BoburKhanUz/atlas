//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/size_passport.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'size_passport_response.g.dart';

/// SizePassportResponse
///
/// Properties:
/// * [passport]
@BuiltValue()
abstract class SizePassportResponse implements Built<SizePassportResponse, SizePassportResponseBuilder> {
  @BuiltValueField(wireName: r'passport')
  SizePassport? get passport;

  SizePassportResponse._();

  factory SizePassportResponse([void updates(SizePassportResponseBuilder b)]) = _$SizePassportResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(SizePassportResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<SizePassportResponse> get serializer => _$SizePassportResponseSerializer();
}

class _$SizePassportResponseSerializer implements PrimitiveSerializer<SizePassportResponse> {
  @override
  final Iterable<Type> types = const [SizePassportResponse, _$SizePassportResponse];

  @override
  final String wireName = r'SizePassportResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    SizePassportResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'passport';
    yield object.passport == null
        ? null
        : serializers.serialize(object.passport, specifiedType: const FullType.nullable(SizePassport));
  }

  @override
  Object serialize(
    Serializers serializers,
    SizePassportResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required SizePassportResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'passport':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(SizePassport)) as SizePassport?;
          if (valueDes == null) continue;
          result.passport.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  SizePassportResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = SizePassportResponseBuilder();
    final serializedList = (serialized as Iterable<Object?>).toList();
    final unhandled = <Object?>[];
    _deserializeProperties(
      serializers,
      serialized,
      specifiedType: specifiedType,
      serializedList: serializedList,
      unhandled: unhandled,
      result: result,
    );
    return result.build();
  }
}
