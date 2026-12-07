//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'phone_link_verify_request.g.dart';

/// PhoneLinkVerifyRequest
///
/// Properties:
/// * [phone] - An Uzbek number: +998 and 9 digits. Spaces, dashes, parentheses and a leading + are ignored, and 9 digits alone are read as +998 and them (90 123 45 67). Anything else is refused on field `phone`: \"Telefon raqami noto‘g‘ri. +998 bilan boshlanadigan O‘zbekiston raqamini kiriting.\"
/// * [code] - The six digits from the SMS. Anything else is refused on field `code`: \"Kod 6 ta raqamdan iborat bo‘lishi kerak.\"
@BuiltValue()
abstract class PhoneLinkVerifyRequest implements Built<PhoneLinkVerifyRequest, PhoneLinkVerifyRequestBuilder> {
  /// An Uzbek number: +998 and 9 digits. Spaces, dashes, parentheses and a leading + are ignored, and 9 digits alone are read as +998 and them (90 123 45 67). Anything else is refused on field `phone`: \"Telefon raqami noto‘g‘ri. +998 bilan boshlanadigan O‘zbekiston raqamini kiriting.\"
  @BuiltValueField(wireName: r'phone')
  String get phone;

  /// The six digits from the SMS. Anything else is refused on field `code`: \"Kod 6 ta raqamdan iborat bo‘lishi kerak.\"
  @BuiltValueField(wireName: r'code')
  String get code;

  PhoneLinkVerifyRequest._();

  factory PhoneLinkVerifyRequest([void updates(PhoneLinkVerifyRequestBuilder b)]) = _$PhoneLinkVerifyRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PhoneLinkVerifyRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PhoneLinkVerifyRequest> get serializer => _$PhoneLinkVerifyRequestSerializer();
}

class _$PhoneLinkVerifyRequestSerializer implements PrimitiveSerializer<PhoneLinkVerifyRequest> {
  @override
  final Iterable<Type> types = const [PhoneLinkVerifyRequest, _$PhoneLinkVerifyRequest];

  @override
  final String wireName = r'PhoneLinkVerifyRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PhoneLinkVerifyRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'phone';
    yield serializers.serialize(object.phone, specifiedType: const FullType(String));
    yield r'code';
    yield serializers.serialize(object.code, specifiedType: const FullType(String));
  }

  @override
  Object serialize(
    Serializers serializers,
    PhoneLinkVerifyRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PhoneLinkVerifyRequestBuilder result,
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
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PhoneLinkVerifyRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PhoneLinkVerifyRequestBuilder();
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
