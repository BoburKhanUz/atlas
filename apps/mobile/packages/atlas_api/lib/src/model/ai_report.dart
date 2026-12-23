//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/ai_report_kind.dart';
import 'package:atlas_api/src/model/ai_report_reason.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'ai_report.g.dart';

/// A stored report, as its author sees it.
///
/// Properties:
/// * [createdAt] - ISO 8601, UTC
/// * [id]
/// * [kind]
/// * [reason]
@BuiltValue()
abstract class AiReport implements Built<AiReport, AiReportBuilder> {
  /// ISO 8601, UTC
  @BuiltValueField(wireName: r'createdAt')
  DateTime get createdAt;

  @BuiltValueField(wireName: r'id')
  String get id;

  @BuiltValueField(wireName: r'kind')
  AiReportKind get kind;
  // enum kindEnum {  stylist_answer,  outfit_choice,  saved_outfit,  color_profile,  };

  @BuiltValueField(wireName: r'reason')
  AiReportReason get reason;
  // enum reasonEnum {  offensive,  dangerous,  wrong,  other,  };

  AiReport._();

  factory AiReport([void updates(AiReportBuilder b)]) = _$AiReport;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(AiReportBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<AiReport> get serializer => _$AiReportSerializer();
}

class _$AiReportSerializer implements PrimitiveSerializer<AiReport> {
  @override
  final Iterable<Type> types = const [AiReport, _$AiReport];

  @override
  final String wireName = r'AiReport';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    AiReport object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'createdAt';
    yield serializers.serialize(object.createdAt, specifiedType: const FullType(DateTime));
    yield r'id';
    yield serializers.serialize(object.id, specifiedType: const FullType(String));
    yield r'kind';
    yield serializers.serialize(object.kind, specifiedType: const FullType(AiReportKind));
    yield r'reason';
    yield serializers.serialize(object.reason, specifiedType: const FullType(AiReportReason));
  }

  @override
  Object serialize(Serializers serializers, AiReport object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required AiReportBuilder result,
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
        case r'kind':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(AiReportKind)) as AiReportKind;
          result.kind = valueDes;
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
  AiReport deserialize(Serializers serializers, Object serialized, {FullType specifiedType = FullType.unspecified}) {
    final result = AiReportBuilder();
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
