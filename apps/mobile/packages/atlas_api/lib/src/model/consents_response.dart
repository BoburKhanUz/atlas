//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/consent.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'consents_response.g.dart';

/// ConsentsResponse
///
/// Properties:
/// * [consents] - One entry for each kind, always in the same order: ai_processing, cross_border
@BuiltValue()
abstract class ConsentsResponse implements Built<ConsentsResponse, ConsentsResponseBuilder> {
  /// One entry for each kind, always in the same order: ai_processing, cross_border
  @BuiltValueField(wireName: r'consents')
  BuiltList<Consent> get consents;

  ConsentsResponse._();

  factory ConsentsResponse([void updates(ConsentsResponseBuilder b)]) = _$ConsentsResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(ConsentsResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<ConsentsResponse> get serializer => _$ConsentsResponseSerializer();
}

class _$ConsentsResponseSerializer implements PrimitiveSerializer<ConsentsResponse> {
  @override
  final Iterable<Type> types = const [ConsentsResponse, _$ConsentsResponse];

  @override
  final String wireName = r'ConsentsResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    ConsentsResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'consents';
    yield serializers.serialize(object.consents, specifiedType: const FullType(BuiltList, [FullType(Consent)]));
  }

  @override
  Object serialize(Serializers serializers, ConsentsResponse object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required ConsentsResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'consents':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(Consent)]),
          ) as BuiltList<Consent>;
          result.consents.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  ConsentsResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = ConsentsResponseBuilder();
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
