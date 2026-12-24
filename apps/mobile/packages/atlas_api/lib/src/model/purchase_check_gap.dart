//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'purchase_check_gap.g.dart';

/// PurchaseCheckGap
///
/// Properties:
/// * [kind] - missing_kind: a key kind the wardrobe has none of; season: one the current season lacks.
/// * [kinds]
@BuiltValue()
abstract class PurchaseCheckGap implements Built<PurchaseCheckGap, PurchaseCheckGapBuilder> {
  /// missing_kind: a key kind the wardrobe has none of; season: one the current season lacks.
  @BuiltValueField(wireName: r'kind')
  PurchaseCheckGapKindEnum get kind;
  // enum kindEnum {  missing_kind,  season,  };

  @BuiltValueField(wireName: r'kinds')
  BuiltList<PurchaseCheckGapKindsEnum> get kinds;
  // enum kindsEnum {  top,  bottom,  shoes,  outerwear,  };

  PurchaseCheckGap._();

  factory PurchaseCheckGap([void updates(PurchaseCheckGapBuilder b)]) = _$PurchaseCheckGap;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PurchaseCheckGapBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PurchaseCheckGap> get serializer => _$PurchaseCheckGapSerializer();
}

class _$PurchaseCheckGapSerializer implements PrimitiveSerializer<PurchaseCheckGap> {
  @override
  final Iterable<Type> types = const [PurchaseCheckGap, _$PurchaseCheckGap];

  @override
  final String wireName = r'PurchaseCheckGap';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PurchaseCheckGap object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'kind';
    yield serializers.serialize(object.kind, specifiedType: const FullType(PurchaseCheckGapKindEnum));
    yield r'kinds';
    yield serializers.serialize(
      object.kinds,
      specifiedType: const FullType(BuiltList, [FullType(PurchaseCheckGapKindsEnum)]),
    );
  }

  @override
  Object serialize(Serializers serializers, PurchaseCheckGap object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PurchaseCheckGapBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'kind':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(PurchaseCheckGapKindEnum),
          ) as PurchaseCheckGapKindEnum;
          result.kind = valueDes;
          break;
        case r'kinds':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(PurchaseCheckGapKindsEnum)]),
          ) as BuiltList<PurchaseCheckGapKindsEnum>;
          result.kinds.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PurchaseCheckGap deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PurchaseCheckGapBuilder();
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

class PurchaseCheckGapKindEnum extends EnumClass {
  /// missing_kind: a key kind the wardrobe has none of; season: one the current season lacks.
  @BuiltValueEnumConst(wireName: r'missing_kind')
  static const PurchaseCheckGapKindEnum missingKind = _$purchaseCheckGapKindEnum_missingKind;

  /// missing_kind: a key kind the wardrobe has none of; season: one the current season lacks.
  @BuiltValueEnumConst(wireName: r'season')
  static const PurchaseCheckGapKindEnum season = _$purchaseCheckGapKindEnum_season;

  /// missing_kind: a key kind the wardrobe has none of; season: one the current season lacks.
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PurchaseCheckGapKindEnum unknownDefaultOpenApi = _$purchaseCheckGapKindEnum_unknownDefaultOpenApi;

  static Serializer<PurchaseCheckGapKindEnum> get serializer => _$purchaseCheckGapKindEnumSerializer;

  const PurchaseCheckGapKindEnum._(String name) : super(name);

  static BuiltSet<PurchaseCheckGapKindEnum> get values => _$purchaseCheckGapKindEnumValues;
  static PurchaseCheckGapKindEnum valueOf(String name) => _$purchaseCheckGapKindEnumValueOf(name);
}

class PurchaseCheckGapKindsEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'top')
  static const PurchaseCheckGapKindsEnum top = _$purchaseCheckGapKindsEnum_top;
  @BuiltValueEnumConst(wireName: r'bottom')
  static const PurchaseCheckGapKindsEnum bottom = _$purchaseCheckGapKindsEnum_bottom;
  @BuiltValueEnumConst(wireName: r'shoes')
  static const PurchaseCheckGapKindsEnum shoes = _$purchaseCheckGapKindsEnum_shoes;
  @BuiltValueEnumConst(wireName: r'outerwear')
  static const PurchaseCheckGapKindsEnum outerwear = _$purchaseCheckGapKindsEnum_outerwear;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PurchaseCheckGapKindsEnum unknownDefaultOpenApi = _$purchaseCheckGapKindsEnum_unknownDefaultOpenApi;

  static Serializer<PurchaseCheckGapKindsEnum> get serializer => _$purchaseCheckGapKindsEnumSerializer;

  const PurchaseCheckGapKindsEnum._(String name) : super(name);

  static BuiltSet<PurchaseCheckGapKindsEnum> get values => _$purchaseCheckGapKindsEnumValues;
  static PurchaseCheckGapKindsEnum valueOf(String name) => _$purchaseCheckGapKindsEnumValueOf(name);
}
