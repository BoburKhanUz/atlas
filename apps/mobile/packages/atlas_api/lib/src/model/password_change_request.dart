//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'password_change_request.g.dart';

/// PasswordChangeRequest
///
/// Properties:
/// * [currentPassword] - The account's present password, checked as at sign-in (no rule applied). Wrong: VALIDATION_ERROR on field `currentPassword`, \"Hozirgi parol noto‘g‘ri.\"; an account without a password (made by a sign-in with an SMS or e-mail code): VALIDATION_ERROR on field `currentPassword`, \"Bu hisobda parol o‘rnatilmagan.\"
/// * [newPassword] - A password being set: at least 8 characters (counted as UTF-16 units), with at least one letter (of any script) and at least one digit 0-9, and at most 72 bytes of UTF-8 (what bcrypt reads; longer is refused with VALIDATION_ERROR). Owner decision 2026-11-28; sign-in never applies the rule, so passwords set before it keep working. Refused on field `newPassword`: \"Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin.\"
@BuiltValue()
abstract class PasswordChangeRequest implements Built<PasswordChangeRequest, PasswordChangeRequestBuilder> {
  /// The account's present password, checked as at sign-in (no rule applied). Wrong: VALIDATION_ERROR on field `currentPassword`, \"Hozirgi parol noto‘g‘ri.\"; an account without a password (made by a sign-in with an SMS or e-mail code): VALIDATION_ERROR on field `currentPassword`, \"Bu hisobda parol o‘rnatilmagan.\"
  @BuiltValueField(wireName: r'currentPassword')
  String get currentPassword;

  /// A password being set: at least 8 characters (counted as UTF-16 units), with at least one letter (of any script) and at least one digit 0-9, and at most 72 bytes of UTF-8 (what bcrypt reads; longer is refused with VALIDATION_ERROR). Owner decision 2026-11-28; sign-in never applies the rule, so passwords set before it keep working. Refused on field `newPassword`: \"Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin.\"
  @BuiltValueField(wireName: r'newPassword')
  String get newPassword;

  PasswordChangeRequest._();

  factory PasswordChangeRequest([void updates(PasswordChangeRequestBuilder b)]) = _$PasswordChangeRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PasswordChangeRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PasswordChangeRequest> get serializer => _$PasswordChangeRequestSerializer();
}

class _$PasswordChangeRequestSerializer implements PrimitiveSerializer<PasswordChangeRequest> {
  @override
  final Iterable<Type> types = const [PasswordChangeRequest, _$PasswordChangeRequest];

  @override
  final String wireName = r'PasswordChangeRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PasswordChangeRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'currentPassword';
    yield serializers.serialize(object.currentPassword, specifiedType: const FullType(String));
    yield r'newPassword';
    yield serializers.serialize(object.newPassword, specifiedType: const FullType(String));
  }

  @override
  Object serialize(
    Serializers serializers,
    PasswordChangeRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PasswordChangeRequestBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'currentPassword':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.currentPassword = valueDes;
          break;
        case r'newPassword':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.newPassword = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PasswordChangeRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PasswordChangeRequestBuilder();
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
