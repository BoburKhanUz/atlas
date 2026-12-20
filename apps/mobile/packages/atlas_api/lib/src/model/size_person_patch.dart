//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'size_person_patch.g.dart';

/// SizePersonPatch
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
abstract class SizePersonPatch implements Built<SizePersonPatch, SizePersonPatchBuilder> {
  @BuiltValueField(wireName: r'name')
  String? get name;

  /// Who the person is to the user; at most one self
  @BuiltValueField(wireName: r'relation')
  SizePersonPatchRelationEnum? get relation;
  // enum relationEnum {  self,  spouse,  child,  parent,  other,  };

  /// Picks the size system: adult women's or men's sizes, children's height sizes
  @BuiltValueField(wireName: r'body')
  SizePersonPatchBodyEnum? get body;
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

  SizePersonPatch._();

  factory SizePersonPatch([void updates(SizePersonPatchBuilder b)]) = _$SizePersonPatch;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(SizePersonPatchBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<SizePersonPatch> get serializer => _$SizePersonPatchSerializer();
}

class _$SizePersonPatchSerializer implements PrimitiveSerializer<SizePersonPatch> {
  @override
  final Iterable<Type> types = const [SizePersonPatch, _$SizePersonPatch];

  @override
  final String wireName = r'SizePersonPatch';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    SizePersonPatch object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    if (object.name != null) {
      yield r'name';
      yield serializers.serialize(object.name, specifiedType: const FullType(String));
    }
    if (object.relation != null) {
      yield r'relation';
      yield serializers.serialize(object.relation, specifiedType: const FullType(SizePersonPatchRelationEnum));
    }
    if (object.body != null) {
      yield r'body';
      yield serializers.serialize(object.body, specifiedType: const FullType(SizePersonPatchBodyEnum));
    }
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
  Object serialize(Serializers serializers, SizePersonPatch object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required SizePersonPatchBuilder result,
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
            specifiedType: const FullType(SizePersonPatchRelationEnum),
          ) as SizePersonPatchRelationEnum;
          result.relation = valueDes;
          break;
        case r'body':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(SizePersonPatchBodyEnum),
          ) as SizePersonPatchBodyEnum;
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
  SizePersonPatch deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = SizePersonPatchBuilder();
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

class SizePersonPatchRelationEnum extends EnumClass {
  /// Who the person is to the user; at most one self
  @BuiltValueEnumConst(wireName: r'self')
  static const SizePersonPatchRelationEnum self = _$sizePersonPatchRelationEnum_self;

  /// Who the person is to the user; at most one self
  @BuiltValueEnumConst(wireName: r'spouse')
  static const SizePersonPatchRelationEnum spouse = _$sizePersonPatchRelationEnum_spouse;

  /// Who the person is to the user; at most one self
  @BuiltValueEnumConst(wireName: r'child')
  static const SizePersonPatchRelationEnum child = _$sizePersonPatchRelationEnum_child;

  /// Who the person is to the user; at most one self
  @BuiltValueEnumConst(wireName: r'parent')
  static const SizePersonPatchRelationEnum parent = _$sizePersonPatchRelationEnum_parent;

  /// Who the person is to the user; at most one self
  @BuiltValueEnumConst(wireName: r'other')
  static const SizePersonPatchRelationEnum other = _$sizePersonPatchRelationEnum_other;

  /// Who the person is to the user; at most one self
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const SizePersonPatchRelationEnum unknownDefaultOpenApi = _$sizePersonPatchRelationEnum_unknownDefaultOpenApi;

  static Serializer<SizePersonPatchRelationEnum> get serializer => _$sizePersonPatchRelationEnumSerializer;

  const SizePersonPatchRelationEnum._(String name) : super(name);

  static BuiltSet<SizePersonPatchRelationEnum> get values => _$sizePersonPatchRelationEnumValues;
  static SizePersonPatchRelationEnum valueOf(String name) => _$sizePersonPatchRelationEnumValueOf(name);
}

class SizePersonPatchBodyEnum extends EnumClass {
  /// Picks the size system: adult women's or men's sizes, children's height sizes
  @BuiltValueEnumConst(wireName: r'woman')
  static const SizePersonPatchBodyEnum woman = _$sizePersonPatchBodyEnum_woman;

  /// Picks the size system: adult women's or men's sizes, children's height sizes
  @BuiltValueEnumConst(wireName: r'man')
  static const SizePersonPatchBodyEnum man = _$sizePersonPatchBodyEnum_man;

  /// Picks the size system: adult women's or men's sizes, children's height sizes
  @BuiltValueEnumConst(wireName: r'girl')
  static const SizePersonPatchBodyEnum girl = _$sizePersonPatchBodyEnum_girl;

  /// Picks the size system: adult women's or men's sizes, children's height sizes
  @BuiltValueEnumConst(wireName: r'boy')
  static const SizePersonPatchBodyEnum boy = _$sizePersonPatchBodyEnum_boy;

  /// Picks the size system: adult women's or men's sizes, children's height sizes
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const SizePersonPatchBodyEnum unknownDefaultOpenApi = _$sizePersonPatchBodyEnum_unknownDefaultOpenApi;

  static Serializer<SizePersonPatchBodyEnum> get serializer => _$sizePersonPatchBodyEnumSerializer;

  const SizePersonPatchBodyEnum._(String name) : super(name);

  static BuiltSet<SizePersonPatchBodyEnum> get values => _$sizePersonPatchBodyEnumValues;
  static SizePersonPatchBodyEnum valueOf(String name) => _$sizePersonPatchBodyEnumValueOf(name);
}
