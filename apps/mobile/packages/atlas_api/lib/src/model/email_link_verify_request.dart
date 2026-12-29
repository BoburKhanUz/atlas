//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'email_link_verify_request.g.dart';

/// EmailLinkVerifyRequest
///
/// Properties:
/// * [email]
/// * [code] - The six digits from the e-mail. Anything else is refused on field `code`: \"Kod 6 ta raqamdan iborat bo‘lishi kerak.\"
@BuiltValue()
abstract class EmailLinkVerifyRequest implements Built<EmailLinkVerifyRequest, EmailLinkVerifyRequestBuilder> {
  @BuiltValueField(wireName: r'email')
  String get email;

  /// The six digits from the e-mail. Anything else is refused on field `code`: \"Kod 6 ta raqamdan iborat bo‘lishi kerak.\"
  @BuiltValueField(wireName: r'code')
  String get code;

  EmailLinkVerifyRequest._();

  factory EmailLinkVerifyRequest([void updates(EmailLinkVerifyRequestBuilder b)]) = _$EmailLinkVerifyRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(EmailLinkVerifyRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<EmailLinkVerifyRequest> get serializer => _$EmailLinkVerifyRequestSerializer();
}

class _$EmailLinkVerifyRequestSerializer implements PrimitiveSerializer<EmailLinkVerifyRequest> {
  @override
  final Iterable<Type> types = const [EmailLinkVerifyRequest, _$EmailLinkVerifyRequest];

  @override
  final String wireName = r'EmailLinkVerifyRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    EmailLinkVerifyRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'email';
    yield serializers.serialize(object.email, specifiedType: const FullType(String));
    yield r'code';
    yield serializers.serialize(object.code, specifiedType: const FullType(String));
  }

  @override
  Object serialize(
    Serializers serializers,
    EmailLinkVerifyRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required EmailLinkVerifyRequestBuilder result,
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
  EmailLinkVerifyRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = EmailLinkVerifyRequestBuilder();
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
