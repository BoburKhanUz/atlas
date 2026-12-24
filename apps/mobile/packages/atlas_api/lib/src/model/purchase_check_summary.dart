//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/image_object.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'purchase_check_summary.g.dart';

/// One check in \"Oxirgi tekshiruvlar\"; level, levelLabel and name are null until it is ready.
///
/// Properties:
/// * [id]
/// * [state] - analysing: the analysis runs (poll); ready: garment and result are set; failed: the AI failed after the retries (POST .../retry); rejected: the photo is not one garment (delete it once the message is shown).
/// * [level]
/// * [levelLabel]
/// * [name]
/// * [image]
/// * [addedItemId]
/// * [createdAt]
/// * [expiresAt] - When the cleanup removes the check: 7 days after it was made, added or not (an added check's photo is the item's and stays with it).
@BuiltValue()
abstract class PurchaseCheckSummary implements Built<PurchaseCheckSummary, PurchaseCheckSummaryBuilder> {
  @BuiltValueField(wireName: r'id')
  String get id;

  /// analysing: the analysis runs (poll); ready: garment and result are set; failed: the AI failed after the retries (POST .../retry); rejected: the photo is not one garment (delete it once the message is shown).
  @BuiltValueField(wireName: r'state')
  PurchaseCheckSummaryStateEnum get state;
  // enum stateEnum {  analysing,  ready,  failed,  rejected,  };

  @BuiltValueField(wireName: r'level')
  PurchaseCheckSummaryLevelEnum? get level;
  // enum levelEnum {  worth_it,  think,  skip,  };

  @BuiltValueField(wireName: r'levelLabel')
  String? get levelLabel;

  @BuiltValueField(wireName: r'name')
  String? get name;

  @BuiltValueField(wireName: r'image')
  ImageObject get image;

  @BuiltValueField(wireName: r'addedItemId')
  String? get addedItemId;

  @BuiltValueField(wireName: r'createdAt')
  DateTime get createdAt;

  /// When the cleanup removes the check: 7 days after it was made, added or not (an added check's photo is the item's and stays with it).
  @BuiltValueField(wireName: r'expiresAt')
  DateTime get expiresAt;

  PurchaseCheckSummary._();

  factory PurchaseCheckSummary([void updates(PurchaseCheckSummaryBuilder b)]) = _$PurchaseCheckSummary;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PurchaseCheckSummaryBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PurchaseCheckSummary> get serializer => _$PurchaseCheckSummarySerializer();
}

class _$PurchaseCheckSummarySerializer implements PrimitiveSerializer<PurchaseCheckSummary> {
  @override
  final Iterable<Type> types = const [PurchaseCheckSummary, _$PurchaseCheckSummary];

  @override
  final String wireName = r'PurchaseCheckSummary';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PurchaseCheckSummary object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'id';
    yield serializers.serialize(object.id, specifiedType: const FullType(String));
    yield r'state';
    yield serializers.serialize(object.state, specifiedType: const FullType(PurchaseCheckSummaryStateEnum));
    yield r'level';
    yield object.level == null
        ? null
        : serializers.serialize(object.level, specifiedType: const FullType.nullable(PurchaseCheckSummaryLevelEnum));
    yield r'levelLabel';
    yield object.levelLabel == null
        ? null
        : serializers.serialize(object.levelLabel, specifiedType: const FullType.nullable(String));
    yield r'name';
    yield object.name == null
        ? null
        : serializers.serialize(object.name, specifiedType: const FullType.nullable(String));
    yield r'image';
    yield serializers.serialize(object.image, specifiedType: const FullType(ImageObject));
    yield r'addedItemId';
    yield object.addedItemId == null
        ? null
        : serializers.serialize(object.addedItemId, specifiedType: const FullType.nullable(String));
    yield r'createdAt';
    yield serializers.serialize(object.createdAt, specifiedType: const FullType(DateTime));
    yield r'expiresAt';
    yield serializers.serialize(object.expiresAt, specifiedType: const FullType(DateTime));
  }

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckSummary object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PurchaseCheckSummaryBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'id':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.id = valueDes;
          break;
        case r'state':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(PurchaseCheckSummaryStateEnum),
          ) as PurchaseCheckSummaryStateEnum;
          result.state = valueDes;
          break;
        case r'level':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(PurchaseCheckSummaryLevelEnum),
          ) as PurchaseCheckSummaryLevelEnum?;
          if (valueDes == null) continue;
          result.level = valueDes;
          break;
        case r'levelLabel':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.levelLabel = valueDes;
          break;
        case r'name':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.name = valueDes;
          break;
        case r'image':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(ImageObject)) as ImageObject;
          result.image.replace(valueDes);
          break;
        case r'addedItemId':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.addedItemId = valueDes;
          break;
        case r'createdAt':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(DateTime)) as DateTime;
          result.createdAt = valueDes;
          break;
        case r'expiresAt':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(DateTime)) as DateTime;
          result.expiresAt = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PurchaseCheckSummary deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PurchaseCheckSummaryBuilder();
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

class PurchaseCheckSummaryStateEnum extends EnumClass {
  /// analysing: the analysis runs (poll); ready: garment and result are set; failed: the AI failed after the retries (POST .../retry); rejected: the photo is not one garment (delete it once the message is shown).
  @BuiltValueEnumConst(wireName: r'analysing')
  static const PurchaseCheckSummaryStateEnum analysing = _$purchaseCheckSummaryStateEnum_analysing;

  /// analysing: the analysis runs (poll); ready: garment and result are set; failed: the AI failed after the retries (POST .../retry); rejected: the photo is not one garment (delete it once the message is shown).
  @BuiltValueEnumConst(wireName: r'ready')
  static const PurchaseCheckSummaryStateEnum ready = _$purchaseCheckSummaryStateEnum_ready;

  /// analysing: the analysis runs (poll); ready: garment and result are set; failed: the AI failed after the retries (POST .../retry); rejected: the photo is not one garment (delete it once the message is shown).
  @BuiltValueEnumConst(wireName: r'failed')
  static const PurchaseCheckSummaryStateEnum failed = _$purchaseCheckSummaryStateEnum_failed;

  /// analysing: the analysis runs (poll); ready: garment and result are set; failed: the AI failed after the retries (POST .../retry); rejected: the photo is not one garment (delete it once the message is shown).
  @BuiltValueEnumConst(wireName: r'rejected')
  static const PurchaseCheckSummaryStateEnum rejected = _$purchaseCheckSummaryStateEnum_rejected;

  /// analysing: the analysis runs (poll); ready: garment and result are set; failed: the AI failed after the retries (POST .../retry); rejected: the photo is not one garment (delete it once the message is shown).
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PurchaseCheckSummaryStateEnum unknownDefaultOpenApi =
      _$purchaseCheckSummaryStateEnum_unknownDefaultOpenApi;

  static Serializer<PurchaseCheckSummaryStateEnum> get serializer => _$purchaseCheckSummaryStateEnumSerializer;

  const PurchaseCheckSummaryStateEnum._(String name) : super(name);

  static BuiltSet<PurchaseCheckSummaryStateEnum> get values => _$purchaseCheckSummaryStateEnumValues;
  static PurchaseCheckSummaryStateEnum valueOf(String name) => _$purchaseCheckSummaryStateEnumValueOf(name);
}

class PurchaseCheckSummaryLevelEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'worth_it')
  static const PurchaseCheckSummaryLevelEnum worthIt = _$purchaseCheckSummaryLevelEnum_worthIt;
  @BuiltValueEnumConst(wireName: r'think')
  static const PurchaseCheckSummaryLevelEnum think = _$purchaseCheckSummaryLevelEnum_think;
  @BuiltValueEnumConst(wireName: r'skip')
  static const PurchaseCheckSummaryLevelEnum skip = _$purchaseCheckSummaryLevelEnum_skip;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PurchaseCheckSummaryLevelEnum unknownDefaultOpenApi =
      _$purchaseCheckSummaryLevelEnum_unknownDefaultOpenApi;

  static Serializer<PurchaseCheckSummaryLevelEnum> get serializer => _$purchaseCheckSummaryLevelEnumSerializer;

  const PurchaseCheckSummaryLevelEnum._(String name) : super(name);

  static BuiltSet<PurchaseCheckSummaryLevelEnum> get values => _$purchaseCheckSummaryLevelEnumValues;
  static PurchaseCheckSummaryLevelEnum valueOf(String name) => _$purchaseCheckSummaryLevelEnumValueOf(name);
}
