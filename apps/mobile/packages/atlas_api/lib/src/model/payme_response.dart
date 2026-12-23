//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/payme_response_error.dart';
import 'package:built_collection/built_collection.dart';
import 'package:built_value/json_object.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'payme_response.g.dart';

/// Always HTTP 200: result, or error with Payme's code (-32504 insufficient privileges, -32700 parse error, -32600 invalid request, -32601 method not found, -32400 system error, -31001 wrong amount, -31003 transaction not found, -31008 cannot perform, -31050 order not found, -31051 order already paid or being paid, -31052 order expired or cancelled) and a message in Russian, Uzbek and English.
///
/// Properties:
/// * [jsonrpc]
/// * [id]
/// * [result]
/// * [error]
@BuiltValue()
abstract class PaymeResponse implements Built<PaymeResponse, PaymeResponseBuilder> {
  @BuiltValueField(wireName: r'jsonrpc')
  PaymeResponseJsonrpcEnum get jsonrpc;
  // enum jsonrpcEnum {  2.0,  };

  @BuiltValueField(wireName: r'id')
  JsonObject? get id;

  @BuiltValueField(wireName: r'result')
  JsonObject? get result;

  @BuiltValueField(wireName: r'error')
  PaymeResponseError? get error;

  PaymeResponse._();

  factory PaymeResponse([void updates(PaymeResponseBuilder b)]) = _$PaymeResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PaymeResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PaymeResponse> get serializer => _$PaymeResponseSerializer();
}

class _$PaymeResponseSerializer implements PrimitiveSerializer<PaymeResponse> {
  @override
  final Iterable<Type> types = const [PaymeResponse, _$PaymeResponse];

  @override
  final String wireName = r'PaymeResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PaymeResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'jsonrpc';
    yield serializers.serialize(object.jsonrpc, specifiedType: const FullType(PaymeResponseJsonrpcEnum));
    yield r'id';
    yield object.id == null
        ? null
        : serializers.serialize(object.id, specifiedType: const FullType.nullable(JsonObject));
    if (object.result != null) {
      yield r'result';
      yield serializers.serialize(object.result, specifiedType: const FullType(JsonObject));
    }
    if (object.error != null) {
      yield r'error';
      yield serializers.serialize(object.error, specifiedType: const FullType(PaymeResponseError));
    }
  }

  @override
  Object serialize(Serializers serializers, PaymeResponse object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PaymeResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'jsonrpc':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(PaymeResponseJsonrpcEnum),
          ) as PaymeResponseJsonrpcEnum;
          result.jsonrpc = valueDes;
          break;
        case r'id':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(JsonObject)) as JsonObject?;
          if (valueDes == null) continue;
          result.id = valueDes;
          break;
        case r'result':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(JsonObject)) as JsonObject;
          result.result = valueDes;
          break;
        case r'error':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType(PaymeResponseError)) as PaymeResponseError;
          result.error.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PaymeResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PaymeResponseBuilder();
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

class PaymeResponseJsonrpcEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'2.0')
  static const PaymeResponseJsonrpcEnum n2period0 = _$paymeResponseJsonrpcEnum_n2period0;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PaymeResponseJsonrpcEnum unknownDefaultOpenApi = _$paymeResponseJsonrpcEnum_unknownDefaultOpenApi;

  static Serializer<PaymeResponseJsonrpcEnum> get serializer => _$paymeResponseJsonrpcEnumSerializer;

  const PaymeResponseJsonrpcEnum._(String name) : super(name);

  static BuiltSet<PaymeResponseJsonrpcEnum> get values => _$paymeResponseJsonrpcEnumValues;
  static PaymeResponseJsonrpcEnum valueOf(String name) => _$paymeResponseJsonrpcEnumValueOf(name);
}
