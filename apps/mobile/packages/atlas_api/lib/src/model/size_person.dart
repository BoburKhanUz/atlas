//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/size_set.dart';
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'size_person.g.dart';

/// SizePerson
///
/// Properties:
/// * [id]
/// * [name]
/// * [relation] - Who the person is to the user; at most one self
/// * [body] - Picks the size system: adult women's or men's sizes, children's height sizes
/// * [heightCm]
/// * [chestCm]
/// * [waistCm]
/// * [hipsCm]
/// * [insideLegCm]
/// * [footCm]
/// * [sizes]
@BuiltValue()
abstract class SizePerson implements Built<SizePerson, SizePersonBuilder> {
  @BuiltValueField(wireName: r'id')
  String get id;

  @BuiltValueField(wireName: r'name')
  String get name;

  /// Who the person is to the user; at most one self
  @BuiltValueField(wireName: r'relation')
  SizePersonRelationEnum get relation;
  // enum relationEnum {  self,  spouse,  child,  parent,  other,  };

  /// Picks the size system: adult women's or men's sizes, children's height sizes
  @BuiltValueField(wireName: r'body')
  SizePersonBodyEnum get body;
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

  @BuiltValueField(wireName: r'sizes')
  SizeSet get sizes;

  SizePerson._();

  factory SizePerson([void updates(SizePersonBuilder b)]) = _$SizePerson;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(SizePersonBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<SizePerson> get serializer => _$SizePersonSerializer();
}

class _$SizePersonSerializer implements PrimitiveSerializer<SizePerson> {
  @override
  final Iterable<Type> types = const [SizePerson, _$SizePerson];

  @override
  final String wireName = r'SizePerson';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    SizePerson object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'id';
    yield serializers.serialize(object.id, specifiedType: const FullType(String));
    yield r'name';
    yield serializers.serialize(object.name, specifiedType: const FullType(String));
    yield r'relation';
    yield serializers.serialize(object.relation, specifiedType: const FullType(SizePersonRelationEnum));
    yield r'body';
    yield serializers.serialize(object.body, specifiedType: const FullType(SizePersonBodyEnum));
    yield r'heightCm';
    yield object.heightCm == null
        ? null
        : serializers.serialize(object.heightCm, specifiedType: const FullType.nullable(int));
    yield r'chestCm';
    yield object.chestCm == null
        ? null
        : serializers.serialize(object.chestCm, specifiedType: const FullType.nullable(int));
    yield r'waistCm';
    yield object.waistCm == null
        ? null
        : serializers.serialize(object.waistCm, specifiedType: const FullType.nullable(int));
    yield r'hipsCm';
    yield object.hipsCm == null
        ? null
        : serializers.serialize(object.hipsCm, specifiedType: const FullType.nullable(int));
    yield r'insideLegCm';
    yield object.insideLegCm == null
        ? null
        : serializers.serialize(object.insideLegCm, specifiedType: const FullType.nullable(int));
    yield r'footCm';
    yield object.footCm == null
        ? null
        : serializers.serialize(object.footCm, specifiedType: const FullType.nullable(num));
    yield r'sizes';
    yield serializers.serialize(object.sizes, specifiedType: const FullType(SizeSet));
  }

  @override
  Object serialize(Serializers serializers, SizePerson object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required SizePersonBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'id':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.id = valueDes;
          break;
        case r'name':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.name = valueDes;
          break;
        case r'relation':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(SizePersonRelationEnum),
          ) as SizePersonRelationEnum;
          result.relation = valueDes;
          break;
        case r'body':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType(SizePersonBodyEnum)) as SizePersonBodyEnum;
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
        case r'sizes':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(SizeSet)) as SizeSet;
          result.sizes.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  SizePerson deserialize(Serializers serializers, Object serialized, {FullType specifiedType = FullType.unspecified}) {
    final result = SizePersonBuilder();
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

class SizePersonRelationEnum extends EnumClass {
  /// Who the person is to the user; at most one self
  @BuiltValueEnumConst(wireName: r'self')
  static const SizePersonRelationEnum self = _$sizePersonRelationEnum_self;

  /// Who the person is to the user; at most one self
  @BuiltValueEnumConst(wireName: r'spouse')
  static const SizePersonRelationEnum spouse = _$sizePersonRelationEnum_spouse;

  /// Who the person is to the user; at most one self
  @BuiltValueEnumConst(wireName: r'child')
  static const SizePersonRelationEnum child = _$sizePersonRelationEnum_child;

  /// Who the person is to the user; at most one self
  @BuiltValueEnumConst(wireName: r'parent')
  static const SizePersonRelationEnum parent = _$sizePersonRelationEnum_parent;

  /// Who the person is to the user; at most one self
  @BuiltValueEnumConst(wireName: r'other')
  static const SizePersonRelationEnum other = _$sizePersonRelationEnum_other;

  /// Who the person is to the user; at most one self
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const SizePersonRelationEnum unknownDefaultOpenApi = _$sizePersonRelationEnum_unknownDefaultOpenApi;

  static Serializer<SizePersonRelationEnum> get serializer => _$sizePersonRelationEnumSerializer;

  const SizePersonRelationEnum._(String name) : super(name);

  static BuiltSet<SizePersonRelationEnum> get values => _$sizePersonRelationEnumValues;
  static SizePersonRelationEnum valueOf(String name) => _$sizePersonRelationEnumValueOf(name);
}

class SizePersonBodyEnum extends EnumClass {
  /// Picks the size system: adult women's or men's sizes, children's height sizes
  @BuiltValueEnumConst(wireName: r'woman')
  static const SizePersonBodyEnum woman = _$sizePersonBodyEnum_woman;

  /// Picks the size system: adult women's or men's sizes, children's height sizes
  @BuiltValueEnumConst(wireName: r'man')
  static const SizePersonBodyEnum man = _$sizePersonBodyEnum_man;

  /// Picks the size system: adult women's or men's sizes, children's height sizes
  @BuiltValueEnumConst(wireName: r'girl')
  static const SizePersonBodyEnum girl = _$sizePersonBodyEnum_girl;

  /// Picks the size system: adult women's or men's sizes, children's height sizes
  @BuiltValueEnumConst(wireName: r'boy')
  static const SizePersonBodyEnum boy = _$sizePersonBodyEnum_boy;

  /// Picks the size system: adult women's or men's sizes, children's height sizes
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const SizePersonBodyEnum unknownDefaultOpenApi = _$sizePersonBodyEnum_unknownDefaultOpenApi;

  static Serializer<SizePersonBodyEnum> get serializer => _$sizePersonBodyEnumSerializer;

  const SizePersonBodyEnum._(String name) : super(name);

  static BuiltSet<SizePersonBodyEnum> get values => _$sizePersonBodyEnumValues;
  static SizePersonBodyEnum valueOf(String name) => _$sizePersonBodyEnumValueOf(name);
}
