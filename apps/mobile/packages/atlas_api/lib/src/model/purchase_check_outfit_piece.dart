//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/image_object.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'purchase_check_outfit_piece.g.dart';

/// PurchaseCheckOutfitPiece
///
/// Properties:
/// * [slot]
/// * [garment] - true: the checked garment (no item id; its picture is the check's).
/// * [itemId]
/// * [image]
@BuiltValue()
abstract class PurchaseCheckOutfitPiece implements Built<PurchaseCheckOutfitPiece, PurchaseCheckOutfitPieceBuilder> {
  @BuiltValueField(wireName: r'slot')
  PurchaseCheckOutfitPieceSlotEnum get slot;
  // enum slotEnum {  top,  bottom,  dress,  outerwear,  footwear,  accessory,  };

  /// true: the checked garment (no item id; its picture is the check's).
  @BuiltValueField(wireName: r'garment')
  bool get garment;

  @BuiltValueField(wireName: r'itemId')
  String? get itemId;

  @BuiltValueField(wireName: r'image')
  ImageObject? get image;

  PurchaseCheckOutfitPiece._();

  factory PurchaseCheckOutfitPiece([void updates(PurchaseCheckOutfitPieceBuilder b)]) = _$PurchaseCheckOutfitPiece;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PurchaseCheckOutfitPieceBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PurchaseCheckOutfitPiece> get serializer => _$PurchaseCheckOutfitPieceSerializer();
}

class _$PurchaseCheckOutfitPieceSerializer implements PrimitiveSerializer<PurchaseCheckOutfitPiece> {
  @override
  final Iterable<Type> types = const [PurchaseCheckOutfitPiece, _$PurchaseCheckOutfitPiece];

  @override
  final String wireName = r'PurchaseCheckOutfitPiece';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PurchaseCheckOutfitPiece object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'slot';
    yield serializers.serialize(object.slot, specifiedType: const FullType(PurchaseCheckOutfitPieceSlotEnum));
    yield r'garment';
    yield serializers.serialize(object.garment, specifiedType: const FullType(bool));
    yield r'itemId';
    yield object.itemId == null
        ? null
        : serializers.serialize(object.itemId, specifiedType: const FullType.nullable(String));
    yield r'image';
    yield object.image == null
        ? null
        : serializers.serialize(object.image, specifiedType: const FullType.nullable(ImageObject));
  }

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckOutfitPiece object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PurchaseCheckOutfitPieceBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'slot':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(PurchaseCheckOutfitPieceSlotEnum),
          ) as PurchaseCheckOutfitPieceSlotEnum;
          result.slot = valueDes;
          break;
        case r'garment':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.garment = valueDes;
          break;
        case r'itemId':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.itemId = valueDes;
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
  PurchaseCheckOutfitPiece deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PurchaseCheckOutfitPieceBuilder();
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

class PurchaseCheckOutfitPieceSlotEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'top')
  static const PurchaseCheckOutfitPieceSlotEnum top = _$purchaseCheckOutfitPieceSlotEnum_top;
  @BuiltValueEnumConst(wireName: r'bottom')
  static const PurchaseCheckOutfitPieceSlotEnum bottom = _$purchaseCheckOutfitPieceSlotEnum_bottom;
  @BuiltValueEnumConst(wireName: r'dress')
  static const PurchaseCheckOutfitPieceSlotEnum dress = _$purchaseCheckOutfitPieceSlotEnum_dress;
  @BuiltValueEnumConst(wireName: r'outerwear')
  static const PurchaseCheckOutfitPieceSlotEnum outerwear = _$purchaseCheckOutfitPieceSlotEnum_outerwear;
  @BuiltValueEnumConst(wireName: r'footwear')
  static const PurchaseCheckOutfitPieceSlotEnum footwear = _$purchaseCheckOutfitPieceSlotEnum_footwear;
  @BuiltValueEnumConst(wireName: r'accessory')
  static const PurchaseCheckOutfitPieceSlotEnum accessory = _$purchaseCheckOutfitPieceSlotEnum_accessory;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PurchaseCheckOutfitPieceSlotEnum unknownDefaultOpenApi =
      _$purchaseCheckOutfitPieceSlotEnum_unknownDefaultOpenApi;

  static Serializer<PurchaseCheckOutfitPieceSlotEnum> get serializer => _$purchaseCheckOutfitPieceSlotEnumSerializer;

  const PurchaseCheckOutfitPieceSlotEnum._(String name) : super(name);

  static BuiltSet<PurchaseCheckOutfitPieceSlotEnum> get values => _$purchaseCheckOutfitPieceSlotEnumValues;
  static PurchaseCheckOutfitPieceSlotEnum valueOf(String name) => _$purchaseCheckOutfitPieceSlotEnumValueOf(name);
}
