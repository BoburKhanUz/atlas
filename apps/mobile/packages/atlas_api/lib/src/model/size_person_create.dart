//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'size_person_create.g.dart';

/// SizePersonCreate
///
/// Properties:
/// * [name]
/// * [relation] - Who the person is to the user; at most one self
/// * [body] - Picks the size system: adult women's or men's sizes, children's height sizes
/// * [heightCm]
/// * [chestCm]
/// * [waistCm]
/// * [hipsCm]
/// * [insideLegCm]
/// * [footCm]
@BuiltValue()
abstract class SizePersonCreate implements Built<SizePersonCreate, SizePersonCreateBuilder> {
  @BuiltValueField(wireName: r'name')
  String get name;

  /// Who the person is to the user; at most one self
  @BuiltValueField(wireName: r'relation')
  SizePersonCreateRelationEnum get relation;
  // enum relationEnum {  self,  spouse,  child,  parent,  other,  };

  /// Picks the size system: adult women's or men's sizes, children's height sizes
  @BuiltValueField(wireName: r'body')
  SizePersonCreateBodyEnum get body;
  // enum bodyEnum {  woman,  man,  girl,  boy,  };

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

  SizePersonCreate._();

  factory SizePersonCreate([void updates(SizePersonCreateBuilder b)]) = _$SizePersonCreate;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(SizePersonCreateBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<SizePersonCreate> get serializer => _$SizePersonCreateSerializer();
}

class _$SizePersonCreateSerializer implements PrimitiveSerializer<SizePersonCreate> {
  @override
  final Iterable<Type> types = const [SizePersonCreate, _$SizePersonCreate];

  @override
  final String wireName = r'SizePersonCreate';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    SizePersonCreate object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'name';
    yield serializers.serialize(object.name, specifiedType: const FullType(String));
    yield r'relation';
    yield serializers.serialize(object.relation, specifiedType: const FullType(SizePersonCreateRelationEnum));
    yield r'body';
    yield serializers.serialize(object.body, specifiedType: const FullType(SizePersonCreateBodyEnum));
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
  Object serialize(Serializers serializers, SizePersonCreate object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required SizePersonCreateBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'name':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.name = valueDes;
          break;
        case r'relation':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(SizePersonCreateRelationEnum),
          ) as SizePersonCreateRelationEnum;
          result.relation = valueDes;
          break;
        case r'body':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(SizePersonCreateBodyEnum),
          ) as SizePersonCreateBodyEnum;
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
  SizePersonCreate deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = SizePersonCreateBuilder();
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

class SizePersonCreateRelationEnum extends EnumClass {
  /// Who the person is to the user; at most one self
  @BuiltValueEnumConst(wireName: r'self')
  static const SizePersonCreateRelationEnum self = _$sizePersonCreateRelationEnum_self;

  /// Who the person is to the user; at most one self
  @BuiltValueEnumConst(wireName: r'spouse')
  static const SizePersonCreateRelationEnum spouse = _$sizePersonCreateRelationEnum_spouse;

  /// Who the person is to the user; at most one self
  @BuiltValueEnumConst(wireName: r'child')
  static const SizePersonCreateRelationEnum child = _$sizePersonCreateRelationEnum_child;

  /// Who the person is to the user; at most one self
  @BuiltValueEnumConst(wireName: r'parent')
  static const SizePersonCreateRelationEnum parent = _$sizePersonCreateRelationEnum_parent;

  /// Who the person is to the user; at most one self
  @BuiltValueEnumConst(wireName: r'other')
  static const SizePersonCreateRelationEnum other = _$sizePersonCreateRelationEnum_other;

  /// Who the person is to the user; at most one self
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const SizePersonCreateRelationEnum unknownDefaultOpenApi =
      _$sizePersonCreateRelationEnum_unknownDefaultOpenApi;

  static Serializer<SizePersonCreateRelationEnum> get serializer => _$sizePersonCreateRelationEnumSerializer;

  const SizePersonCreateRelationEnum._(String name) : super(name);

  static BuiltSet<SizePersonCreateRelationEnum> get values => _$sizePersonCreateRelationEnumValues;
  static SizePersonCreateRelationEnum valueOf(String name) => _$sizePersonCreateRelationEnumValueOf(name);
}

class SizePersonCreateBodyEnum extends EnumClass {
  /// Picks the size system: adult women's or men's sizes, children's height sizes
  @BuiltValueEnumConst(wireName: r'woman')
  static const SizePersonCreateBodyEnum woman = _$sizePersonCreateBodyEnum_woman;

  /// Picks the size system: adult women's or men's sizes, children's height sizes
  @BuiltValueEnumConst(wireName: r'man')
  static const SizePersonCreateBodyEnum man = _$sizePersonCreateBodyEnum_man;

  /// Picks the size system: adult women's or men's sizes, children's height sizes
  @BuiltValueEnumConst(wireName: r'girl')
  static const SizePersonCreateBodyEnum girl = _$sizePersonCreateBodyEnum_girl;

  /// Picks the size system: adult women's or men's sizes, children's height sizes
  @BuiltValueEnumConst(wireName: r'boy')
  static const SizePersonCreateBodyEnum boy = _$sizePersonCreateBodyEnum_boy;

  /// Picks the size system: adult women's or men's sizes, children's height sizes
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const SizePersonCreateBodyEnum unknownDefaultOpenApi = _$sizePersonCreateBodyEnum_unknownDefaultOpenApi;

  static Serializer<SizePersonCreateBodyEnum> get serializer => _$sizePersonCreateBodyEnumSerializer;

  const SizePersonCreateBodyEnum._(String name) : super(name);

  static BuiltSet<SizePersonCreateBodyEnum> get values => _$sizePersonCreateBodyEnumValues;
  static SizePersonCreateBodyEnum valueOf(String name) => _$sizePersonCreateBodyEnumValueOf(name);
}
