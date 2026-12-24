//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/purchase_check_outfit_piece.dart';
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'purchase_check_outfit.g.dart';

/// PurchaseCheckOutfit
///
/// Properties:
/// * [score]
/// * [pieces]
@BuiltValue()
abstract class PurchaseCheckOutfit implements Built<PurchaseCheckOutfit, PurchaseCheckOutfitBuilder> {
  @BuiltValueField(wireName: r'score')
  int get score;

  @BuiltValueField(wireName: r'pieces')
  BuiltList<PurchaseCheckOutfitPiece> get pieces;

  PurchaseCheckOutfit._();

  factory PurchaseCheckOutfit([void updates(PurchaseCheckOutfitBuilder b)]) = _$PurchaseCheckOutfit;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PurchaseCheckOutfitBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PurchaseCheckOutfit> get serializer => _$PurchaseCheckOutfitSerializer();
}

class _$PurchaseCheckOutfitSerializer implements PrimitiveSerializer<PurchaseCheckOutfit> {
  @override
  final Iterable<Type> types = const [PurchaseCheckOutfit, _$PurchaseCheckOutfit];

  @override
  final String wireName = r'PurchaseCheckOutfit';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PurchaseCheckOutfit object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'score';
    yield serializers.serialize(object.score, specifiedType: const FullType(int));
    yield r'pieces';
    yield serializers.serialize(
      object.pieces,
      specifiedType: const FullType(BuiltList, [FullType(PurchaseCheckOutfitPiece)]),
    );
  }

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckOutfit object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PurchaseCheckOutfitBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'score':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.score = valueDes;
          break;
        case r'pieces':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(PurchaseCheckOutfitPiece)]),
          ) as BuiltList<PurchaseCheckOutfitPiece>;
          result.pieces.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PurchaseCheckOutfit deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PurchaseCheckOutfitBuilder();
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
