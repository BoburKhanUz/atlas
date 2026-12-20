//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'size_passport_put.g.dart';

/// The whole passport: an absent or null measurement is unknown
///
/// Properties:
/// * [body] - Picks the size system: women's or men's sizes
/// * [heightCm]
/// * [chestCm]
/// * [waistCm]
/// * [hipsCm]
/// * [insideLegCm]
/// * [footCm]
@BuiltValue()
abstract class SizePassportPut implements Built<SizePassportPut, SizePassportPutBuilder> {
  /// Picks the size system: women's or men's sizes
  @BuiltValueField(wireName: r'body')
  SizePassportPutBodyEnum get body;
  // enum bodyEnum {  woman,  man,  };

  @BuiltValueField(wireName: r'heightCm')
  int? get heightCm;

  @BuiltValueField(wireName: r'chestCm')
  int? get chestCm;

  @BuiltValueField(wireName: r'waistCm')
  int? get waistCm;

  @BuiltValueField(wireName: r'hipsCm')
  int? get hipsCm;

  @BuiltValueField(wireName: r'insideLegCm')
  int? get insideLegCm;

  @BuiltValueField(wireName: r'footCm')
  num? get footCm;

  SizePassportPut._();

  factory SizePassportPut([void updates(SizePassportPutBuilder b)]) = _$SizePassportPut;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(SizePassportPutBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<SizePassportPut> get serializer => _$SizePassportPutSerializer();
}

class _$SizePassportPutSerializer implements PrimitiveSerializer<SizePassportPut> {
  @override
  final Iterable<Type> types = const [SizePassportPut, _$SizePassportPut];

  @override
  final String wireName = r'SizePassportPut';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    SizePassportPut object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'body';
    yield serializers.serialize(object.body, specifiedType: const FullType(SizePassportPutBodyEnum));
    if (object.heightCm != null) {
      yield r'heightCm';
      yield serializers.serialize(object.heightCm, specifiedType: const FullType.nullable(int));
    }
    if (object.chestCm != null) {
      yield r'chestCm';
      yield serializers.serialize(object.chestCm, specifiedType: const FullType.nullable(int));
    }
    if (object.waistCm != null) {
      yield r'waistCm';
      yield serializers.serialize(object.waistCm, specifiedType: const FullType.nullable(int));
    }
    if (object.hipsCm != null) {
      yield r'hipsCm';
      yield serializers.serialize(object.hipsCm, specifiedType: const FullType.nullable(int));
    }
    if (object.insideLegCm != null) {
      yield r'insideLegCm';
      yield serializers.serialize(object.insideLegCm, specifiedType: const FullType.nullable(int));
    }
    if (object.footCm != null) {
      yield r'footCm';
      yield serializers.serialize(object.footCm, specifiedType: const FullType.nullable(num));
    }
  }

  @override
  Object serialize(Serializers serializers, SizePassportPut object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required SizePassportPutBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'body':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(SizePassportPutBodyEnum),
          ) as SizePassportPutBodyEnum;
          result.body = valueDes;
          break;
        case r'heightCm':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(int)) as int?;
          if (valueDes == null) continue;
          result.heightCm = valueDes;
          break;
        case r'chestCm':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(int)) as int?;
          if (valueDes == null) continue;
          result.chestCm = valueDes;
          break;
        case r'waistCm':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(int)) as int?;
          if (valueDes == null) continue;
          result.waistCm = valueDes;
          break;
        case r'hipsCm':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(int)) as int?;
          if (valueDes == null) continue;
          result.hipsCm = valueDes;
          break;
        case r'insideLegCm':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(int)) as int?;
          if (valueDes == null) continue;
          result.insideLegCm = valueDes;
          break;
        case r'footCm':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(num)) as num?;
          if (valueDes == null) continue;
          result.footCm = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  SizePassportPut deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = SizePassportPutBuilder();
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

class SizePassportPutBodyEnum extends EnumClass {
  /// Picks the size system: women's or men's sizes
  @BuiltValueEnumConst(wireName: r'woman')
  static const SizePassportPutBodyEnum woman = _$sizePassportPutBodyEnum_woman;

  /// Picks the size system: women's or men's sizes
  @BuiltValueEnumConst(wireName: r'man')
  static const SizePassportPutBodyEnum man = _$sizePassportPutBodyEnum_man;

  /// Picks the size system: women's or men's sizes
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const SizePassportPutBodyEnum unknownDefaultOpenApi = _$sizePassportPutBodyEnum_unknownDefaultOpenApi;

  static Serializer<SizePassportPutBodyEnum> get serializer => _$sizePassportPutBodyEnumSerializer;

  const SizePassportPutBodyEnum._(String name) : super(name);

  static BuiltSet<SizePassportPutBodyEnum> get values => _$sizePassportPutBodyEnumValues;
  static SizePassportPutBodyEnum valueOf(String name) => _$sizePassportPutBodyEnumValueOf(name);
}
