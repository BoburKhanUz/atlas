//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/image_object.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'wardrobe_upload.g.dart';

/// A photo accepted for the wardrobe that is not an item yet (docs/plan/B12.md). Its garment analysis runs in the background; an upload that is done leaves GET /wardrobe/uploads and is read as the item with the same id.
///
/// Properties:
/// * [createdAt]
/// * [id] - The upload's id, and the id of the item it becomes
/// * [image]
/// * [message]
/// * [reason]
/// * [state] - analysing: the analysis runs, or waits to be tried again. failed: the AI failed after the server's retries; POST /wardrobe/uploads/{id}/retry starts it again. rejected: the photo is not one garment, or could not be analysed; delete it once its message is shown (it is removed a week later otherwise). done: only in a replayed upload: the upload is the item with this id now.
/// * [updatedAt]
@BuiltValue()
abstract class WardrobeUpload implements Built<WardrobeUpload, WardrobeUploadBuilder> {
  @BuiltValueField(wireName: r'createdAt')
  DateTime get createdAt;

  /// The upload's id, and the id of the item it becomes
  @BuiltValueField(wireName: r'id')
  String get id;

  @BuiltValueField(wireName: r'image')
  ImageObject get image;

  @BuiltValueField(wireName: r'message')
  String? get message;

  @BuiltValueField(wireName: r'reason')
  WardrobeUploadReasonEnum? get reason;
  // enum reasonEnum {  ai_unavailable,  multiple_garments,  no_garment,  unclear,  image_rejected,  };

  /// analysing: the analysis runs, or waits to be tried again. failed: the AI failed after the server's retries; POST /wardrobe/uploads/{id}/retry starts it again. rejected: the photo is not one garment, or could not be analysed; delete it once its message is shown (it is removed a week later otherwise). done: only in a replayed upload: the upload is the item with this id now.
  @BuiltValueField(wireName: r'state')
  WardrobeUploadStateEnum get state;
  // enum stateEnum {  analysing,  failed,  rejected,  done,  };

  @BuiltValueField(wireName: r'updatedAt')
  DateTime get updatedAt;

  WardrobeUpload._();

  factory WardrobeUpload([void updates(WardrobeUploadBuilder b)]) = _$WardrobeUpload;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(WardrobeUploadBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<WardrobeUpload> get serializer => _$WardrobeUploadSerializer();
}

class _$WardrobeUploadSerializer implements PrimitiveSerializer<WardrobeUpload> {
  @override
  final Iterable<Type> types = const [WardrobeUpload, _$WardrobeUpload];

  @override
  final String wireName = r'WardrobeUpload';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    WardrobeUpload object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'createdAt';
    yield serializers.serialize(object.createdAt, specifiedType: const FullType(DateTime));
    yield r'id';
    yield serializers.serialize(object.id, specifiedType: const FullType(String));
    yield r'image';
    yield serializers.serialize(object.image, specifiedType: const FullType(ImageObject));
    yield r'message';
    yield object.message == null
        ? null
        : serializers.serialize(object.message, specifiedType: const FullType.nullable(String));
    yield r'reason';
    yield object.reason == null
        ? null
        : serializers.serialize(object.reason, specifiedType: const FullType.nullable(WardrobeUploadReasonEnum));
    yield r'state';
    yield serializers.serialize(object.state, specifiedType: const FullType(WardrobeUploadStateEnum));
    yield r'updatedAt';
    yield serializers.serialize(object.updatedAt, specifiedType: const FullType(DateTime));
  }

  @override
  Object serialize(Serializers serializers, WardrobeUpload object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required WardrobeUploadBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'createdAt':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(DateTime)) as DateTime;
          result.createdAt = valueDes;
          break;
        case r'id':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.id = valueDes;
          break;
        case r'image':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(ImageObject)) as ImageObject;
          result.image.replace(valueDes);
          break;
        case r'message':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.message = valueDes;
          break;
        case r'reason':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(WardrobeUploadReasonEnum),
          ) as WardrobeUploadReasonEnum?;
          if (valueDes == null) continue;
          result.reason = valueDes;
          break;
        case r'state':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(WardrobeUploadStateEnum),
          ) as WardrobeUploadStateEnum;
          result.state = valueDes;
          break;
        case r'updatedAt':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(DateTime)) as DateTime;
          result.updatedAt = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  WardrobeUpload deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = WardrobeUploadBuilder();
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

class WardrobeUploadReasonEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'ai_unavailable')
  static const WardrobeUploadReasonEnum aiUnavailable = _$wardrobeUploadReasonEnum_aiUnavailable;
  @BuiltValueEnumConst(wireName: r'multiple_garments')
  static const WardrobeUploadReasonEnum multipleGarments = _$wardrobeUploadReasonEnum_multipleGarments;
  @BuiltValueEnumConst(wireName: r'no_garment')
  static const WardrobeUploadReasonEnum noGarment = _$wardrobeUploadReasonEnum_noGarment;
  @BuiltValueEnumConst(wireName: r'unclear')
  static const WardrobeUploadReasonEnum unclear = _$wardrobeUploadReasonEnum_unclear;
  @BuiltValueEnumConst(wireName: r'image_rejected')
  static const WardrobeUploadReasonEnum imageRejected = _$wardrobeUploadReasonEnum_imageRejected;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const WardrobeUploadReasonEnum unknownDefaultOpenApi = _$wardrobeUploadReasonEnum_unknownDefaultOpenApi;

  static Serializer<WardrobeUploadReasonEnum> get serializer => _$wardrobeUploadReasonEnumSerializer;

  const WardrobeUploadReasonEnum._(String name) : super(name);

  static BuiltSet<WardrobeUploadReasonEnum> get values => _$wardrobeUploadReasonEnumValues;
  static WardrobeUploadReasonEnum valueOf(String name) => _$wardrobeUploadReasonEnumValueOf(name);
}

class WardrobeUploadStateEnum extends EnumClass {
  /// analysing: the analysis runs, or waits to be tried again. failed: the AI failed after the server's retries; POST /wardrobe/uploads/{id}/retry starts it again. rejected: the photo is not one garment, or could not be analysed; delete it once its message is shown (it is removed a week later otherwise). done: only in a replayed upload: the upload is the item with this id now.
  @BuiltValueEnumConst(wireName: r'analysing')
  static const WardrobeUploadStateEnum analysing = _$wardrobeUploadStateEnum_analysing;

  /// analysing: the analysis runs, or waits to be tried again. failed: the AI failed after the server's retries; POST /wardrobe/uploads/{id}/retry starts it again. rejected: the photo is not one garment, or could not be analysed; delete it once its message is shown (it is removed a week later otherwise). done: only in a replayed upload: the upload is the item with this id now.
  @BuiltValueEnumConst(wireName: r'failed')
  static const WardrobeUploadStateEnum failed = _$wardrobeUploadStateEnum_failed;

  /// analysing: the analysis runs, or waits to be tried again. failed: the AI failed after the server's retries; POST /wardrobe/uploads/{id}/retry starts it again. rejected: the photo is not one garment, or could not be analysed; delete it once its message is shown (it is removed a week later otherwise). done: only in a replayed upload: the upload is the item with this id now.
  @BuiltValueEnumConst(wireName: r'rejected')
  static const WardrobeUploadStateEnum rejected = _$wardrobeUploadStateEnum_rejected;

  /// analysing: the analysis runs, or waits to be tried again. failed: the AI failed after the server's retries; POST /wardrobe/uploads/{id}/retry starts it again. rejected: the photo is not one garment, or could not be analysed; delete it once its message is shown (it is removed a week later otherwise). done: only in a replayed upload: the upload is the item with this id now.
  @BuiltValueEnumConst(wireName: r'done')
  static const WardrobeUploadStateEnum done = _$wardrobeUploadStateEnum_done;

  /// analysing: the analysis runs, or waits to be tried again. failed: the AI failed after the server's retries; POST /wardrobe/uploads/{id}/retry starts it again. rejected: the photo is not one garment, or could not be analysed; delete it once its message is shown (it is removed a week later otherwise). done: only in a replayed upload: the upload is the item with this id now.
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const WardrobeUploadStateEnum unknownDefaultOpenApi = _$wardrobeUploadStateEnum_unknownDefaultOpenApi;

  static Serializer<WardrobeUploadStateEnum> get serializer => _$wardrobeUploadStateEnumSerializer;

  const WardrobeUploadStateEnum._(String name) : super(name);

  static BuiltSet<WardrobeUploadStateEnum> get values => _$wardrobeUploadStateEnumValues;
  static WardrobeUploadStateEnum valueOf(String name) => _$wardrobeUploadStateEnumValueOf(name);
}
