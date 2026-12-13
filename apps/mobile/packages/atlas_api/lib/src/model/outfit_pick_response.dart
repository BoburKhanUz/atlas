//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/outfit_pick.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'outfit_pick_response.g.dart';

/// OutfitPickResponse
///
/// Properties:
/// * [pick]
@BuiltValue()
abstract class OutfitPickResponse implements Built<OutfitPickResponse, OutfitPickResponseBuilder> {
  @BuiltValueField(wireName: r'pick')
  OutfitPick get pick;

  OutfitPickResponse._();

  factory OutfitPickResponse([void updates(OutfitPickResponseBuilder b)]) = _$OutfitPickResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(OutfitPickResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<OutfitPickResponse> get serializer => _$OutfitPickResponseSerializer();
}

class _$OutfitPickResponseSerializer implements PrimitiveSerializer<OutfitPickResponse> {
  @override
  final Iterable<Type> types = const [OutfitPickResponse, _$OutfitPickResponse];

  @override
  final String wireName = r'OutfitPickResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    OutfitPickResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'pick';
    yield serializers.serialize(object.pick, specifiedType: const FullType(OutfitPick));
  }

  @override
  Object serialize(
    Serializers serializers,
    OutfitPickResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required OutfitPickResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'pick':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(OutfitPick)) as OutfitPick;
          result.pick.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  OutfitPickResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = OutfitPickResponseBuilder();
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
