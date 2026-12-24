//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'purchase_check_verdict_reason.g.dart';

/// PurchaseCheckVerdictReason
///
/// Properties:
/// * [code]
/// * [label]
@BuiltValue()
abstract class PurchaseCheckVerdictReason
    implements Built<PurchaseCheckVerdictReason, PurchaseCheckVerdictReasonBuilder> {
  @BuiltValueField(wireName: r'code')
  PurchaseCheckVerdictReasonCodeEnum get code;
  // enum codeEnum {  near_duplicate,  many_outfits,  fills_gap,  missing_pieces,  no_outfits,  few_outfits,  color_caution,  disliked_color,  disliked_style,  };

  @BuiltValueField(wireName: r'label')
  String get label;

  PurchaseCheckVerdictReason._();

  factory PurchaseCheckVerdictReason([void updates(PurchaseCheckVerdictReasonBuilder b)]) =
      _$PurchaseCheckVerdictReason;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PurchaseCheckVerdictReasonBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PurchaseCheckVerdictReason> get serializer => _$PurchaseCheckVerdictReasonSerializer();
}

class _$PurchaseCheckVerdictReasonSerializer implements PrimitiveSerializer<PurchaseCheckVerdictReason> {
  @override
  final Iterable<Type> types = const [PurchaseCheckVerdictReason, _$PurchaseCheckVerdictReason];

  @override
  final String wireName = r'PurchaseCheckVerdictReason';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PurchaseCheckVerdictReason object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'code';
    yield serializers.serialize(object.code, specifiedType: const FullType(PurchaseCheckVerdictReasonCodeEnum));
    yield r'label';
    yield serializers.serialize(object.label, specifiedType: const FullType(String));
  }

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckVerdictReason object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PurchaseCheckVerdictReasonBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'code':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(PurchaseCheckVerdictReasonCodeEnum),
          ) as PurchaseCheckVerdictReasonCodeEnum;
          result.code = valueDes;
          break;
        case r'label':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.label = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PurchaseCheckVerdictReason deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PurchaseCheckVerdictReasonBuilder();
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

class PurchaseCheckVerdictReasonCodeEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'near_duplicate')
  static const PurchaseCheckVerdictReasonCodeEnum nearDuplicate = _$purchaseCheckVerdictReasonCodeEnum_nearDuplicate;
  @BuiltValueEnumConst(wireName: r'many_outfits')
  static const PurchaseCheckVerdictReasonCodeEnum manyOutfits = _$purchaseCheckVerdictReasonCodeEnum_manyOutfits;
  @BuiltValueEnumConst(wireName: r'fills_gap')
  static const PurchaseCheckVerdictReasonCodeEnum fillsGap = _$purchaseCheckVerdictReasonCodeEnum_fillsGap;
  @BuiltValueEnumConst(wireName: r'missing_pieces')
  static const PurchaseCheckVerdictReasonCodeEnum missingPieces = _$purchaseCheckVerdictReasonCodeEnum_missingPieces;
  @BuiltValueEnumConst(wireName: r'no_outfits')
  static const PurchaseCheckVerdictReasonCodeEnum noOutfits = _$purchaseCheckVerdictReasonCodeEnum_noOutfits;
  @BuiltValueEnumConst(wireName: r'few_outfits')
  static const PurchaseCheckVerdictReasonCodeEnum fewOutfits = _$purchaseCheckVerdictReasonCodeEnum_fewOutfits;
  @BuiltValueEnumConst(wireName: r'color_caution')
  static const PurchaseCheckVerdictReasonCodeEnum colorCaution = _$purchaseCheckVerdictReasonCodeEnum_colorCaution;
  @BuiltValueEnumConst(wireName: r'disliked_color')
  static const PurchaseCheckVerdictReasonCodeEnum dislikedColor = _$purchaseCheckVerdictReasonCodeEnum_dislikedColor;
  @BuiltValueEnumConst(wireName: r'disliked_style')
  static const PurchaseCheckVerdictReasonCodeEnum dislikedStyle = _$purchaseCheckVerdictReasonCodeEnum_dislikedStyle;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PurchaseCheckVerdictReasonCodeEnum unknownDefaultOpenApi =
      _$purchaseCheckVerdictReasonCodeEnum_unknownDefaultOpenApi;

  static Serializer<PurchaseCheckVerdictReasonCodeEnum> get serializer =>
      _$purchaseCheckVerdictReasonCodeEnumSerializer;

  const PurchaseCheckVerdictReasonCodeEnum._(String name) : super(name);

  static BuiltSet<PurchaseCheckVerdictReasonCodeEnum> get values => _$purchaseCheckVerdictReasonCodeEnumValues;
  static PurchaseCheckVerdictReasonCodeEnum valueOf(String name) => _$purchaseCheckVerdictReasonCodeEnumValueOf(name);
}
