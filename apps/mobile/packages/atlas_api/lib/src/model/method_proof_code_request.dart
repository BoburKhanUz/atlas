//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/method_proof_channel.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'method_proof_code_request.g.dart';

/// MethodProofCodeRequest
///
/// Properties:
/// * [channel]
@BuiltValue()
abstract class MethodProofCodeRequest implements Built<MethodProofCodeRequest, MethodProofCodeRequestBuilder> {
  @BuiltValueField(wireName: r'channel')
  MethodProofChannel get channel;
  // enum channelEnum {  phone,  email,  };

  MethodProofCodeRequest._();

  factory MethodProofCodeRequest([void updates(MethodProofCodeRequestBuilder b)]) = _$MethodProofCodeRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(MethodProofCodeRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<MethodProofCodeRequest> get serializer => _$MethodProofCodeRequestSerializer();
}

class _$MethodProofCodeRequestSerializer implements PrimitiveSerializer<MethodProofCodeRequest> {
  @override
  final Iterable<Type> types = const [MethodProofCodeRequest, _$MethodProofCodeRequest];

  @override
  final String wireName = r'MethodProofCodeRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    MethodProofCodeRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'channel';
    yield serializers.serialize(object.channel, specifiedType: const FullType(MethodProofChannel));
  }

  @override
  Object serialize(
    Serializers serializers,
    MethodProofCodeRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required MethodProofCodeRequestBuilder result,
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
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  MethodProofCodeRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = MethodProofCodeRequestBuilder();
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
