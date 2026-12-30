//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/method_proof_channel.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'method_proof_code.g.dart';

/// A code was sent to a confirmed way to sign in of the account.
///
/// Properties:
/// * [channel]
/// * [sentTo] - The number (+998...) or the address the code was sent to.
/// * [expiresInSeconds]
/// * [resendAfterSeconds]
@BuiltValue()
abstract class MethodProofCode implements Built<MethodProofCode, MethodProofCodeBuilder> {
  @BuiltValueField(wireName: r'channel')
  MethodProofChannel get channel;
  // enum channelEnum {  phone,  email,  };

  /// The number (+998...) or the address the code was sent to.
  @BuiltValueField(wireName: r'sentTo')
  String get sentTo;

  @BuiltValueField(wireName: r'expiresInSeconds')
  int get expiresInSeconds;

  @BuiltValueField(wireName: r'resendAfterSeconds')
  int get resendAfterSeconds;

  MethodProofCode._();

  factory MethodProofCode([void updates(MethodProofCodeBuilder b)]) = _$MethodProofCode;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(MethodProofCodeBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<MethodProofCode> get serializer => _$MethodProofCodeSerializer();
}

class _$MethodProofCodeSerializer implements PrimitiveSerializer<MethodProofCode> {
  @override
  final Iterable<Type> types = const [MethodProofCode, _$MethodProofCode];

  @override
  final String wireName = r'MethodProofCode';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    MethodProofCode object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'channel';
    yield serializers.serialize(object.channel, specifiedType: const FullType(MethodProofChannel));
    yield r'sentTo';
    yield serializers.serialize(object.sentTo, specifiedType: const FullType(String));
    yield r'expiresInSeconds';
    yield serializers.serialize(object.expiresInSeconds, specifiedType: const FullType(int));
    yield r'resendAfterSeconds';
    yield serializers.serialize(object.resendAfterSeconds, specifiedType: const FullType(int));
  }

  @override
  Object serialize(Serializers serializers, MethodProofCode object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required MethodProofCodeBuilder result,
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
        case r'sentTo':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.sentTo = valueDes;
          break;
        case r'expiresInSeconds':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.expiresInSeconds = valueDes;
          break;
        case r'resendAfterSeconds':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.resendAfterSeconds = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  MethodProofCode deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = MethodProofCodeBuilder();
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
