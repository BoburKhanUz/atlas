//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'email_code_response.g.dart';

/// A code is on its way by e-mail (or, for a password reset of an address with no account, nothing is sent and the answer is the same). It works once, for expiresInSeconds; a new one can be asked for after resendAfterSeconds and replaces the earlier one.
///
/// Properties:
/// * [email] - The address, as the server stores it (trimmed, lower case).
/// * [expiresInSeconds]
/// * [resendAfterSeconds]
@BuiltValue()
abstract class EmailCodeResponse implements Built<EmailCodeResponse, EmailCodeResponseBuilder> {
  /// The address, as the server stores it (trimmed, lower case).
  @BuiltValueField(wireName: r'email')
  String get email;

  @BuiltValueField(wireName: r'expiresInSeconds')
  int get expiresInSeconds;

  @BuiltValueField(wireName: r'resendAfterSeconds')
  int get resendAfterSeconds;

  EmailCodeResponse._();

  factory EmailCodeResponse([void updates(EmailCodeResponseBuilder b)]) = _$EmailCodeResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(EmailCodeResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<EmailCodeResponse> get serializer => _$EmailCodeResponseSerializer();
}

class _$EmailCodeResponseSerializer implements PrimitiveSerializer<EmailCodeResponse> {
  @override
  final Iterable<Type> types = const [EmailCodeResponse, _$EmailCodeResponse];

  @override
  final String wireName = r'EmailCodeResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    EmailCodeResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'email';
    yield serializers.serialize(object.email, specifiedType: const FullType(String));
    yield r'expiresInSeconds';
    yield serializers.serialize(object.expiresInSeconds, specifiedType: const FullType(int));
    yield r'resendAfterSeconds';
    yield serializers.serialize(object.resendAfterSeconds, specifiedType: const FullType(int));
  }

  @override
  Object serialize(Serializers serializers, EmailCodeResponse object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required EmailCodeResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'email':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.email = valueDes;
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
  EmailCodeResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = EmailCodeResponseBuilder();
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
