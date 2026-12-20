//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'size_tops.g.dart';

/// Tops and dresses, by the chest
///
/// Properties:
/// * [letter]
/// * [ru]
/// * [eu]
/// * [between] - The measurement is within reach of the next size: buy the larger one
@BuiltValue()
abstract class SizeTops implements Built<SizeTops, SizeTopsBuilder> {
  @BuiltValueField(wireName: r'letter')
  String? get letter;

  @BuiltValueField(wireName: r'ru')
  int get ru;

  @BuiltValueField(wireName: r'eu')
  int get eu;

  /// The measurement is within reach of the next size: buy the larger one
  @BuiltValueField(wireName: r'between')
  bool get between;

  SizeTops._();

  factory SizeTops([void updates(SizeTopsBuilder b)]) = _$SizeTops;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(SizeTopsBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<SizeTops> get serializer => _$SizeTopsSerializer();
}

class _$SizeTopsSerializer implements PrimitiveSerializer<SizeTops> {
  @override
  final Iterable<Type> types = const [SizeTops, _$SizeTops];

  @override
  final String wireName = r'SizeTops';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    SizeTops object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'letter';
    yield object.letter == null
        ? null
        : serializers.serialize(object.letter, specifiedType: const FullType.nullable(String));
    yield r'ru';
    yield serializers.serialize(object.ru, specifiedType: const FullType(int));
    yield r'eu';
    yield serializers.serialize(object.eu, specifiedType: const FullType(int));
    yield r'between';
    yield serializers.serialize(object.between, specifiedType: const FullType(bool));
  }

  @override
  Object serialize(Serializers serializers, SizeTops object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required SizeTopsBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'letter':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.letter = valueDes;
          break;
        case r'ru':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.ru = valueDes;
          break;
        case r'eu':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.eu = valueDes;
          break;
        case r'between':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.between = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  SizeTops deserialize(Serializers serializers, Object serialized, {FullType specifiedType = FullType.unspecified}) {
    final result = SizeTopsBuilder();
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
