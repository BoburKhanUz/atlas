//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'phone_code_request.g.dart';

/// PhoneCodeRequest
///
/// Properties:
/// * [phone] - An Uzbek number: +998 and 9 digits. Spaces, dashes, parentheses and a leading + are ignored, and 9 digits alone are read as +998 and them (90 123 45 67). Anything else is refused on field `phone`: \"Telefon raqami noto‘g‘ri. +998 bilan boshlanadigan O‘zbekiston raqamini kiriting.\"
@BuiltValue()
abstract class PhoneCodeRequest implements Built<PhoneCodeRequest, PhoneCodeRequestBuilder> {
  /// An Uzbek number: +998 and 9 digits. Spaces, dashes, parentheses and a leading + are ignored, and 9 digits alone are read as +998 and them (90 123 45 67). Anything else is refused on field `phone`: \"Telefon raqami noto‘g‘ri. +998 bilan boshlanadigan O‘zbekiston raqamini kiriting.\"
  @BuiltValueField(wireName: r'phone')
  String get phone;

  PhoneCodeRequest._();

  factory PhoneCodeRequest([void updates(PhoneCodeRequestBuilder b)]) = _$PhoneCodeRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PhoneCodeRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PhoneCodeRequest> get serializer => _$PhoneCodeRequestSerializer();
}

class _$PhoneCodeRequestSerializer implements PrimitiveSerializer<PhoneCodeRequest> {
  @override
  final Iterable<Type> types = const [PhoneCodeRequest, _$PhoneCodeRequest];

  @override
  final String wireName = r'PhoneCodeRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PhoneCodeRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'phone';
    yield serializers.serialize(object.phone, specifiedType: const FullType(String));
  }

  @override
  Object serialize(Serializers serializers, PhoneCodeRequest object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PhoneCodeRequestBuilder result,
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
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PhoneCodeRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PhoneCodeRequestBuilder();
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
