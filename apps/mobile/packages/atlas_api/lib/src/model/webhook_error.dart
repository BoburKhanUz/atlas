//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'webhook_error.g.dart';

/// A store webhook's refusal: the store retries it.
///
/// Properties:
/// * [error]
@BuiltValue()
abstract class WebhookError implements Built<WebhookError, WebhookErrorBuilder> {
  @BuiltValueField(wireName: r'error')
  WebhookErrorErrorEnum get error;
  // enum errorEnum {  unauthorized,  bad_request,  unavailable,  };

  WebhookError._();

  factory WebhookError([void updates(WebhookErrorBuilder b)]) = _$WebhookError;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(WebhookErrorBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<WebhookError> get serializer => _$WebhookErrorSerializer();
}

class _$WebhookErrorSerializer implements PrimitiveSerializer<WebhookError> {
  @override
  final Iterable<Type> types = const [WebhookError, _$WebhookError];

  @override
  final String wireName = r'WebhookError';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    WebhookError object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'error';
    yield serializers.serialize(object.error, specifiedType: const FullType(WebhookErrorErrorEnum));
  }

  @override
  Object serialize(Serializers serializers, WebhookError object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required WebhookErrorBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'error':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(WebhookErrorErrorEnum),
          ) as WebhookErrorErrorEnum;
          result.error = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  WebhookError deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = WebhookErrorBuilder();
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

class WebhookErrorErrorEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'unauthorized')
  static const WebhookErrorErrorEnum unauthorized = _$webhookErrorErrorEnum_unauthorized;
  @BuiltValueEnumConst(wireName: r'bad_request')
  static const WebhookErrorErrorEnum badRequest = _$webhookErrorErrorEnum_badRequest;
  @BuiltValueEnumConst(wireName: r'unavailable')
  static const WebhookErrorErrorEnum unavailable = _$webhookErrorErrorEnum_unavailable;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const WebhookErrorErrorEnum unknownDefaultOpenApi = _$webhookErrorErrorEnum_unknownDefaultOpenApi;

  static Serializer<WebhookErrorErrorEnum> get serializer => _$webhookErrorErrorEnumSerializer;

  const WebhookErrorErrorEnum._(String name) : super(name);

  static BuiltSet<WebhookErrorErrorEnum> get values => _$webhookErrorErrorEnumValues;
  static WebhookErrorErrorEnum valueOf(String name) => _$webhookErrorErrorEnumValueOf(name);
}
