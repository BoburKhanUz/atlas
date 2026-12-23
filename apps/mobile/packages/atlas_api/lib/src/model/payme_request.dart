//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/json_object.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'payme_request.g.dart';

/// Payme Merchant API: JSON-RPC 2.0. Methods: CheckPerformTransaction, CreateTransaction, PerformTransaction, CancelTransaction, CheckTransaction, GetStatement. Authorization: Basic base64(Paycom:<merchant key>).
///
/// Properties:
/// * [jsonrpc]
/// * [id]
/// * [method]
/// * [params]
@BuiltValue()
abstract class PaymeRequest implements Built<PaymeRequest, PaymeRequestBuilder> {
  @BuiltValueField(wireName: r'jsonrpc')
  String? get jsonrpc;

  @BuiltValueField(wireName: r'id')
  JsonObject? get id;

  @BuiltValueField(wireName: r'method')
  String get method;

  @BuiltValueField(wireName: r'params')
  JsonObject get params;

  PaymeRequest._();

  factory PaymeRequest([void updates(PaymeRequestBuilder b)]) = _$PaymeRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PaymeRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PaymeRequest> get serializer => _$PaymeRequestSerializer();
}

class _$PaymeRequestSerializer implements PrimitiveSerializer<PaymeRequest> {
  @override
  final Iterable<Type> types = const [PaymeRequest, _$PaymeRequest];

  @override
  final String wireName = r'PaymeRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PaymeRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    if (object.jsonrpc != null) {
      yield r'jsonrpc';
      yield serializers.serialize(object.jsonrpc, specifiedType: const FullType(String));
    }
    if (object.id != null) {
      yield r'id';
      yield serializers.serialize(object.id, specifiedType: const FullType.nullable(JsonObject));
    }
    yield r'method';
    yield serializers.serialize(object.method, specifiedType: const FullType(String));
    yield r'params';
    yield serializers.serialize(object.params, specifiedType: const FullType(JsonObject));
  }

  @override
  Object serialize(Serializers serializers, PaymeRequest object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PaymeRequestBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'jsonrpc':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.jsonrpc = valueDes;
          break;
        case r'id':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(JsonObject)) as JsonObject?;
          if (valueDes == null) continue;
          result.id = valueDes;
          break;
        case r'method':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.method = valueDes;
          break;
        case r'params':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(JsonObject)) as JsonObject;
          result.params = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PaymeRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PaymeRequestBuilder();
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
