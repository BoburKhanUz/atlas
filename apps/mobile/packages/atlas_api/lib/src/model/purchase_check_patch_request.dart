//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'purchase_check_patch_request.g.dart';

/// A correction of the checked garment (the item correction's rules, for these four attributes only); every member optional, subcategory and pattern may be null (cleared). The result is worked out again at once; no AI is called.
///
/// Properties:
/// * [category] - The checked garment's category.
/// * [subcategory]
/// * [colors] - The checked garment's colours, the main one first.
/// * [pattern]
@BuiltValue()
abstract class PurchaseCheckPatchRequest implements Built<PurchaseCheckPatchRequest, PurchaseCheckPatchRequestBuilder> {
  /// The checked garment's category.
  @BuiltValueField(wireName: r'category')
  PurchaseCheckPatchRequestCategoryEnum? get category;
  // enum categoryEnum {  outerwear,  shirt,  pants,  dress,  shoes,  bag,  accessory,  };

  @BuiltValueField(wireName: r'subcategory')
  PurchaseCheckPatchRequestSubcategoryEnum? get subcategory;
  // enum subcategoryEnum {  jacket,  blazer,  coat,  windbreaker,  tshirt,  oxford_shirt,  polo,  blouse,  knit,  jeans,  chinos,  trousers,  shorts,  casual_dress,  evening_dress,  midi_dress,  sneakers,  loafers,  oxford_shoes,  boots,  sandals,  tote,  backpack,  crossbody,  clutch,  belt,  scarf,  hat,  watch,  sunglasses,  };

  /// The checked garment's colours, the main one first.
  @BuiltValueField(wireName: r'colors')
  BuiltList<PurchaseCheckPatchRequestColorsEnum>? get colors;
  // enum colorsEnum {  white,  black,  beige,  gray,  navy,  blue,  light_blue,  green,  olive,  khaki,  brown,  tan,  red,  burgundy,  pink,  orange,  yellow,  purple,  teal,  cream,  ivory,  rust,  mustard,  };

  @BuiltValueField(wireName: r'pattern')
  PurchaseCheckPatchRequestPatternEnum? get pattern;
  // enum patternEnum {  solid,  striped,  checked,  plaid,  floral,  graphic,  color_block,  denim,  };

  PurchaseCheckPatchRequest._();

  factory PurchaseCheckPatchRequest([void updates(PurchaseCheckPatchRequestBuilder b)]) = _$PurchaseCheckPatchRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PurchaseCheckPatchRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PurchaseCheckPatchRequest> get serializer => _$PurchaseCheckPatchRequestSerializer();
}

class _$PurchaseCheckPatchRequestSerializer implements PrimitiveSerializer<PurchaseCheckPatchRequest> {
  @override
  final Iterable<Type> types = const [PurchaseCheckPatchRequest, _$PurchaseCheckPatchRequest];

  @override
  final String wireName = r'PurchaseCheckPatchRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PurchaseCheckPatchRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    if (object.category != null) {
      yield r'category';
      yield serializers.serialize(
        object.category,
        specifiedType: const FullType(PurchaseCheckPatchRequestCategoryEnum),
      );
    }
    if (object.subcategory != null) {
      yield r'subcategory';
      yield serializers.serialize(
        object.subcategory,
        specifiedType: const FullType.nullable(PurchaseCheckPatchRequestSubcategoryEnum),
      );
    }
    if (object.colors != null) {
      yield r'colors';
      yield serializers.serialize(
        object.colors,
        specifiedType: const FullType(BuiltList, [FullType(PurchaseCheckPatchRequestColorsEnum)]),
      );
    }
    if (object.pattern != null) {
      yield r'pattern';
      yield serializers.serialize(
        object.pattern,
        specifiedType: const FullType.nullable(PurchaseCheckPatchRequestPatternEnum),
      );
    }
  }

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckPatchRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PurchaseCheckPatchRequestBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'category':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(PurchaseCheckPatchRequestCategoryEnum),
          ) as PurchaseCheckPatchRequestCategoryEnum;
          result.category = valueDes;
          break;
        case r'subcategory':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(PurchaseCheckPatchRequestSubcategoryEnum),
          ) as PurchaseCheckPatchRequestSubcategoryEnum?;
          if (valueDes == null) continue;
          result.subcategory = valueDes;
          break;
        case r'colors':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(PurchaseCheckPatchRequestColorsEnum)]),
          ) as BuiltList<PurchaseCheckPatchRequestColorsEnum>;
          result.colors.replace(valueDes);
          break;
        case r'pattern':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(PurchaseCheckPatchRequestPatternEnum),
          ) as PurchaseCheckPatchRequestPatternEnum?;
          if (valueDes == null) continue;
          result.pattern = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PurchaseCheckPatchRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PurchaseCheckPatchRequestBuilder();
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

class PurchaseCheckPatchRequestCategoryEnum extends EnumClass {
  /// The checked garment's category.
  @BuiltValueEnumConst(wireName: r'outerwear')
  static const PurchaseCheckPatchRequestCategoryEnum outerwear = _$purchaseCheckPatchRequestCategoryEnum_outerwear;

  /// The checked garment's category.
  @BuiltValueEnumConst(wireName: r'shirt')
  static const PurchaseCheckPatchRequestCategoryEnum shirt = _$purchaseCheckPatchRequestCategoryEnum_shirt;

  /// The checked garment's category.
  @BuiltValueEnumConst(wireName: r'pants')
  static const PurchaseCheckPatchRequestCategoryEnum pants = _$purchaseCheckPatchRequestCategoryEnum_pants;

  /// The checked garment's category.
  @BuiltValueEnumConst(wireName: r'dress')
  static const PurchaseCheckPatchRequestCategoryEnum dress = _$purchaseCheckPatchRequestCategoryEnum_dress;

  /// The checked garment's category.
  @BuiltValueEnumConst(wireName: r'shoes')
  static const PurchaseCheckPatchRequestCategoryEnum shoes = _$purchaseCheckPatchRequestCategoryEnum_shoes;

  /// The checked garment's category.
  @BuiltValueEnumConst(wireName: r'bag')
  static const PurchaseCheckPatchRequestCategoryEnum bag = _$purchaseCheckPatchRequestCategoryEnum_bag;

  /// The checked garment's category.
  @BuiltValueEnumConst(wireName: r'accessory')
  static const PurchaseCheckPatchRequestCategoryEnum accessory = _$purchaseCheckPatchRequestCategoryEnum_accessory;

  /// The checked garment's category.
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PurchaseCheckPatchRequestCategoryEnum unknownDefaultOpenApi =
      _$purchaseCheckPatchRequestCategoryEnum_unknownDefaultOpenApi;

  static Serializer<PurchaseCheckPatchRequestCategoryEnum> get serializer =>
      _$purchaseCheckPatchRequestCategoryEnumSerializer;

  const PurchaseCheckPatchRequestCategoryEnum._(String name) : super(name);

  static BuiltSet<PurchaseCheckPatchRequestCategoryEnum> get values => _$purchaseCheckPatchRequestCategoryEnumValues;
  static PurchaseCheckPatchRequestCategoryEnum valueOf(String name) =>
      _$purchaseCheckPatchRequestCategoryEnumValueOf(name);
}

class PurchaseCheckPatchRequestSubcategoryEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'jacket')
  static const PurchaseCheckPatchRequestSubcategoryEnum jacket = _$purchaseCheckPatchRequestSubcategoryEnum_jacket;
  @BuiltValueEnumConst(wireName: r'blazer')
  static const PurchaseCheckPatchRequestSubcategoryEnum blazer = _$purchaseCheckPatchRequestSubcategoryEnum_blazer;
  @BuiltValueEnumConst(wireName: r'coat')
  static const PurchaseCheckPatchRequestSubcategoryEnum coat = _$purchaseCheckPatchRequestSubcategoryEnum_coat;
  @BuiltValueEnumConst(wireName: r'windbreaker')
  static const PurchaseCheckPatchRequestSubcategoryEnum windbreaker =
      _$purchaseCheckPatchRequestSubcategoryEnum_windbreaker;
  @BuiltValueEnumConst(wireName: r'tshirt')
  static const PurchaseCheckPatchRequestSubcategoryEnum tshirt = _$purchaseCheckPatchRequestSubcategoryEnum_tshirt;
  @BuiltValueEnumConst(wireName: r'oxford_shirt')
  static const PurchaseCheckPatchRequestSubcategoryEnum oxfordShirt =
      _$purchaseCheckPatchRequestSubcategoryEnum_oxfordShirt;
  @BuiltValueEnumConst(wireName: r'polo')
  static const PurchaseCheckPatchRequestSubcategoryEnum polo = _$purchaseCheckPatchRequestSubcategoryEnum_polo;
  @BuiltValueEnumConst(wireName: r'blouse')
  static const PurchaseCheckPatchRequestSubcategoryEnum blouse = _$purchaseCheckPatchRequestSubcategoryEnum_blouse;
  @BuiltValueEnumConst(wireName: r'knit')
  static const PurchaseCheckPatchRequestSubcategoryEnum knit = _$purchaseCheckPatchRequestSubcategoryEnum_knit;
  @BuiltValueEnumConst(wireName: r'jeans')
  static const PurchaseCheckPatchRequestSubcategoryEnum jeans = _$purchaseCheckPatchRequestSubcategoryEnum_jeans;
  @BuiltValueEnumConst(wireName: r'chinos')
  static const PurchaseCheckPatchRequestSubcategoryEnum chinos = _$purchaseCheckPatchRequestSubcategoryEnum_chinos;
  @BuiltValueEnumConst(wireName: r'trousers')
  static const PurchaseCheckPatchRequestSubcategoryEnum trousers = _$purchaseCheckPatchRequestSubcategoryEnum_trousers;
  @BuiltValueEnumConst(wireName: r'shorts')
  static const PurchaseCheckPatchRequestSubcategoryEnum shorts = _$purchaseCheckPatchRequestSubcategoryEnum_shorts;
  @BuiltValueEnumConst(wireName: r'casual_dress')
  static const PurchaseCheckPatchRequestSubcategoryEnum casualDress =
      _$purchaseCheckPatchRequestSubcategoryEnum_casualDress;
  @BuiltValueEnumConst(wireName: r'evening_dress')
  static const PurchaseCheckPatchRequestSubcategoryEnum eveningDress =
      _$purchaseCheckPatchRequestSubcategoryEnum_eveningDress;
  @BuiltValueEnumConst(wireName: r'midi_dress')
  static const PurchaseCheckPatchRequestSubcategoryEnum midiDress =
      _$purchaseCheckPatchRequestSubcategoryEnum_midiDress;
  @BuiltValueEnumConst(wireName: r'sneakers')
  static const PurchaseCheckPatchRequestSubcategoryEnum sneakers = _$purchaseCheckPatchRequestSubcategoryEnum_sneakers;
  @BuiltValueEnumConst(wireName: r'loafers')
  static const PurchaseCheckPatchRequestSubcategoryEnum loafers = _$purchaseCheckPatchRequestSubcategoryEnum_loafers;
  @BuiltValueEnumConst(wireName: r'oxford_shoes')
  static const PurchaseCheckPatchRequestSubcategoryEnum oxfordShoes =
      _$purchaseCheckPatchRequestSubcategoryEnum_oxfordShoes;
  @BuiltValueEnumConst(wireName: r'boots')
  static const PurchaseCheckPatchRequestSubcategoryEnum boots = _$purchaseCheckPatchRequestSubcategoryEnum_boots;
  @BuiltValueEnumConst(wireName: r'sandals')
  static const PurchaseCheckPatchRequestSubcategoryEnum sandals = _$purchaseCheckPatchRequestSubcategoryEnum_sandals;
  @BuiltValueEnumConst(wireName: r'tote')
  static const PurchaseCheckPatchRequestSubcategoryEnum tote = _$purchaseCheckPatchRequestSubcategoryEnum_tote;
  @BuiltValueEnumConst(wireName: r'backpack')
  static const PurchaseCheckPatchRequestSubcategoryEnum backpack = _$purchaseCheckPatchRequestSubcategoryEnum_backpack;
  @BuiltValueEnumConst(wireName: r'crossbody')
  static const PurchaseCheckPatchRequestSubcategoryEnum crossbody =
      _$purchaseCheckPatchRequestSubcategoryEnum_crossbody;
  @BuiltValueEnumConst(wireName: r'clutch')
  static const PurchaseCheckPatchRequestSubcategoryEnum clutch = _$purchaseCheckPatchRequestSubcategoryEnum_clutch;
  @BuiltValueEnumConst(wireName: r'belt')
  static const PurchaseCheckPatchRequestSubcategoryEnum belt = _$purchaseCheckPatchRequestSubcategoryEnum_belt;
  @BuiltValueEnumConst(wireName: r'scarf')
  static const PurchaseCheckPatchRequestSubcategoryEnum scarf = _$purchaseCheckPatchRequestSubcategoryEnum_scarf;
  @BuiltValueEnumConst(wireName: r'hat')
  static const PurchaseCheckPatchRequestSubcategoryEnum hat = _$purchaseCheckPatchRequestSubcategoryEnum_hat;
  @BuiltValueEnumConst(wireName: r'watch')
  static const PurchaseCheckPatchRequestSubcategoryEnum watch = _$purchaseCheckPatchRequestSubcategoryEnum_watch;
  @BuiltValueEnumConst(wireName: r'sunglasses')
  static const PurchaseCheckPatchRequestSubcategoryEnum sunglasses =
      _$purchaseCheckPatchRequestSubcategoryEnum_sunglasses;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PurchaseCheckPatchRequestSubcategoryEnum unknownDefaultOpenApi =
      _$purchaseCheckPatchRequestSubcategoryEnum_unknownDefaultOpenApi;

  static Serializer<PurchaseCheckPatchRequestSubcategoryEnum> get serializer =>
      _$purchaseCheckPatchRequestSubcategoryEnumSerializer;

  const PurchaseCheckPatchRequestSubcategoryEnum._(String name) : super(name);

  static BuiltSet<PurchaseCheckPatchRequestSubcategoryEnum> get values =>
      _$purchaseCheckPatchRequestSubcategoryEnumValues;
  static PurchaseCheckPatchRequestSubcategoryEnum valueOf(String name) =>
      _$purchaseCheckPatchRequestSubcategoryEnumValueOf(name);
}

class PurchaseCheckPatchRequestColorsEnum extends EnumClass {
  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'white')
  static const PurchaseCheckPatchRequestColorsEnum white = _$purchaseCheckPatchRequestColorsEnum_white;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'black')
  static const PurchaseCheckPatchRequestColorsEnum black = _$purchaseCheckPatchRequestColorsEnum_black;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'beige')
  static const PurchaseCheckPatchRequestColorsEnum beige = _$purchaseCheckPatchRequestColorsEnum_beige;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'gray')
  static const PurchaseCheckPatchRequestColorsEnum gray = _$purchaseCheckPatchRequestColorsEnum_gray;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'navy')
  static const PurchaseCheckPatchRequestColorsEnum navy = _$purchaseCheckPatchRequestColorsEnum_navy;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'blue')
  static const PurchaseCheckPatchRequestColorsEnum blue = _$purchaseCheckPatchRequestColorsEnum_blue;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'light_blue')
  static const PurchaseCheckPatchRequestColorsEnum lightBlue = _$purchaseCheckPatchRequestColorsEnum_lightBlue;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'green')
  static const PurchaseCheckPatchRequestColorsEnum green = _$purchaseCheckPatchRequestColorsEnum_green;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'olive')
  static const PurchaseCheckPatchRequestColorsEnum olive = _$purchaseCheckPatchRequestColorsEnum_olive;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'khaki')
  static const PurchaseCheckPatchRequestColorsEnum khaki = _$purchaseCheckPatchRequestColorsEnum_khaki;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'brown')
  static const PurchaseCheckPatchRequestColorsEnum brown = _$purchaseCheckPatchRequestColorsEnum_brown;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'tan')
  static const PurchaseCheckPatchRequestColorsEnum tan = _$purchaseCheckPatchRequestColorsEnum_tan;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'red')
  static const PurchaseCheckPatchRequestColorsEnum red = _$purchaseCheckPatchRequestColorsEnum_red;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'burgundy')
  static const PurchaseCheckPatchRequestColorsEnum burgundy = _$purchaseCheckPatchRequestColorsEnum_burgundy;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'pink')
  static const PurchaseCheckPatchRequestColorsEnum pink = _$purchaseCheckPatchRequestColorsEnum_pink;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'orange')
  static const PurchaseCheckPatchRequestColorsEnum orange = _$purchaseCheckPatchRequestColorsEnum_orange;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'yellow')
  static const PurchaseCheckPatchRequestColorsEnum yellow = _$purchaseCheckPatchRequestColorsEnum_yellow;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'purple')
  static const PurchaseCheckPatchRequestColorsEnum purple = _$purchaseCheckPatchRequestColorsEnum_purple;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'teal')
  static const PurchaseCheckPatchRequestColorsEnum teal = _$purchaseCheckPatchRequestColorsEnum_teal;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'cream')
  static const PurchaseCheckPatchRequestColorsEnum cream = _$purchaseCheckPatchRequestColorsEnum_cream;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'ivory')
  static const PurchaseCheckPatchRequestColorsEnum ivory = _$purchaseCheckPatchRequestColorsEnum_ivory;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'rust')
  static const PurchaseCheckPatchRequestColorsEnum rust = _$purchaseCheckPatchRequestColorsEnum_rust;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'mustard')
  static const PurchaseCheckPatchRequestColorsEnum mustard = _$purchaseCheckPatchRequestColorsEnum_mustard;

  /// A colour of the checked garment.
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PurchaseCheckPatchRequestColorsEnum unknownDefaultOpenApi =
      _$purchaseCheckPatchRequestColorsEnum_unknownDefaultOpenApi;

  static Serializer<PurchaseCheckPatchRequestColorsEnum> get serializer =>
      _$purchaseCheckPatchRequestColorsEnumSerializer;

  const PurchaseCheckPatchRequestColorsEnum._(String name) : super(name);

  static BuiltSet<PurchaseCheckPatchRequestColorsEnum> get values => _$purchaseCheckPatchRequestColorsEnumValues;
  static PurchaseCheckPatchRequestColorsEnum valueOf(String name) => _$purchaseCheckPatchRequestColorsEnumValueOf(name);
}

class PurchaseCheckPatchRequestPatternEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'solid')
  static const PurchaseCheckPatchRequestPatternEnum solid = _$purchaseCheckPatchRequestPatternEnum_solid;
  @BuiltValueEnumConst(wireName: r'striped')
  static const PurchaseCheckPatchRequestPatternEnum striped = _$purchaseCheckPatchRequestPatternEnum_striped;
  @BuiltValueEnumConst(wireName: r'checked')
  static const PurchaseCheckPatchRequestPatternEnum checked = _$purchaseCheckPatchRequestPatternEnum_checked;
  @BuiltValueEnumConst(wireName: r'plaid')
  static const PurchaseCheckPatchRequestPatternEnum plaid = _$purchaseCheckPatchRequestPatternEnum_plaid;
  @BuiltValueEnumConst(wireName: r'floral')
  static const PurchaseCheckPatchRequestPatternEnum floral = _$purchaseCheckPatchRequestPatternEnum_floral;
  @BuiltValueEnumConst(wireName: r'graphic')
  static const PurchaseCheckPatchRequestPatternEnum graphic = _$purchaseCheckPatchRequestPatternEnum_graphic;
  @BuiltValueEnumConst(wireName: r'color_block')
  static const PurchaseCheckPatchRequestPatternEnum colorBlock = _$purchaseCheckPatchRequestPatternEnum_colorBlock;
  @BuiltValueEnumConst(wireName: r'denim')
  static const PurchaseCheckPatchRequestPatternEnum denim = _$purchaseCheckPatchRequestPatternEnum_denim;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PurchaseCheckPatchRequestPatternEnum unknownDefaultOpenApi =
      _$purchaseCheckPatchRequestPatternEnum_unknownDefaultOpenApi;

  static Serializer<PurchaseCheckPatchRequestPatternEnum> get serializer =>
      _$purchaseCheckPatchRequestPatternEnumSerializer;

  const PurchaseCheckPatchRequestPatternEnum._(String name) : super(name);

  static BuiltSet<PurchaseCheckPatchRequestPatternEnum> get values => _$purchaseCheckPatchRequestPatternEnumValues;
  static PurchaseCheckPatchRequestPatternEnum valueOf(String name) =>
      _$purchaseCheckPatchRequestPatternEnumValueOf(name);
}
