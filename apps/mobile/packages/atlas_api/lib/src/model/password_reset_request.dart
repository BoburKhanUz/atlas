//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'password_reset_request.g.dart';

/// PasswordResetRequest
///
/// Properties:
/// * [password] - A password being set: at least 8 characters (counted as UTF-16 units), with at least one letter (of any script) and at least one digit 0-9, and at most 72 bytes of UTF-8 (what bcrypt reads; longer is refused with VALIDATION_ERROR). Owner decision 2026-11-28; sign-in never applies the rule, so passwords set before it keep working. Refused on field `password`: \"Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin.\"
/// * [token] - The `token` query parameter of the e-mailed link
@BuiltValue()
abstract class PasswordResetRequest implements Built<PasswordResetRequest, PasswordResetRequestBuilder> {
  /// A password being set: at least 8 characters (counted as UTF-16 units), with at least one letter (of any script) and at least one digit 0-9, and at most 72 bytes of UTF-8 (what bcrypt reads; longer is refused with VALIDATION_ERROR). Owner decision 2026-11-28; sign-in never applies the rule, so passwords set before it keep working. Refused on field `password`: \"Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin.\"
  @BuiltValueField(wireName: r'password')
  String get password;

  /// The `token` query parameter of the e-mailed link
  @BuiltValueField(wireName: r'token')
  String get token;

  PasswordResetRequest._();

  factory PasswordResetRequest([void updates(PasswordResetRequestBuilder b)]) = _$PasswordResetRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PasswordResetRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PasswordResetRequest> get serializer => _$PasswordResetRequestSerializer();
}

class _$PasswordResetRequestSerializer implements PrimitiveSerializer<PasswordResetRequest> {
  @override
  final Iterable<Type> types = const [PasswordResetRequest, _$PasswordResetRequest];

  @override
  final String wireName = r'PasswordResetRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PasswordResetRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'password';
    yield serializers.serialize(object.password, specifiedType: const FullType(String));
    yield r'token';
    yield serializers.serialize(object.token, specifiedType: const FullType(String));
  }

  @override
  Object serialize(
    Serializers serializers,
    PasswordResetRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PasswordResetRequestBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'password':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.password = valueDes;
          break;
        case r'token':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.token = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PasswordResetRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PasswordResetRequestBuilder();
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
