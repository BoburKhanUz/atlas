//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/correction_log_entry.dart';
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'purchase_check_garment.g.dart';

/// The checked garment's attributes, as the analysis found them and the user corrected them: catalog ids, as a wardrobe item's.
///
/// Properties:
/// * [name] - What was recognised, in words, in the request's language (e.g. \"Ko‘k jins shim\").
/// * [category]
/// * [subcategory]
/// * [colors]
/// * [pattern]
/// * [material]
/// * [sleeveLength]
/// * [fit]
/// * [style]
/// * [season]
/// * [gender]
/// * [formality]
/// * [confidences] - The presented confidences, as an item's (a value below 0.6 is shown with \"Tekshiring\").
/// * [wasCorrected]
/// * [correctionLog]
@BuiltValue()
abstract class PurchaseCheckGarment implements Built<PurchaseCheckGarment, PurchaseCheckGarmentBuilder> {
  /// What was recognised, in words, in the request's language (e.g. \"Ko‘k jins shim\").
  @BuiltValueField(wireName: r'name')
  String get name;

  @BuiltValueField(wireName: r'category')
  String get category;

  @BuiltValueField(wireName: r'subcategory')
  String? get subcategory;

  @BuiltValueField(wireName: r'colors')
  BuiltList<String> get colors;

  @BuiltValueField(wireName: r'pattern')
  String? get pattern;

  @BuiltValueField(wireName: r'material')
  String? get material;

  @BuiltValueField(wireName: r'sleeveLength')
  String? get sleeveLength;

  @BuiltValueField(wireName: r'fit')
  String? get fit;

  @BuiltValueField(wireName: r'style')
  String? get style;

  @BuiltValueField(wireName: r'season')
  BuiltList<String> get season;

  @BuiltValueField(wireName: r'gender')
  String? get gender;

  @BuiltValueField(wireName: r'formality')
  String? get formality;

  /// The presented confidences, as an item's (a value below 0.6 is shown with \"Tekshiring\").
  @BuiltValueField(wireName: r'confidences')
  BuiltMap<String, num> get confidences;

  @BuiltValueField(wireName: r'wasCorrected')
  bool get wasCorrected;

  @BuiltValueField(wireName: r'correctionLog')
  BuiltList<CorrectionLogEntry> get correctionLog;

  PurchaseCheckGarment._();

  factory PurchaseCheckGarment([void updates(PurchaseCheckGarmentBuilder b)]) = _$PurchaseCheckGarment;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PurchaseCheckGarmentBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PurchaseCheckGarment> get serializer => _$PurchaseCheckGarmentSerializer();
}

class _$PurchaseCheckGarmentSerializer implements PrimitiveSerializer<PurchaseCheckGarment> {
  @override
  final Iterable<Type> types = const [PurchaseCheckGarment, _$PurchaseCheckGarment];

  @override
  final String wireName = r'PurchaseCheckGarment';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PurchaseCheckGarment object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'name';
    yield serializers.serialize(object.name, specifiedType: const FullType(String));
    yield r'category';
    yield serializers.serialize(object.category, specifiedType: const FullType(String));
    yield r'subcategory';
    yield object.subcategory == null
        ? null
        : serializers.serialize(object.subcategory, specifiedType: const FullType.nullable(String));
    yield r'colors';
    yield serializers.serialize(object.colors, specifiedType: const FullType(BuiltList, [FullType(String)]));
    yield r'pattern';
    yield object.pattern == null
        ? null
        : serializers.serialize(object.pattern, specifiedType: const FullType.nullable(String));
    yield r'material';
    yield object.material == null
        ? null
        : serializers.serialize(object.material, specifiedType: const FullType.nullable(String));
    yield r'sleeveLength';
    yield object.sleeveLength == null
        ? null
        : serializers.serialize(object.sleeveLength, specifiedType: const FullType.nullable(String));
    yield r'fit';
    yield object.fit == null ? null : serializers.serialize(object.fit, specifiedType: const FullType.nullable(String));
    yield r'style';
    yield object.style == null
        ? null
        : serializers.serialize(object.style, specifiedType: const FullType.nullable(String));
    yield r'season';
    yield serializers.serialize(object.season, specifiedType: const FullType(BuiltList, [FullType(String)]));
    yield r'gender';
    yield object.gender == null
        ? null
        : serializers.serialize(object.gender, specifiedType: const FullType.nullable(String));
    yield r'formality';
    yield object.formality == null
        ? null
        : serializers.serialize(object.formality, specifiedType: const FullType.nullable(String));
    yield r'confidences';
    yield serializers.serialize(
      object.confidences,
      specifiedType: const FullType(BuiltMap, [FullType(String), FullType(num)]),
    );
    yield r'wasCorrected';
    yield serializers.serialize(object.wasCorrected, specifiedType: const FullType(bool));
    yield r'correctionLog';
    yield serializers.serialize(
      object.correctionLog,
      specifiedType: const FullType(BuiltList, [FullType(CorrectionLogEntry)]),
    );
  }

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckGarment object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PurchaseCheckGarmentBuilder result,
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
        case r'category':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.category = valueDes;
          break;
        case r'subcategory':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.subcategory = valueDes;
          break;
        case r'colors':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(String)]),
          ) as BuiltList<String>;
          result.colors.replace(valueDes);
          break;
        case r'pattern':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.pattern = valueDes;
          break;
        case r'material':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.material = valueDes;
          break;
        case r'sleeveLength':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.sleeveLength = valueDes;
          break;
        case r'fit':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.fit = valueDes;
          break;
        case r'style':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.style = valueDes;
          break;
        case r'season':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(String)]),
          ) as BuiltList<String>;
          result.season.replace(valueDes);
          break;
        case r'gender':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.gender = valueDes;
          break;
        case r'formality':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.formality = valueDes;
          break;
        case r'confidences':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltMap, [FullType(String), FullType(num)]),
          ) as BuiltMap<String, num>;
          result.confidences.replace(valueDes);
          break;
        case r'wasCorrected':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.wasCorrected = valueDes;
          break;
        case r'correctionLog':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(CorrectionLogEntry)]),
          ) as BuiltList<CorrectionLogEntry>;
          result.correctionLog.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PurchaseCheckGarment deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PurchaseCheckGarmentBuilder();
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
