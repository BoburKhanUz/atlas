//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/ai_report.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'ai_report_response.g.dart';

/// AiReportResponse
///
/// Properties:
/// * [report]
@BuiltValue()
abstract class AiReportResponse implements Built<AiReportResponse, AiReportResponseBuilder> {
  @BuiltValueField(wireName: r'report')
  AiReport get report;

  AiReportResponse._();

  factory AiReportResponse([void updates(AiReportResponseBuilder b)]) = _$AiReportResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(AiReportResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<AiReportResponse> get serializer => _$AiReportResponseSerializer();
}

class _$AiReportResponseSerializer implements PrimitiveSerializer<AiReportResponse> {
  @override
  final Iterable<Type> types = const [AiReportResponse, _$AiReportResponse];

  @override
  final String wireName = r'AiReportResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    AiReportResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'report';
    yield serializers.serialize(object.report, specifiedType: const FullType(AiReport));
  }

  @override
  Object serialize(Serializers serializers, AiReportResponse object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required AiReportResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'report':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(AiReport)) as AiReport;
          result.report.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  AiReportResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = AiReportResponseBuilder();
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
