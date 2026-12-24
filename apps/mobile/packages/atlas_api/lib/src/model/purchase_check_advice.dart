//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/purchase_check_outfit.dart';
import 'package:atlas_api/src/model/purchase_check_text.dart';
import 'package:atlas_api/src/model/purchase_check_gap.dart';
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/purchase_check_color_fit.dart';
import 'package:atlas_api/src/model/purchase_check_similar.dart';
import 'package:atlas_api/src/model/purchase_check_verdict.dart';
import 'package:atlas_api/src/model/purchase_check_balance.dart';
import 'package:atlas_api/src/model/purchase_check_style.dart';
import 'package:atlas_api/src/model/purchase_check_occasion.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'purchase_check_advice.g.dart';

/// Worked out from the current wardrobe on every read (docs/plan/BA2.md, \"The result\"): an item deleted since is not in it.
///
/// Properties:
/// * [verdict]
/// * [text]
/// * [slot] - Where the garment goes in an outfit; null when it has no place in one.
/// * [outfitCount] - Good outfits with the garment, at most outfitCap (capped: more).
/// * [outfitsCapped] - More than outfitCap: shown as \"20+\".
/// * [outfitCap]
/// * [outfits] - The best good outfits, the garment in each.
/// * [occasions] - The occasions the garment fits, with their good outfits.
/// * [missing] - The pieces the wardrobe lacks for any outfit with the garment.
/// * [similar] - Near-duplicates first.
/// * [sameKind] - Items of the garment's subcategory (of its category when the subcategory is not known).
/// * [colorFit]
/// * [style]
/// * [gaps]
/// * [balance]
@BuiltValue()
abstract class PurchaseCheckAdvice implements Built<PurchaseCheckAdvice, PurchaseCheckAdviceBuilder> {
  @BuiltValueField(wireName: r'verdict')
  PurchaseCheckVerdict get verdict;

  @BuiltValueField(wireName: r'text')
  PurchaseCheckText get text;

  /// Where the garment goes in an outfit; null when it has no place in one.
  @BuiltValueField(wireName: r'slot')
  PurchaseCheckAdviceSlotEnum? get slot;
  // enum slotEnum {  top,  bottom,  dress,  outerwear,  footwear,  accessory,  ,  };

  /// Good outfits with the garment, at most outfitCap (capped: more).
  @BuiltValueField(wireName: r'outfitCount')
  int get outfitCount;

  /// More than outfitCap: shown as \"20+\".
  @BuiltValueField(wireName: r'outfitsCapped')
  bool get outfitsCapped;

  @BuiltValueField(wireName: r'outfitCap')
  int get outfitCap;

  /// The best good outfits, the garment in each.
  @BuiltValueField(wireName: r'outfits')
  BuiltList<PurchaseCheckOutfit> get outfits;

  /// The occasions the garment fits, with their good outfits.
  @BuiltValueField(wireName: r'occasions')
  BuiltList<PurchaseCheckOccasion> get occasions;

  /// The pieces the wardrobe lacks for any outfit with the garment.
  @BuiltValueField(wireName: r'missing')
  BuiltList<PurchaseCheckAdviceMissingEnum> get missing;
  // enum missingEnum {  top,  bottom,  shoes,  };

  /// Near-duplicates first.
  @BuiltValueField(wireName: r'similar')
  BuiltList<PurchaseCheckSimilar> get similar;

  /// Items of the garment's subcategory (of its category when the subcategory is not known).
  @BuiltValueField(wireName: r'sameKind')
  int get sameKind;

  @BuiltValueField(wireName: r'colorFit')
  PurchaseCheckColorFit get colorFit;

  @BuiltValueField(wireName: r'style')
  PurchaseCheckStyle get style;

  @BuiltValueField(wireName: r'gaps')
  BuiltList<PurchaseCheckGap> get gaps;

  @BuiltValueField(wireName: r'balance')
  PurchaseCheckBalance? get balance;

  PurchaseCheckAdvice._();

  factory PurchaseCheckAdvice([void updates(PurchaseCheckAdviceBuilder b)]) = _$PurchaseCheckAdvice;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PurchaseCheckAdviceBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PurchaseCheckAdvice> get serializer => _$PurchaseCheckAdviceSerializer();
}

class _$PurchaseCheckAdviceSerializer implements PrimitiveSerializer<PurchaseCheckAdvice> {
  @override
  final Iterable<Type> types = const [PurchaseCheckAdvice, _$PurchaseCheckAdvice];

  @override
  final String wireName = r'PurchaseCheckAdvice';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PurchaseCheckAdvice object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'verdict';
    yield serializers.serialize(object.verdict, specifiedType: const FullType(PurchaseCheckVerdict));
    yield r'text';
    yield serializers.serialize(object.text, specifiedType: const FullType(PurchaseCheckText));
    yield r'slot';
    yield object.slot == null
        ? null
        : serializers.serialize(object.slot, specifiedType: const FullType.nullable(PurchaseCheckAdviceSlotEnum));
    yield r'outfitCount';
    yield serializers.serialize(object.outfitCount, specifiedType: const FullType(int));
    yield r'outfitsCapped';
    yield serializers.serialize(object.outfitsCapped, specifiedType: const FullType(bool));
    yield r'outfitCap';
    yield serializers.serialize(object.outfitCap, specifiedType: const FullType(int));
    yield r'outfits';
    yield serializers.serialize(
      object.outfits,
      specifiedType: const FullType(BuiltList, [FullType(PurchaseCheckOutfit)]),
    );
    yield r'occasions';
    yield serializers.serialize(
      object.occasions,
      specifiedType: const FullType(BuiltList, [FullType(PurchaseCheckOccasion)]),
    );
    yield r'missing';
    yield serializers.serialize(
      object.missing,
      specifiedType: const FullType(BuiltList, [FullType(PurchaseCheckAdviceMissingEnum)]),
    );
    yield r'similar';
    yield serializers.serialize(
      object.similar,
      specifiedType: const FullType(BuiltList, [FullType(PurchaseCheckSimilar)]),
    );
    yield r'sameKind';
    yield serializers.serialize(object.sameKind, specifiedType: const FullType(int));
    yield r'colorFit';
    yield serializers.serialize(object.colorFit, specifiedType: const FullType(PurchaseCheckColorFit));
    yield r'style';
    yield serializers.serialize(object.style, specifiedType: const FullType(PurchaseCheckStyle));
    yield r'gaps';
    yield serializers.serialize(object.gaps, specifiedType: const FullType(BuiltList, [FullType(PurchaseCheckGap)]));
    yield r'balance';
    yield object.balance == null
        ? null
        : serializers.serialize(object.balance, specifiedType: const FullType.nullable(PurchaseCheckBalance));
  }

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckAdvice object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PurchaseCheckAdviceBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'verdict':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(PurchaseCheckVerdict),
          ) as PurchaseCheckVerdict;
          result.verdict.replace(valueDes);
          break;
        case r'text':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType(PurchaseCheckText)) as PurchaseCheckText;
          result.text.replace(valueDes);
          break;
        case r'slot':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(PurchaseCheckAdviceSlotEnum),
          ) as PurchaseCheckAdviceSlotEnum?;
          if (valueDes == null) continue;
          result.slot = valueDes;
          break;
        case r'outfitCount':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.outfitCount = valueDes;
          break;
        case r'outfitsCapped':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.outfitsCapped = valueDes;
          break;
        case r'outfitCap':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.outfitCap = valueDes;
          break;
        case r'outfits':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(PurchaseCheckOutfit)]),
          ) as BuiltList<PurchaseCheckOutfit>;
          result.outfits.replace(valueDes);
          break;
        case r'occasions':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(PurchaseCheckOccasion)]),
          ) as BuiltList<PurchaseCheckOccasion>;
          result.occasions.replace(valueDes);
          break;
        case r'missing':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(PurchaseCheckAdviceMissingEnum)]),
          ) as BuiltList<PurchaseCheckAdviceMissingEnum>;
          result.missing.replace(valueDes);
          break;
        case r'similar':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(PurchaseCheckSimilar)]),
          ) as BuiltList<PurchaseCheckSimilar>;
          result.similar.replace(valueDes);
          break;
        case r'sameKind':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.sameKind = valueDes;
          break;
        case r'colorFit':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(PurchaseCheckColorFit),
          ) as PurchaseCheckColorFit;
          result.colorFit.replace(valueDes);
          break;
        case r'style':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType(PurchaseCheckStyle)) as PurchaseCheckStyle;
          result.style.replace(valueDes);
          break;
        case r'gaps':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(PurchaseCheckGap)]),
          ) as BuiltList<PurchaseCheckGap>;
          result.gaps.replace(valueDes);
          break;
        case r'balance':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(PurchaseCheckBalance),
          ) as PurchaseCheckBalance?;
          if (valueDes == null) continue;
          result.balance.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PurchaseCheckAdvice deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PurchaseCheckAdviceBuilder();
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

class PurchaseCheckAdviceSlotEnum extends EnumClass {
  /// Where the garment goes in an outfit; null when it has no place in one.
  @BuiltValueEnumConst(wireName: r'top')
  static const PurchaseCheckAdviceSlotEnum top = _$purchaseCheckAdviceSlotEnum_top;

  /// Where the garment goes in an outfit; null when it has no place in one.
  @BuiltValueEnumConst(wireName: r'bottom')
  static const PurchaseCheckAdviceSlotEnum bottom = _$purchaseCheckAdviceSlotEnum_bottom;

  /// Where the garment goes in an outfit; null when it has no place in one.
  @BuiltValueEnumConst(wireName: r'dress')
  static const PurchaseCheckAdviceSlotEnum dress = _$purchaseCheckAdviceSlotEnum_dress;

  /// Where the garment goes in an outfit; null when it has no place in one.
  @BuiltValueEnumConst(wireName: r'outerwear')
  static const PurchaseCheckAdviceSlotEnum outerwear = _$purchaseCheckAdviceSlotEnum_outerwear;

  /// Where the garment goes in an outfit; null when it has no place in one.
  @BuiltValueEnumConst(wireName: r'footwear')
  static const PurchaseCheckAdviceSlotEnum footwear = _$purchaseCheckAdviceSlotEnum_footwear;

  /// Where the garment goes in an outfit; null when it has no place in one.
  @BuiltValueEnumConst(wireName: r'accessory')
  static const PurchaseCheckAdviceSlotEnum accessory = _$purchaseCheckAdviceSlotEnum_accessory;

  /// Where the garment goes in an outfit; null when it has no place in one.
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PurchaseCheckAdviceSlotEnum unknownDefaultOpenApi = _$purchaseCheckAdviceSlotEnum_unknownDefaultOpenApi;

  static Serializer<PurchaseCheckAdviceSlotEnum> get serializer => _$purchaseCheckAdviceSlotEnumSerializer;

  const PurchaseCheckAdviceSlotEnum._(String name) : super(name);

  static BuiltSet<PurchaseCheckAdviceSlotEnum> get values => _$purchaseCheckAdviceSlotEnumValues;
  static PurchaseCheckAdviceSlotEnum valueOf(String name) => _$purchaseCheckAdviceSlotEnumValueOf(name);
}

class PurchaseCheckAdviceMissingEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'top')
  static const PurchaseCheckAdviceMissingEnum top = _$purchaseCheckAdviceMissingEnum_top;
  @BuiltValueEnumConst(wireName: r'bottom')
  static const PurchaseCheckAdviceMissingEnum bottom = _$purchaseCheckAdviceMissingEnum_bottom;
  @BuiltValueEnumConst(wireName: r'shoes')
  static const PurchaseCheckAdviceMissingEnum shoes = _$purchaseCheckAdviceMissingEnum_shoes;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PurchaseCheckAdviceMissingEnum unknownDefaultOpenApi =
      _$purchaseCheckAdviceMissingEnum_unknownDefaultOpenApi;

  static Serializer<PurchaseCheckAdviceMissingEnum> get serializer => _$purchaseCheckAdviceMissingEnumSerializer;

  const PurchaseCheckAdviceMissingEnum._(String name) : super(name);

  static BuiltSet<PurchaseCheckAdviceMissingEnum> get values => _$purchaseCheckAdviceMissingEnumValues;
  static PurchaseCheckAdviceMissingEnum valueOf(String name) => _$purchaseCheckAdviceMissingEnumValueOf(name);
}
