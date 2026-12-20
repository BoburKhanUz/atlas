//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/size_person.dart';
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'size_people_response.g.dart';

/// SizePeopleResponse
///
/// Properties:
/// * [people]
@BuiltValue()
abstract class SizePeopleResponse implements Built<SizePeopleResponse, SizePeopleResponseBuilder> {
  @BuiltValueField(wireName: r'people')
  BuiltList<SizePerson> get people;

  SizePeopleResponse._();

  factory SizePeopleResponse([void updates(SizePeopleResponseBuilder b)]) = _$SizePeopleResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(SizePeopleResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<SizePeopleResponse> get serializer => _$SizePeopleResponseSerializer();
}

class _$SizePeopleResponseSerializer implements PrimitiveSerializer<SizePeopleResponse> {
  @override
  final Iterable<Type> types = const [SizePeopleResponse, _$SizePeopleResponse];

  @override
  final String wireName = r'SizePeopleResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    SizePeopleResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'people';
    yield serializers.serialize(object.people, specifiedType: const FullType(BuiltList, [FullType(SizePerson)]));
  }

  @override
  Object serialize(
    Serializers serializers,
    SizePeopleResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required SizePeopleResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'people':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(SizePerson)]),
          ) as BuiltList<SizePerson>;
          result.people.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  SizePeopleResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = SizePeopleResponseBuilder();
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
