//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/method_proof_channel.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'method_proof_verify_request.g.dart';

/// MethodProofVerifyRequest
///
/// Properties:
/// * [channel]
/// * [code] - The six digits. Anything else is refused on field `code`: \"Kod 6 ta raqamdan iborat bo‘lishi kerak.\"
@BuiltValue()
abstract class MethodProofVerifyRequest implements Built<MethodProofVerifyRequest, MethodProofVerifyRequestBuilder> {
  @BuiltValueField(wireName: r'channel')
  MethodProofChannel get channel;
  // enum channelEnum {  phone,  email,  };

  /// The six digits. Anything else is refused on field `code`: \"Kod 6 ta raqamdan iborat bo‘lishi kerak.\"
  @BuiltValueField(wireName: r'code')
  String get code;

  MethodProofVerifyRequest._();

  factory MethodProofVerifyRequest([void updates(MethodProofVerifyRequestBuilder b)]) = _$MethodProofVerifyRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(MethodProofVerifyRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<MethodProofVerifyRequest> get serializer => _$MethodProofVerifyRequestSerializer();
}

class _$MethodProofVerifyRequestSerializer implements PrimitiveSerializer<MethodProofVerifyRequest> {
  @override
  final Iterable<Type> types = const [MethodProofVerifyRequest, _$MethodProofVerifyRequest];

  @override
  final String wireName = r'MethodProofVerifyRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    MethodProofVerifyRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'channel';
    yield serializers.serialize(object.channel, specifiedType: const FullType(MethodProofChannel));
    yield r'code';
    yield serializers.serialize(object.code, specifiedType: const FullType(String));
  }

  @override
  Object serialize(
    Serializers serializers,
    MethodProofVerifyRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required MethodProofVerifyRequestBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'channel':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType(MethodProofChannel)) as MethodProofChannel;
          result.channel = valueDes;
          break;
        case r'code':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.code = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  MethodProofVerifyRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = MethodProofVerifyRequestBuilder();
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
