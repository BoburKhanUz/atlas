//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'password_reset_code_request.g.dart';

/// PasswordResetCodeRequest
///
/// Properties:
/// * [email]
/// * [code] - The six digits from the e-mail. Anything else is refused on field `code`: \"Kod 6 ta raqamdan iborat bo‘lishi kerak.\"
/// * [password] - A password being set: at least 8 characters (counted as UTF-16 units), with at least one letter (of any script) and at least one digit 0-9, and at most 72 bytes of UTF-8 (what bcrypt reads; longer is refused with VALIDATION_ERROR). Owner decision 2026-11-28; sign-in never applies the rule, so passwords set before it keep working. Refused on field `password`: \"Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin.\"
@BuiltValue()
abstract class PasswordResetCodeRequest implements Built<PasswordResetCodeRequest, PasswordResetCodeRequestBuilder> {
  @BuiltValueField(wireName: r'email')
  String get email;

  /// The six digits from the e-mail. Anything else is refused on field `code`: \"Kod 6 ta raqamdan iborat bo‘lishi kerak.\"
  @BuiltValueField(wireName: r'code')
  String get code;

  /// A password being set: at least 8 characters (counted as UTF-16 units), with at least one letter (of any script) and at least one digit 0-9, and at most 72 bytes of UTF-8 (what bcrypt reads; longer is refused with VALIDATION_ERROR). Owner decision 2026-11-28; sign-in never applies the rule, so passwords set before it keep working. Refused on field `password`: \"Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin.\"
  @BuiltValueField(wireName: r'password')
  String get password;

  PasswordResetCodeRequest._();

  factory PasswordResetCodeRequest([void updates(PasswordResetCodeRequestBuilder b)]) = _$PasswordResetCodeRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PasswordResetCodeRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PasswordResetCodeRequest> get serializer => _$PasswordResetCodeRequestSerializer();
}

class _$PasswordResetCodeRequestSerializer implements PrimitiveSerializer<PasswordResetCodeRequest> {
  @override
  final Iterable<Type> types = const [PasswordResetCodeRequest, _$PasswordResetCodeRequest];

  @override
  final String wireName = r'PasswordResetCodeRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PasswordResetCodeRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'email';
    yield serializers.serialize(object.email, specifiedType: const FullType(String));
    yield r'code';
    yield serializers.serialize(object.code, specifiedType: const FullType(String));
    yield r'password';
    yield serializers.serialize(object.password, specifiedType: const FullType(String));
  }

  @override
  Object serialize(
    Serializers serializers,
    PasswordResetCodeRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PasswordResetCodeRequestBuilder result,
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
        case r'password':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.password = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PasswordResetCodeRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PasswordResetCodeRequestBuilder();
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
