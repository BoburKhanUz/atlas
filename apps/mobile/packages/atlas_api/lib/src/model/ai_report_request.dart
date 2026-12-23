//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/ai_report_kind.dart';
import 'package:atlas_api/src/model/ai_report_reason.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'ai_report_request.g.dart';

/// A report names a server-side object; it never carries the reported text, which the server copies itself.
///
/// Properties:
/// * [analyzedAt]
/// * [id] - The reported object's id: the stylist message's id, the pickId, the saved outfit's id or the colour profile's id.
/// * [kind]
/// * [note]
/// * [reason]
@BuiltValue()
abstract class AiReportRequest implements Built<AiReportRequest, AiReportRequestBuilder> {
  @BuiltValueField(wireName: r'analyzedAt')
  DateTime? get analyzedAt;

  /// The reported object's id: the stylist message's id, the pickId, the saved outfit's id or the colour profile's id.
  @BuiltValueField(wireName: r'id')
  String get id;

  @BuiltValueField(wireName: r'kind')
  AiReportKind get kind;
  // enum kindEnum {  stylist_answer,  outfit_choice,  saved_outfit,  color_profile,  };

  @BuiltValueField(wireName: r'note')
  String? get note;

  @BuiltValueField(wireName: r'reason')
  AiReportReason get reason;
  // enum reasonEnum {  offensive,  dangerous,  wrong,  other,  };

  AiReportRequest._();

  factory AiReportRequest([void updates(AiReportRequestBuilder b)]) = _$AiReportRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(AiReportRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<AiReportRequest> get serializer => _$AiReportRequestSerializer();
}

class _$AiReportRequestSerializer implements PrimitiveSerializer<AiReportRequest> {
  @override
  final Iterable<Type> types = const [AiReportRequest, _$AiReportRequest];

  @override
  final String wireName = r'AiReportRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    AiReportRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    if (object.analyzedAt != null) {
      yield r'analyzedAt';
      yield serializers.serialize(object.analyzedAt, specifiedType: const FullType.nullable(DateTime));
    }
    yield r'id';
    yield serializers.serialize(object.id, specifiedType: const FullType(String));
    yield r'kind';
    yield serializers.serialize(object.kind, specifiedType: const FullType(AiReportKind));
    if (object.note != null) {
      yield r'note';
      yield serializers.serialize(object.note, specifiedType: const FullType.nullable(String));
    }
    yield r'reason';
    yield serializers.serialize(object.reason, specifiedType: const FullType(AiReportReason));
  }

  @override
  Object serialize(Serializers serializers, AiReportRequest object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required AiReportRequestBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'analyzedAt':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(DateTime)) as DateTime?;
          if (valueDes == null) continue;
          result.analyzedAt = valueDes;
          break;
        case r'id':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.id = valueDes;
          break;
        case r'kind':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(AiReportKind)) as AiReportKind;
          result.kind = valueDes;
          break;
        case r'note':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.note = valueDes;
          break;
        case r'reason':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType(AiReportReason)) as AiReportReason;
          result.reason = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  AiReportRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = AiReportRequestBuilder();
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
