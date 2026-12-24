//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'purchase_check_occasion.g.dart';

/// PurchaseCheckOccasion
///
/// Properties:
/// * [occasion]
/// * [count]
@BuiltValue()
abstract class PurchaseCheckOccasion implements Built<PurchaseCheckOccasion, PurchaseCheckOccasionBuilder> {
  @BuiltValueField(wireName: r'occasion')
  PurchaseCheckOccasionOccasionEnum get occasion;
  // enum occasionEnum {  work,  wedding,  date,  travel,  casual,  other,  };

  @BuiltValueField(wireName: r'count')
  int get count;

  PurchaseCheckOccasion._();

  factory PurchaseCheckOccasion([void updates(PurchaseCheckOccasionBuilder b)]) = _$PurchaseCheckOccasion;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PurchaseCheckOccasionBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PurchaseCheckOccasion> get serializer => _$PurchaseCheckOccasionSerializer();
}

class _$PurchaseCheckOccasionSerializer implements PrimitiveSerializer<PurchaseCheckOccasion> {
  @override
  final Iterable<Type> types = const [PurchaseCheckOccasion, _$PurchaseCheckOccasion];

  @override
  final String wireName = r'PurchaseCheckOccasion';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PurchaseCheckOccasion object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'occasion';
    yield serializers.serialize(object.occasion, specifiedType: const FullType(PurchaseCheckOccasionOccasionEnum));
    yield r'count';
    yield serializers.serialize(object.count, specifiedType: const FullType(int));
  }

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckOccasion object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PurchaseCheckOccasionBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'occasion':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(PurchaseCheckOccasionOccasionEnum),
          ) as PurchaseCheckOccasionOccasionEnum;
          result.occasion = valueDes;
          break;
        case r'count':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.count = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PurchaseCheckOccasion deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PurchaseCheckOccasionBuilder();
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

class PurchaseCheckOccasionOccasionEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'work')
  static const PurchaseCheckOccasionOccasionEnum work = _$purchaseCheckOccasionOccasionEnum_work;
  @BuiltValueEnumConst(wireName: r'wedding')
  static const PurchaseCheckOccasionOccasionEnum wedding = _$purchaseCheckOccasionOccasionEnum_wedding;
  @BuiltValueEnumConst(wireName: r'date')
  static const PurchaseCheckOccasionOccasionEnum date = _$purchaseCheckOccasionOccasionEnum_date;
  @BuiltValueEnumConst(wireName: r'travel')
  static const PurchaseCheckOccasionOccasionEnum travel = _$purchaseCheckOccasionOccasionEnum_travel;
  @BuiltValueEnumConst(wireName: r'casual')
  static const PurchaseCheckOccasionOccasionEnum casual = _$purchaseCheckOccasionOccasionEnum_casual;
  @BuiltValueEnumConst(wireName: r'other')
  static const PurchaseCheckOccasionOccasionEnum other = _$purchaseCheckOccasionOccasionEnum_other;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PurchaseCheckOccasionOccasionEnum unknownDefaultOpenApi =
      _$purchaseCheckOccasionOccasionEnum_unknownDefaultOpenApi;

  static Serializer<PurchaseCheckOccasionOccasionEnum> get serializer => _$purchaseCheckOccasionOccasionEnumSerializer;

  const PurchaseCheckOccasionOccasionEnum._(String name) : super(name);

  static BuiltSet<PurchaseCheckOccasionOccasionEnum> get values => _$purchaseCheckOccasionOccasionEnumValues;
  static PurchaseCheckOccasionOccasionEnum valueOf(String name) => _$purchaseCheckOccasionOccasionEnumValueOf(name);
}
