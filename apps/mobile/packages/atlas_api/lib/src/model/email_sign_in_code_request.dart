//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'email_sign_in_code_request.g.dart';

/// EmailSignInCodeRequest
///
/// Properties:
/// * [email]
@BuiltValue()
abstract class EmailSignInCodeRequest implements Built<EmailSignInCodeRequest, EmailSignInCodeRequestBuilder> {
  @BuiltValueField(wireName: r'email')
  String get email;

  EmailSignInCodeRequest._();

  factory EmailSignInCodeRequest([void updates(EmailSignInCodeRequestBuilder b)]) = _$EmailSignInCodeRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(EmailSignInCodeRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<EmailSignInCodeRequest> get serializer => _$EmailSignInCodeRequestSerializer();
}

class _$EmailSignInCodeRequestSerializer implements PrimitiveSerializer<EmailSignInCodeRequest> {
  @override
  final Iterable<Type> types = const [EmailSignInCodeRequest, _$EmailSignInCodeRequest];

  @override
  final String wireName = r'EmailSignInCodeRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    EmailSignInCodeRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'email';
    yield serializers.serialize(object.email, specifiedType: const FullType(String));
  }

  @override
  Object serialize(
    Serializers serializers,
    EmailSignInCodeRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required EmailSignInCodeRequestBuilder result,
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
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  EmailSignInCodeRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = EmailSignInCodeRequestBuilder();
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
