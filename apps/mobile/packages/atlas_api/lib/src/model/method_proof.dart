//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'method_proof.g.dart';

/// Whether the ways to sign in can be changed in this session now, and what can prove one of them.
///
/// Properties:
/// * [required_] - A change of the ways to sign in would be refused now with METHOD_PROOF_REQUIRED.
/// * [phone] - The account's confirmed number, when a code can be sent to it now; null otherwise.
/// * [email] - The account's confirmed e-mail address, when a code can be sent to it now; null otherwise.
/// * [telegram] - A Telegram account is linked and this client can sign in through it now: signing in through it again is a proof too, the only one while phone and email are null.
@BuiltValue()
abstract class MethodProof implements Built<MethodProof, MethodProofBuilder> {
  /// A change of the ways to sign in would be refused now with METHOD_PROOF_REQUIRED.
  @BuiltValueField(wireName: r'required')
  bool get required_;

  /// The account's confirmed number, when a code can be sent to it now; null otherwise.
  @BuiltValueField(wireName: r'phone')
  String? get phone;

  /// The account's confirmed e-mail address, when a code can be sent to it now; null otherwise.
  @BuiltValueField(wireName: r'email')
  String? get email;

  /// A Telegram account is linked and this client can sign in through it now: signing in through it again is a proof too, the only one while phone and email are null.
  @BuiltValueField(wireName: r'telegram')
  bool get telegram;

  MethodProof._();

  factory MethodProof([void updates(MethodProofBuilder b)]) = _$MethodProof;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(MethodProofBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<MethodProof> get serializer => _$MethodProofSerializer();
}

class _$MethodProofSerializer implements PrimitiveSerializer<MethodProof> {
  @override
  final Iterable<Type> types = const [MethodProof, _$MethodProof];

  @override
  final String wireName = r'MethodProof';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    MethodProof object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'required';
    yield serializers.serialize(object.required_, specifiedType: const FullType(bool));
    yield r'phone';
    yield object.phone == null
        ? null
        : serializers.serialize(object.phone, specifiedType: const FullType.nullable(String));
    yield r'email';
    yield object.email == null
        ? null
        : serializers.serialize(object.email, specifiedType: const FullType.nullable(String));
    yield r'telegram';
    yield serializers.serialize(object.telegram, specifiedType: const FullType(bool));
  }

  @override
  Object serialize(Serializers serializers, MethodProof object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required MethodProofBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'required':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.required_ = valueDes;
          break;
        case r'phone':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.phone = valueDes;
          break;
        case r'email':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.email = valueDes;
          break;
        case r'telegram':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.telegram = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  MethodProof deserialize(Serializers serializers, Object serialized, {FullType specifiedType = FullType.unspecified}) {
    final result = MethodProofBuilder();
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
