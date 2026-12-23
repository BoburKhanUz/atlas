//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/language.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'phone_verify_request.g.dart';

/// PhoneVerifyRequest
///
/// Properties:
/// * [phone] - An Uzbek number: +998 and 9 digits. Spaces, dashes, parentheses and a leading + are ignored, and 9 digits alone are read as +998 and them (90 123 45 67). Anything else is refused on field `phone`: \"Telefon raqami noto‘g‘ri. +998 bilan boshlanadigan O‘zbekiston raqamini kiriting.\"
/// * [code] - The six digits from the SMS. Anything else is refused on field `code`: \"Kod 6 ta raqamdan iborat bo‘lishi kerak.\"
/// * [deviceName] - Mobile only: a label for the device in the session list (ignored for web).
/// * [language] - The language the user chose in the app, stored when this verification creates the account (B10); an existing account keeps its own. uz when absent. Another value is refused with VALIDATION_ERROR on field `language`.
@BuiltValue()
abstract class PhoneVerifyRequest implements Built<PhoneVerifyRequest, PhoneVerifyRequestBuilder> {
  /// An Uzbek number: +998 and 9 digits. Spaces, dashes, parentheses and a leading + are ignored, and 9 digits alone are read as +998 and them (90 123 45 67). Anything else is refused on field `phone`: \"Telefon raqami noto‘g‘ri. +998 bilan boshlanadigan O‘zbekiston raqamini kiriting.\"
  @BuiltValueField(wireName: r'phone')
  String get phone;

  /// The six digits from the SMS. Anything else is refused on field `code`: \"Kod 6 ta raqamdan iborat bo‘lishi kerak.\"
  @BuiltValueField(wireName: r'code')
  String get code;

  /// Mobile only: a label for the device in the session list (ignored for web).
  @BuiltValueField(wireName: r'deviceName')
  String? get deviceName;

  /// The language the user chose in the app, stored when this verification creates the account (B10); an existing account keeps its own. uz when absent. Another value is refused with VALIDATION_ERROR on field `language`.
  @BuiltValueField(wireName: r'language')
  Language? get language;
  // enum languageEnum {  uz,  en,  ru,  };

  PhoneVerifyRequest._();

  factory PhoneVerifyRequest([void updates(PhoneVerifyRequestBuilder b)]) = _$PhoneVerifyRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PhoneVerifyRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PhoneVerifyRequest> get serializer => _$PhoneVerifyRequestSerializer();
}

class _$PhoneVerifyRequestSerializer implements PrimitiveSerializer<PhoneVerifyRequest> {
  @override
  final Iterable<Type> types = const [PhoneVerifyRequest, _$PhoneVerifyRequest];

  @override
  final String wireName = r'PhoneVerifyRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PhoneVerifyRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'phone';
    yield serializers.serialize(object.phone, specifiedType: const FullType(String));
    yield r'code';
    yield serializers.serialize(object.code, specifiedType: const FullType(String));
    if (object.deviceName != null) {
      yield r'deviceName';
      yield serializers.serialize(object.deviceName, specifiedType: const FullType(String));
    }
    if (object.language != null) {
      yield r'language';
      yield serializers.serialize(object.language, specifiedType: const FullType(Language));
    }
  }

  @override
  Object serialize(
    Serializers serializers,
    PhoneVerifyRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PhoneVerifyRequestBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'phone':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.phone = valueDes;
          break;
        case r'code':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.code = valueDes;
          break;
        case r'deviceName':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.deviceName = valueDes;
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
  PhoneVerifyRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PhoneVerifyRequestBuilder();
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
