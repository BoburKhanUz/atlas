//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/wardrobe_upload.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'wardrobe_upload_list_response.g.dart';

/// WardrobeUploadListResponse
///
/// Properties:
/// * [hasMore] - More uploads exist than the 100 newest listed
/// * [uploads]
@BuiltValue()
abstract class WardrobeUploadListResponse
    implements Built<WardrobeUploadListResponse, WardrobeUploadListResponseBuilder> {
  /// More uploads exist than the 100 newest listed
  @BuiltValueField(wireName: r'hasMore')
  bool get hasMore;

  @BuiltValueField(wireName: r'uploads')
  BuiltList<WardrobeUpload> get uploads;

  WardrobeUploadListResponse._();

  factory WardrobeUploadListResponse([void updates(WardrobeUploadListResponseBuilder b)]) =
      _$WardrobeUploadListResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(WardrobeUploadListResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<WardrobeUploadListResponse> get serializer => _$WardrobeUploadListResponseSerializer();
}

class _$WardrobeUploadListResponseSerializer implements PrimitiveSerializer<WardrobeUploadListResponse> {
  @override
  final Iterable<Type> types = const [WardrobeUploadListResponse, _$WardrobeUploadListResponse];

  @override
  final String wireName = r'WardrobeUploadListResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    WardrobeUploadListResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'hasMore';
    yield serializers.serialize(object.hasMore, specifiedType: const FullType(bool));
    yield r'uploads';
    yield serializers.serialize(object.uploads, specifiedType: const FullType(BuiltList, [FullType(WardrobeUpload)]));
  }

  @override
  Object serialize(
    Serializers serializers,
    WardrobeUploadListResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required WardrobeUploadListResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'hasMore':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.hasMore = valueDes;
          break;
        case r'uploads':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(WardrobeUpload)]),
          ) as BuiltList<WardrobeUpload>;
          result.uploads.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  WardrobeUploadListResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = WardrobeUploadListResponseBuilder();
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
