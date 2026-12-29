//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/language.dart';
import 'package:atlas_api/src/model/date.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'register_request.g.dart';

/// RegisterRequest
///
/// Properties:
/// * [acceptedLegalVersion] - The `version` from GET /api/v1/legal that the user accepted; it must be the current one.
/// * [ageConfirmed] - The consent box (owner decision 2026-12-28): the user accepts the terms of use and the privacy policy and is 18 or older. When sent it must be a boolean. The request must carry `ageConfirmed: true` or, from an app released before, `guardianConsent: true`; otherwise VALIDATION_ERROR on field `ageConfirmed`.
/// * [guardianConsent] - Deprecated: the consent box of the apps released from 2026-12-03 to 2026-12-28, which also covered a guardian's agreement for someone under 18. It opens nothing for a minor any more: the birth date decides. When sent it must be true.
/// * [deviceName] - Mobile only: a label for the device in the session list (ignored for web).
/// * [email]
/// * [name]
/// * [password] - A password being set: at least 8 characters (counted as UTF-16 units), with at least one letter (of any script) and at least one digit 0-9, and at most 72 bytes of UTF-8 (what bcrypt reads; longer is refused with VALIDATION_ERROR). Owner decision 2026-11-28; sign-in never applies the rule, so passwords set before it keep working. Refused on field `password`: \"Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin.\"
/// * [aiProcessingConsent] - Whether the user also agrees that their data is processed by the AI service (consent `ai_processing`, docs/plan/A1-adults-and-consents.md). Optional and never a condition: false or absent gives no consent and withdraws none.
/// * [crossBorderConsent] - Whether the user also agrees that the data the AI service needs is transferred abroad (consent `cross_border`). Optional and never a condition: false or absent gives no consent and withdraws none.
/// * [birthDate] - The birth date, YYYY-MM-DD, required: a real calendar date from 1900-01-01 to today in Tashkent (UTC+5); refused on field `birthDate`: \"Tug‘ilgan sana noto‘g‘ri.\" A real date of someone under 18 that day in Tashkent (the age goes up on the month and day of birth; 29 February counts as 1 March in a year without one) is refused on field `birthDate`: \"Lookly’dan 18 yoshdan boshlab foydalanish mumkin.\" Never sent to an AI provider.
/// * [emailCode] - The six digits e-mailed by POST /api/v1/auth/register/code to this address. Required while the e-mail code is on (GET /api/v1/app/version features.emailVerification): missing, VALIDATION_ERROR on field `emailCode`, \"Emailga yuborilgan kodni kiriting.\"; wrong, EMAIL_CODE_INVALID (the message counts the tries left; the fifth wrong try ends the code); expired, used, ended or never sent, EMAIL_CODE_EXPIRED. Not needed while the e-mail code is off, and then its value is not checked against any code; but whenever it is sent, anything but six digits is refused on field `emailCode`: \"Kod 6 ta raqamdan iborat bo‘lishi kerak.\"
/// * [language] - The language the user chose in the app, stored with the new account (B10); uz when absent. Another value is refused with VALIDATION_ERROR on field `language`.
@BuiltValue()
abstract class RegisterRequest implements Built<RegisterRequest, RegisterRequestBuilder> {
  /// The `version` from GET /api/v1/legal that the user accepted; it must be the current one.
  @BuiltValueField(wireName: r'acceptedLegalVersion')
  String get acceptedLegalVersion;

  /// The consent box (owner decision 2026-12-28): the user accepts the terms of use and the privacy policy and is 18 or older. When sent it must be a boolean. The request must carry `ageConfirmed: true` or, from an app released before, `guardianConsent: true`; otherwise VALIDATION_ERROR on field `ageConfirmed`.
  @BuiltValueField(wireName: r'ageConfirmed')
  bool? get ageConfirmed;

  /// Deprecated: the consent box of the apps released from 2026-12-03 to 2026-12-28, which also covered a guardian's agreement for someone under 18. It opens nothing for a minor any more: the birth date decides. When sent it must be true.
  @Deprecated('guardianConsent has been deprecated')
  @BuiltValueField(wireName: r'guardianConsent')
  bool? get guardianConsent;

  /// Mobile only: a label for the device in the session list (ignored for web).
  @BuiltValueField(wireName: r'deviceName')
  String? get deviceName;

  @BuiltValueField(wireName: r'email')
  String get email;

  @BuiltValueField(wireName: r'name')
  String? get name;

  /// A password being set: at least 8 characters (counted as UTF-16 units), with at least one letter (of any script) and at least one digit 0-9, and at most 72 bytes of UTF-8 (what bcrypt reads; longer is refused with VALIDATION_ERROR). Owner decision 2026-11-28; sign-in never applies the rule, so passwords set before it keep working. Refused on field `password`: \"Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin.\"
  @BuiltValueField(wireName: r'password')
  String get password;

  /// Whether the user also agrees that their data is processed by the AI service (consent `ai_processing`, docs/plan/A1-adults-and-consents.md). Optional and never a condition: false or absent gives no consent and withdraws none.
  @BuiltValueField(wireName: r'aiProcessingConsent')
  bool? get aiProcessingConsent;

  /// Whether the user also agrees that the data the AI service needs is transferred abroad (consent `cross_border`). Optional and never a condition: false or absent gives no consent and withdraws none.
  @BuiltValueField(wireName: r'crossBorderConsent')
  bool? get crossBorderConsent;

  /// The birth date, YYYY-MM-DD, required: a real calendar date from 1900-01-01 to today in Tashkent (UTC+5); refused on field `birthDate`: \"Tug‘ilgan sana noto‘g‘ri.\" A real date of someone under 18 that day in Tashkent (the age goes up on the month and day of birth; 29 February counts as 1 March in a year without one) is refused on field `birthDate`: \"Lookly’dan 18 yoshdan boshlab foydalanish mumkin.\" Never sent to an AI provider.
  @BuiltValueField(wireName: r'birthDate')
  Date get birthDate;

  /// The six digits e-mailed by POST /api/v1/auth/register/code to this address. Required while the e-mail code is on (GET /api/v1/app/version features.emailVerification): missing, VALIDATION_ERROR on field `emailCode`, \"Emailga yuborilgan kodni kiriting.\"; wrong, EMAIL_CODE_INVALID (the message counts the tries left; the fifth wrong try ends the code); expired, used, ended or never sent, EMAIL_CODE_EXPIRED. Not needed while the e-mail code is off, and then its value is not checked against any code; but whenever it is sent, anything but six digits is refused on field `emailCode`: \"Kod 6 ta raqamdan iborat bo‘lishi kerak.\"
  @BuiltValueField(wireName: r'emailCode')
  String? get emailCode;

  /// The language the user chose in the app, stored with the new account (B10); uz when absent. Another value is refused with VALIDATION_ERROR on field `language`.
  @BuiltValueField(wireName: r'language')
  Language? get language;
  // enum languageEnum {  uz,  en,  ru,  };

  RegisterRequest._();

  factory RegisterRequest([void updates(RegisterRequestBuilder b)]) = _$RegisterRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(RegisterRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<RegisterRequest> get serializer => _$RegisterRequestSerializer();
}

class _$RegisterRequestSerializer implements PrimitiveSerializer<RegisterRequest> {
  @override
  final Iterable<Type> types = const [RegisterRequest, _$RegisterRequest];

  @override
  final String wireName = r'RegisterRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    RegisterRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'acceptedLegalVersion';
    yield serializers.serialize(object.acceptedLegalVersion, specifiedType: const FullType(String));
    if (object.ageConfirmed != null) {
      yield r'ageConfirmed';
      yield serializers.serialize(object.ageConfirmed, specifiedType: const FullType(bool));
    }
    if (object.guardianConsent != null) {
      yield r'guardianConsent';
      yield serializers.serialize(object.guardianConsent, specifiedType: const FullType(bool));
    }
    if (object.deviceName != null) {
      yield r'deviceName';
      yield serializers.serialize(object.deviceName, specifiedType: const FullType(String));
    }
    yield r'email';
    yield serializers.serialize(object.email, specifiedType: const FullType(String));
    if (object.name != null) {
      yield r'name';
      yield serializers.serialize(object.name, specifiedType: const FullType(String));
    }
    yield r'password';
    yield serializers.serialize(object.password, specifiedType: const FullType(String));
    if (object.aiProcessingConsent != null) {
      yield r'aiProcessingConsent';
      yield serializers.serialize(object.aiProcessingConsent, specifiedType: const FullType(bool));
    }
    if (object.crossBorderConsent != null) {
      yield r'crossBorderConsent';
      yield serializers.serialize(object.crossBorderConsent, specifiedType: const FullType(bool));
    }
    yield r'birthDate';
    yield serializers.serialize(object.birthDate, specifiedType: const FullType(Date));
    if (object.emailCode != null) {
      yield r'emailCode';
      yield serializers.serialize(object.emailCode, specifiedType: const FullType(String));
    }
    if (object.language != null) {
      yield r'language';
      yield serializers.serialize(object.language, specifiedType: const FullType(Language));
    }
  }

  @override
  Object serialize(Serializers serializers, RegisterRequest object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required RegisterRequestBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'acceptedLegalVersion':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.acceptedLegalVersion = valueDes;
          break;
        case r'ageConfirmed':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.ageConfirmed = valueDes;
          break;
        case r'guardianConsent':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.guardianConsent = valueDes;
          break;
        case r'deviceName':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.deviceName = valueDes;
          break;
        case r'email':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.email = valueDes;
          break;
        case r'name':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.name = valueDes;
          break;
        case r'password':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.password = valueDes;
          break;
        case r'aiProcessingConsent':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.aiProcessingConsent = valueDes;
          break;
        case r'crossBorderConsent':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.crossBorderConsent = valueDes;
          break;
        case r'birthDate':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(Date)) as Date;
          result.birthDate = valueDes;
          break;
        case r'emailCode':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.emailCode = valueDes;
          break;
        case r'language':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(Language)) as Language;
          result.language = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  RegisterRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = RegisterRequestBuilder();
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
