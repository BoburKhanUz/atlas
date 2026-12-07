//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'phone_code_response.g.dart';

/// A code was sent by SMS. It works once, for expiresInSeconds; a new one can be asked for after resendAfterSeconds.
///
/// Properties:
/// * [phone] - The number the code was sent to, as stored.
/// * [expiresInSeconds]
/// * [resendAfterSeconds]
@BuiltValue()
abstract class PhoneCodeResponse implements Built<PhoneCodeResponse, PhoneCodeResponseBuilder> {
  /// The number the code was sent to, as stored.
  @BuiltValueField(wireName: r'phone')
  String get phone;

  @BuiltValueField(wireName: r'expiresInSeconds')
  int get expiresInSeconds;

  @BuiltValueField(wireName: r'resendAfterSeconds')
  int get resendAfterSeconds;

  PhoneCodeResponse._();

  factory PhoneCodeResponse([void updates(PhoneCodeResponseBuilder b)]) = _$PhoneCodeResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PhoneCodeResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PhoneCodeResponse> get serializer => _$PhoneCodeResponseSerializer();
}

class _$PhoneCodeResponseSerializer implements PrimitiveSerializer<PhoneCodeResponse> {
  @override
  final Iterable<Type> types = const [PhoneCodeResponse, _$PhoneCodeResponse];

  @override
  final String wireName = r'PhoneCodeResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PhoneCodeResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'phone';
    yield serializers.serialize(object.phone, specifiedType: const FullType(String));
    yield r'expiresInSeconds';
    yield serializers.serialize(object.expiresInSeconds, specifiedType: const FullType(int));
    yield r'resendAfterSeconds';
    yield serializers.serialize(object.resendAfterSeconds, specifiedType: const FullType(int));
  }

  @override
  Object serialize(Serializers serializers, PhoneCodeResponse object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PhoneCodeResponseBuilder result,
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
  PhoneCodeResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PhoneCodeResponseBuilder();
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
