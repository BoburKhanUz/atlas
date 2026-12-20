//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/size_person.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'size_person_response.g.dart';

/// SizePersonResponse
///
/// Properties:
/// * [person]
@BuiltValue()
abstract class SizePersonResponse implements Built<SizePersonResponse, SizePersonResponseBuilder> {
  @BuiltValueField(wireName: r'person')
  SizePerson get person;

  SizePersonResponse._();

  factory SizePersonResponse([void updates(SizePersonResponseBuilder b)]) = _$SizePersonResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(SizePersonResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<SizePersonResponse> get serializer => _$SizePersonResponseSerializer();
}

class _$SizePersonResponseSerializer implements PrimitiveSerializer<SizePersonResponse> {
  @override
  final Iterable<Type> types = const [SizePersonResponse, _$SizePersonResponse];

  @override
  final String wireName = r'SizePersonResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    SizePersonResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'person';
    yield serializers.serialize(object.person, specifiedType: const FullType(SizePerson));
  }

  @override
  Object serialize(
    Serializers serializers,
    SizePersonResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required SizePersonResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'person':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(SizePerson)) as SizePerson;
          result.person.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  SizePersonResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = SizePersonResponseBuilder();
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
