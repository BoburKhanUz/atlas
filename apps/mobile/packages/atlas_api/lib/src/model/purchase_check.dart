//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/purchase_check_advice.dart';
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/purchase_check_garment.dart';
import 'package:atlas_api/src/model/image_object.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'purchase_check.g.dart';

/// A purchase check (Xarid tekshiruvi, docs/plan/BA2.md): one photo of a garment the user thinks of buying, its analysis and its result. It is never a wardrobe item until \"Sotib oldim\" (POST .../wardrobe); kept 7 days (expiresAt), added or not.
///
/// Properties:
/// * [id]
/// * [state] - analysing: the analysis runs (poll); ready: garment and result are set; failed: the AI failed after the retries (POST .../retry); rejected: the photo is not one garment (delete it once the message is shown).
/// * [reason]
/// * [message]
/// * [image]
/// * [garment]
/// * [result]
/// * [addedItemId]
/// * [createdAt]
/// * [updatedAt]
/// * [expiresAt] - When the cleanup removes the check: 7 days after it was made, added or not (an added check's photo is the item's and stays with it).
@BuiltValue()
abstract class PurchaseCheck implements Built<PurchaseCheck, PurchaseCheckBuilder> {
  @BuiltValueField(wireName: r'id')
  String get id;

  /// analysing: the analysis runs (poll); ready: garment and result are set; failed: the AI failed after the retries (POST .../retry); rejected: the photo is not one garment (delete it once the message is shown).
  @BuiltValueField(wireName: r'state')
  PurchaseCheckStateEnum get state;
  // enum stateEnum {  analysing,  ready,  failed,  rejected,  };

  @BuiltValueField(wireName: r'reason')
  PurchaseCheckReasonEnum? get reason;
  // enum reasonEnum {  ai_unavailable,  multiple_garments,  no_garment,  unclear,  image_rejected,  };

  @BuiltValueField(wireName: r'message')
  String? get message;

  @BuiltValueField(wireName: r'image')
  ImageObject get image;

  @BuiltValueField(wireName: r'garment')
  PurchaseCheckGarment? get garment;

  @BuiltValueField(wireName: r'result')
  PurchaseCheckAdvice? get result;

  @BuiltValueField(wireName: r'addedItemId')
  String? get addedItemId;

  @BuiltValueField(wireName: r'createdAt')
  DateTime get createdAt;

  @BuiltValueField(wireName: r'updatedAt')
  DateTime get updatedAt;

  /// When the cleanup removes the check: 7 days after it was made, added or not (an added check's photo is the item's and stays with it).
  @BuiltValueField(wireName: r'expiresAt')
  DateTime get expiresAt;

  PurchaseCheck._();

  factory PurchaseCheck([void updates(PurchaseCheckBuilder b)]) = _$PurchaseCheck;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PurchaseCheckBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PurchaseCheck> get serializer => _$PurchaseCheckSerializer();
}

class _$PurchaseCheckSerializer implements PrimitiveSerializer<PurchaseCheck> {
  @override
  final Iterable<Type> types = const [PurchaseCheck, _$PurchaseCheck];

  @override
  final String wireName = r'PurchaseCheck';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PurchaseCheck object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'id';
    yield serializers.serialize(object.id, specifiedType: const FullType(String));
    yield r'state';
    yield serializers.serialize(object.state, specifiedType: const FullType(PurchaseCheckStateEnum));
    yield r'reason';
    yield object.reason == null
        ? null
        : serializers.serialize(object.reason, specifiedType: const FullType.nullable(PurchaseCheckReasonEnum));
    yield r'message';
    yield object.message == null
        ? null
        : serializers.serialize(object.message, specifiedType: const FullType.nullable(String));
    yield r'image';
    yield serializers.serialize(object.image, specifiedType: const FullType(ImageObject));
    yield r'garment';
    yield object.garment == null
        ? null
        : serializers.serialize(object.garment, specifiedType: const FullType.nullable(PurchaseCheckGarment));
    yield r'result';
    yield object.result == null
        ? null
        : serializers.serialize(object.result, specifiedType: const FullType.nullable(PurchaseCheckAdvice));
    yield r'addedItemId';
    yield object.addedItemId == null
        ? null
        : serializers.serialize(object.addedItemId, specifiedType: const FullType.nullable(String));
    yield r'createdAt';
    yield serializers.serialize(object.createdAt, specifiedType: const FullType(DateTime));
    yield r'updatedAt';
    yield serializers.serialize(object.updatedAt, specifiedType: const FullType(DateTime));
    yield r'expiresAt';
    yield serializers.serialize(object.expiresAt, specifiedType: const FullType(DateTime));
  }

  @override
  Object serialize(Serializers serializers, PurchaseCheck object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PurchaseCheckBuilder result,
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
            specifiedType: const FullType(PurchaseCheckStateEnum),
          ) as PurchaseCheckStateEnum;
          result.state = valueDes;
          break;
        case r'reason':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(PurchaseCheckReasonEnum),
          ) as PurchaseCheckReasonEnum?;
          if (valueDes == null) continue;
          result.reason = valueDes;
          break;
        case r'message':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.message = valueDes;
          break;
        case r'image':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(ImageObject)) as ImageObject;
          result.image.replace(valueDes);
          break;
        case r'garment':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(PurchaseCheckGarment),
          ) as PurchaseCheckGarment?;
          if (valueDes == null) continue;
          result.garment.replace(valueDes);
          break;
        case r'result':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(PurchaseCheckAdvice),
          ) as PurchaseCheckAdvice?;
          if (valueDes == null) continue;
          result.result.replace(valueDes);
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
        case r'updatedAt':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(DateTime)) as DateTime;
          result.updatedAt = valueDes;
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
  PurchaseCheck deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PurchaseCheckBuilder();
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

class PurchaseCheckStateEnum extends EnumClass {
  /// analysing: the analysis runs (poll); ready: garment and result are set; failed: the AI failed after the retries (POST .../retry); rejected: the photo is not one garment (delete it once the message is shown).
  @BuiltValueEnumConst(wireName: r'analysing')
  static const PurchaseCheckStateEnum analysing = _$purchaseCheckStateEnum_analysing;

  /// analysing: the analysis runs (poll); ready: garment and result are set; failed: the AI failed after the retries (POST .../retry); rejected: the photo is not one garment (delete it once the message is shown).
  @BuiltValueEnumConst(wireName: r'ready')
  static const PurchaseCheckStateEnum ready = _$purchaseCheckStateEnum_ready;

  /// analysing: the analysis runs (poll); ready: garment and result are set; failed: the AI failed after the retries (POST .../retry); rejected: the photo is not one garment (delete it once the message is shown).
  @BuiltValueEnumConst(wireName: r'failed')
  static const PurchaseCheckStateEnum failed = _$purchaseCheckStateEnum_failed;

  /// analysing: the analysis runs (poll); ready: garment and result are set; failed: the AI failed after the retries (POST .../retry); rejected: the photo is not one garment (delete it once the message is shown).
  @BuiltValueEnumConst(wireName: r'rejected')
  static const PurchaseCheckStateEnum rejected = _$purchaseCheckStateEnum_rejected;

  /// analysing: the analysis runs (poll); ready: garment and result are set; failed: the AI failed after the retries (POST .../retry); rejected: the photo is not one garment (delete it once the message is shown).
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PurchaseCheckStateEnum unknownDefaultOpenApi = _$purchaseCheckStateEnum_unknownDefaultOpenApi;

  static Serializer<PurchaseCheckStateEnum> get serializer => _$purchaseCheckStateEnumSerializer;

  const PurchaseCheckStateEnum._(String name) : super(name);

  static BuiltSet<PurchaseCheckStateEnum> get values => _$purchaseCheckStateEnumValues;
  static PurchaseCheckStateEnum valueOf(String name) => _$purchaseCheckStateEnumValueOf(name);
}

class PurchaseCheckReasonEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'ai_unavailable')
  static const PurchaseCheckReasonEnum aiUnavailable = _$purchaseCheckReasonEnum_aiUnavailable;
  @BuiltValueEnumConst(wireName: r'multiple_garments')
  static const PurchaseCheckReasonEnum multipleGarments = _$purchaseCheckReasonEnum_multipleGarments;
  @BuiltValueEnumConst(wireName: r'no_garment')
  static const PurchaseCheckReasonEnum noGarment = _$purchaseCheckReasonEnum_noGarment;
  @BuiltValueEnumConst(wireName: r'unclear')
  static const PurchaseCheckReasonEnum unclear = _$purchaseCheckReasonEnum_unclear;
  @BuiltValueEnumConst(wireName: r'image_rejected')
  static const PurchaseCheckReasonEnum imageRejected = _$purchaseCheckReasonEnum_imageRejected;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PurchaseCheckReasonEnum unknownDefaultOpenApi = _$purchaseCheckReasonEnum_unknownDefaultOpenApi;

  static Serializer<PurchaseCheckReasonEnum> get serializer => _$purchaseCheckReasonEnumSerializer;

  const PurchaseCheckReasonEnum._(String name) : super(name);

  static BuiltSet<PurchaseCheckReasonEnum> get values => _$purchaseCheckReasonEnumValues;
  static PurchaseCheckReasonEnum valueOf(String name) => _$purchaseCheckReasonEnumValueOf(name);
}
