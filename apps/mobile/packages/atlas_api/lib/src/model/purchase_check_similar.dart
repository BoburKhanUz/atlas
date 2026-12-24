//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/image_object.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'purchase_check_similar.g.dart';

/// PurchaseCheckSimilar
///
/// Properties:
/// * [itemId]
/// * [level] - near_duplicate: Deyarli bir xil; similar: O‘xshash.
/// * [label]
/// * [image]
@BuiltValue()
abstract class PurchaseCheckSimilar implements Built<PurchaseCheckSimilar, PurchaseCheckSimilarBuilder> {
  @BuiltValueField(wireName: r'itemId')
  String get itemId;

  /// near_duplicate: Deyarli bir xil; similar: O‘xshash.
  @BuiltValueField(wireName: r'level')
  PurchaseCheckSimilarLevelEnum get level;
  // enum levelEnum {  near_duplicate,  similar,  };

  @BuiltValueField(wireName: r'label')
  String get label;

  @BuiltValueField(wireName: r'image')
  ImageObject? get image;

  PurchaseCheckSimilar._();

  factory PurchaseCheckSimilar([void updates(PurchaseCheckSimilarBuilder b)]) = _$PurchaseCheckSimilar;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PurchaseCheckSimilarBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PurchaseCheckSimilar> get serializer => _$PurchaseCheckSimilarSerializer();
}

class _$PurchaseCheckSimilarSerializer implements PrimitiveSerializer<PurchaseCheckSimilar> {
  @override
  final Iterable<Type> types = const [PurchaseCheckSimilar, _$PurchaseCheckSimilar];

  @override
  final String wireName = r'PurchaseCheckSimilar';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PurchaseCheckSimilar object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'itemId';
    yield serializers.serialize(object.itemId, specifiedType: const FullType(String));
    yield r'level';
    yield serializers.serialize(object.level, specifiedType: const FullType(PurchaseCheckSimilarLevelEnum));
    yield r'label';
    yield serializers.serialize(object.label, specifiedType: const FullType(String));
    yield r'image';
    yield object.image == null
        ? null
        : serializers.serialize(object.image, specifiedType: const FullType.nullable(ImageObject));
  }

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckSimilar object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PurchaseCheckSimilarBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'itemId':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.itemId = valueDes;
          break;
        case r'level':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(PurchaseCheckSimilarLevelEnum),
          ) as PurchaseCheckSimilarLevelEnum;
          result.level = valueDes;
          break;
        case r'label':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.label = valueDes;
          break;
        case r'image':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(ImageObject)) as ImageObject?;
          if (valueDes == null) continue;
          result.image.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PurchaseCheckSimilar deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PurchaseCheckSimilarBuilder();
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

class PurchaseCheckSimilarLevelEnum extends EnumClass {
  /// near_duplicate: Deyarli bir xil; similar: O‘xshash.
  @BuiltValueEnumConst(wireName: r'near_duplicate')
  static const PurchaseCheckSimilarLevelEnum nearDuplicate = _$purchaseCheckSimilarLevelEnum_nearDuplicate;

  /// near_duplicate: Deyarli bir xil; similar: O‘xshash.
  @BuiltValueEnumConst(wireName: r'similar')
  static const PurchaseCheckSimilarLevelEnum similar = _$purchaseCheckSimilarLevelEnum_similar;

  /// near_duplicate: Deyarli bir xil; similar: O‘xshash.
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PurchaseCheckSimilarLevelEnum unknownDefaultOpenApi =
      _$purchaseCheckSimilarLevelEnum_unknownDefaultOpenApi;

  static Serializer<PurchaseCheckSimilarLevelEnum> get serializer => _$purchaseCheckSimilarLevelEnumSerializer;

  const PurchaseCheckSimilarLevelEnum._(String name) : super(name);

  static BuiltSet<PurchaseCheckSimilarLevelEnum> get values => _$purchaseCheckSimilarLevelEnumValues;
  static PurchaseCheckSimilarLevelEnum valueOf(String name) => _$purchaseCheckSimilarLevelEnumValueOf(name);
}
